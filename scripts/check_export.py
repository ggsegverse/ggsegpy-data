#!/usr/bin/env python3
"""Validate exported atlas files against the format export_fun.R documents.

Usage: check_export.py <dir-or-file>...
Needs only pyarrow, so it runs where ggsegpy is not installed: in this
repository's CI and after every atlas package's export.
"""

import sys
from pathlib import Path

import pyarrow as pa
import pyarrow.parquet as pq

SCHEMA_VERSION = "1"
TYPES = {
    "cortical",
    "subcortical",
    "white_matter",
    "tract",
    "cerebellar",
    "hippocampal",
}
XYZ = pa.struct([("x", pa.float64()), ("y", pa.float64()), ("z", pa.float64())])
NESTED = {
    "geometry": pa.list_(pa.struct([("view", pa.string()), ("wkb", pa.binary())])),
    "vertex_indices": pa.list_(pa.int32()),
    "mesh": pa.struct(
        [(c, pa.list_(pa.float64())) for c in "xyz"]
        + [(c, pa.list_(pa.int32())) for c in "ijk"]
    ),
    "centerline": pa.list_(XYZ),
    "tangents": pa.list_(XYZ),
}


def problems(path: Path) -> list[str]:
    table = pq.read_table(path)
    meta = {k.decode(): v.decode() for k, v in (table.schema.metadata or {}).items()}
    out = []
    if meta.get("ggseg.schema") != SCHEMA_VERSION:
        out.append(
            f"ggseg.schema is {meta.get('ggseg.schema')!r}, expected {SCHEMA_VERSION!r}"
        )
    if meta.get("ggseg.type") not in TYPES:
        out.append(f"ggseg.type is {meta.get('ggseg.type')!r}")
    if not meta.get("ggseg.atlas"):
        out.append("ggseg.atlas is missing")
    out += [
        f"metadata key {k!r} is not ggseg's" for k in meta if not k.startswith("ggseg.")
    ]

    for column in ("label", "hemi", "region", "color", "context"):
        if column not in table.column_names:
            out.append(f"column {column!r} is missing")
    for column, expected in NESTED.items():
        if column in table.column_names and table.schema.field(column).type != expected:
            out.append(
                f"column {column!r} is {table.schema.field(column).type}, expected {expected}"
            )
    if not any(c in table.column_names for c in NESTED):
        out.append("no geometry column at all")
    if out:
        return out

    rows = table.to_pylist()
    labels = [r["label"] for r in rows]
    if len(set(labels)) != len(labels):
        out.append("duplicate labels")
    for r in rows:
        if r["context"] and r["region"] is not None:
            out.append(f"{r['label']}: context row has a region")
        if not r["context"] and (r["region"] is None or r["hemi"] is None):
            out.append(f"{r['label']}: core row lacks hemi or region")
        if not any(r.get(c) for c in NESTED if c != "tangents") and not (
            r.get("mesh") and r["mesh"]["x"]
        ):
            out.append(f"{r['label']}: row carries no geometry")
    return out


def main(paths: list[str]) -> int:
    files = [
        p
        for arg in paths
        for p in (Path(arg).glob("*.parquet") if Path(arg).is_dir() else [Path(arg)])
    ]
    if not files:
        print("No parquet files to check", file=sys.stderr)
        return 1
    failed = False
    for path in sorted(files):
        found = problems(path)
        print(f"{path.name}: {'ok' if not found else 'FAIL'}")
        for line in found:
            print(f"  {line}")
        failed |= bool(found)
    return int(failed)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
