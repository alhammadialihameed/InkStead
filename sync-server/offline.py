#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""Copy a stopped default-layout sync store. See OPERATIONS.md."""

import argparse
import base64
import hashlib
import json
import shutil
import sqlite3
import tempfile
from contextlib import closing
from pathlib import Path


def encoded(value):
    if not isinstance(value, bytes) or not value:
        raise ValueError("invalid blob identifier")
    return base64.urlsafe_b64encode(value).decode().rstrip("=")


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def database(path):
    if path.is_symlink() or not path.is_file():
        raise ValueError("expected a regular database file")
    return closing(sqlite3.connect(path.as_uri() + "?mode=ro", uri=True))


def copy_store(source, target, restore):
    db = source / "inkstead.db"
    copy = target / db.name
    if restore:
        expected = json.loads((source / "sha256.json").read_text())
        shutil.copyfile(db, copy)
        if digest(copy) != expected[db.name]:
            raise ValueError("database checksum mismatch")
    else:
        # Include committed WAL pages without copying transient sidecars.
        with database(db) as live, closing(sqlite3.connect(copy)) as snapshot:
            live.backup(snapshot)

    hashes = {db.name: digest(copy)}
    (target / "blobs").mkdir()
    with database(copy) as conn:
        if conn.execute("PRAGMA integrity_check").fetchall() != [("ok",)]:
            raise ValueError("SQLite integrity check failed")
        if conn.execute("PRAGMA foreign_key_check").fetchone():
            raise ValueError("foreign key check failed")
        rows = conn.execute("SELECT space_id, blob_id, size, upload_offset, complete FROM blobs")
        for space, blob, size, offset, complete in rows:
            if not 0 <= offset <= size or (complete and offset != size):
                raise ValueError("invalid upload offset")
            name = encoded(blob) + ("" if complete else ".part")
            relative = Path("blobs", encoded(space), name)
            src, dst = source / relative, target / relative
            if any(p.is_symlink() for p in (src, src.parent, src.parent.parent)):
                raise ValueError("unexpected symlink")
            if not src.is_file() or src.stat().st_size != offset:
                raise ValueError(f"missing or wrong length: {relative}")
            dst.parent.mkdir(exist_ok=True)
            shutil.copyfile(src, dst)
            hashes[str(relative)] = digest(dst)
            if not restore and hashes[str(relative)] != digest(src):
                raise ValueError("blob copy mismatch")
    if restore:
        if hashes != expected:
            raise ValueError("blob manifest mismatch")
    else:
        (target / "sha256.json").write_text(json.dumps(hashes, sort_keys=True))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["backup", "restore"])
    parser.add_argument("source", type=Path)
    parser.add_argument("parent", type=Path)
    args = parser.parse_args()
    source = args.source.resolve(strict=True)
    parent = args.parent.resolve(strict=True)
    if parent.is_relative_to(source):
        parser.error("output parent must be outside source")
    stage = Path(tempfile.mkdtemp(prefix=".incomplete-", dir=parent))
    result = parent / stage.name.replace(".incomplete-", args.action + "-")
    try:
        copy_store(source, stage, args.action == "restore")
        if result.exists():
            raise FileExistsError(result)
        stage.rename(result)
    except BaseException:
        shutil.rmtree(stage, ignore_errors=True)
        raise
    print(result)


if __name__ == "__main__":
    main()
