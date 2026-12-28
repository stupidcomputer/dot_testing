set -o pipefail

if [ "$FASTMAIL_PASSWORD" = placeholder ]; then
  echo "fill in secrets/fastmail-backup.age first" >&2
  exit 1
fi
export RCLONE_CONFIG_FASTMAIL_USER=$FASTMAIL_USER
RCLONE_CONFIG_FASTMAIL_PASS=$(rclone obscure - <<< "$FASTMAIL_PASSWORD")
export RCLONE_CONFIG_FASTMAIL_PASS

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
name=theseus-$(date +%F)
to=fastmail:theseus-backup
mkdir -p "$work/$name/postgres"

databases=$(psql -d postgres -tAc "SELECT datname FROM pg_database WHERE datallowconn AND NOT datistemplate AND datname <> 'postgres'")
for db in $databases; do
  pg_dump -Fc --compress=0 -f "$work/$name/postgres/$db.dump" "$db"
done
cp -r "$VAULTWARDEN" "$work/$name/vaultwarden"
cp "$CREDENTIALS_DIRECTORY/headscale-noise.key" "$work/$name/"

file=$name.tar.zst.age
mkdir "$work/out"
tar -C "$work" -c "$name" | zstd -q | age -R "$RECIPIENTS" | split -b "$MAX_FILE_BYTES" -d -a 3 --numeric-suffixes=1 - "$work/out/$file."
cd "$work/out"
count=$(ls | wc -l)
if [ "$count" = 1 ]; then
  mv "$file.001" "$file"
else
  for part in *; do mv "$part" "$part-of-$(printf %03d "$count")"; done
fi

for f in *; do
  rclone copyto "$f" "$to/$f"
  rclone cat "$to/$f" | cmp - "$f"
done
echo "sent $file, $(cat ./* | wc -c) bytes in $count file(s), databases:" $databases

rclone lsf --files-only --include "$file*" "$to" | while read -r old; do
  if [ ! -e "$old" ]; then rclone deletefile "$to/$old"; fi
done
rclone lsf --files-only --include 'theseus-*.tar.zst.age*' --format sp --separator ' ' "$to" | sort -r -k 2 | awk -v max="$MAX_TOTAL_BYTES" '
  { sub(/\.tar\.zst\.age.*/, "", $2); if (!($2 in size)) names[++n] = $2; size[$2] += $1 }
  END { for (i = 1; i <= n; i++) { total += size[names[i]]; if (i > 1 && total > max) print names[i] } }
' | while read -r old; do
  rclone delete --include "$old.tar.zst.age*" "$to"
  echo "deleted $old"
done
