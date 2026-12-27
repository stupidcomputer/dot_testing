import datetime
import sqlite3
import sys

import psycopg
from psycopg import sql

SKIP = {"sqlite_sequence", "migrations", "database_versions"}  # headscale filled in its own


def convert(value, kind):
    if value is None:
        return None
    if kind == "bool":
        return {0: False, 1: True, "false": False, "true": True}[value]
    if kind == "bytea":
        return value.encode() if isinstance(value, str) else value
    if kind == "timestamptz":
        return datetime.datetime.fromisoformat(value)  # cuts nanoseconds to microseconds
    if kind in ("text", "varchar"):
        return value.decode() if isinstance(value, bytes) else str(value)
    if kind in ("int8", "int4"):
        return int(value)
    raise SystemExit(f"column type {kind} is new to this script")


def main(path, conninfo):
    old = sqlite3.connect(f"file:{path}?mode=ro", uri=True)
    with psycopg.connect(conninfo) as new:
        versions = [set(db.execute("SELECT id FROM migrations").fetchall()) for db in (old, new)]
        if not versions[0] <= versions[1]:
            print("note: migrations only the old database has:", sorted(versions[0] - versions[1]))
        names = {r[0] for r in old.execute("SELECT name FROM sqlite_master WHERE type = 'table'")} - SKIP
        left, order = set(names), []
        needs = {t: {r[2] for r in old.execute(f'PRAGMA foreign_key_list("{t}")')} - {t} for t in names}
        while left:  # tables that others refer to come first
            ready = sorted(t for t in left if not needs[t] & left)
            if not ready:
                raise SystemExit("the tables refer to each other in a circle")
            order += ready
            left -= set(ready)
        for table in order:
            cur = old.execute(f'SELECT * FROM "{table}"')
            columns, rows = [d[0] for d in cur.description], cur.fetchall()
            kinds = dict(new.execute("SELECT column_name, udt_name FROM information_schema.columns "
                                     "WHERE table_schema = 'public' AND table_name = %s", [table]).fetchall())
            for i, c in reversed(list(enumerate(columns))):
                if c not in kinds:
                    if any(r[i] is not None for r in rows):
                        raise SystemExit(f"PostgreSQL has no place for {table}.{c}")
                    columns, rows = columns[:i] + columns[i + 1:], [r[:i] + r[i + 1:] for r in rows]
            if not rows:
                continue
            name, fields = sql.Identifier(table), sql.SQL(", ").join(map(sql.Identifier, columns))
            if new.execute(sql.SQL("SELECT EXISTS (SELECT FROM {})").format(name)).fetchone()[0]:
                raise SystemExit(f"{table} already has rows in PostgreSQL")
            rows = [tuple(convert(v, kinds[c]) for c, v in zip(columns, r)) for r in rows]
            with new.cursor() as out:
                out.executemany(sql.SQL("INSERT INTO {} ({}) VALUES ({})").format(
                    name, fields, sql.SQL(", ").join([sql.Placeholder()] * len(columns))), rows)
            back = new.execute(sql.SQL("SELECT {} FROM {}").format(fields, name)).fetchall()
            if sorted(map(repr, map(plain, back))) != sorted(map(repr, map(plain, rows))):
                raise SystemExit(f"{table} isn't the same in PostgreSQL")
            if "id" in columns:
                new.execute(sql.SQL("SELECT setval(pg_get_serial_sequence({}, 'id'), (SELECT max(id) FROM {}))")
                            .format(sql.Literal(table), name))
            print(f"{table}: {len(rows)}")


def plain(row):
    return tuple(v.astimezone(datetime.timezone.utc) if isinstance(v, datetime.datetime) else
                 bytes(v) if isinstance(v, memoryview) else v for v in row)


if __name__ == "__main__":
    main(*sys.argv[1:])
