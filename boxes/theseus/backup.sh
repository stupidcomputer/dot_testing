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
tar -C "$work" -c "$name" | zstd -q | age -R "$RECIPIENTS" -o "$work/$file"

rclone copyto "$work/$file" "$to/$file"
rclone cat "$to/$file" | cmp - "$work/$file"
echo "sent $file, $(stat -c %s "$work/$file") bytes, databases:" $databases

# only after a good one: delete the oldest until all fit, but never the newest
rclone lsf --files-only --include 'theseus-*.tar.zst.age' --format sp --separator ' ' "$to" | sort -r -k 2 | {
  total=0
  while read -r size old; do
    total=$((total + size))
    if [ "$total" -gt "$MAX_TOTAL_BYTES" ] && [ "$old" != "$file" ]; then
      rclone deletefile "$to/$old"
      echo "deleted $old"
    fi
  done
}
