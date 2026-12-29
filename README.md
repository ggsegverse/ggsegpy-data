# ggsegpy-data <img src="man/figures/logo.png" align="right" height="139" alt="ggsegpy-data logo" />

Brain atlas data for [ggsegpy](https://github.com/ggsegverse/ggsegpy), auto-synced from the [ggsegverse r-universe](https://ggsegverse.r-universe.dev).

## How It Works

1. Every atlas package runs the `export-python-atlas` workflow from
   [ggsegverse/.github](https://github.com/ggsegverse/.github) when it
   publishes a release. It exports the package's atlases with
   `scripts/export_atlas.R` here and attaches
   one `{name}.parquet` per atlas to that release.
2. **Daily**, `scripts/build_registry.py` lists every `ggseg*` repository in
   the organisation, finds the newest release carrying such an export, and
   writes `registry.json` with download URLs and SHA-256 digests. Entries
   whose repository has not exported yet are left as they were.
3. ggsegpy's `fetch_atlas()` reads `registry.json` and downloads from the
   atlas repository's release.

The format is defined once in `scripts/export_fun.R`, which ggsegpy also
sources to rebuild its bundled atlases.

## Registry Format

```json
{
  "ggsegSchaefer": {
    "version": "2.0.0",
    "sha": "abc123...",
    "title": "Schaefer Atlas for the 'ggseg' Ecosystem",
    "exported": true,
    "release_tag": "v2.0.0",
    "files": [
      {
        "name": "schaefer_400_7n.parquet",
        "url": "https://github.com/ggsegverse/ggsegSchaefer/releases/download/v2.0.0/...",
        "sha256": "...",
        "size": 12345
      }
    ]
  }
}
```

## Export Format

One parquet file per atlas, `{name}.parquet`, built from the `ggseg.formats`
accessors (`atlas_core()`, `atlas_sf()`, `atlas_vertices()`, `atlas_meshes()`,
`atlas_centerlines()`) by `scripts/export_fun.R`. One row per label; nothing is
repeated.

| Column | Type | Content |
|--------|------|---------|
| `label`, `hemi`, `region`, `display`, ... | string | every `atlas_core()` column, null on context rows |
| `color` | string | from `atlas_plot_palette()` |
| `context` | bool | geometry with no core row (medial wall, outline) |
| `geometry` | `list<struct<view, wkb>>` | 2D polygons per view, as WKB |
| `vertex_indices` | `list<int32>` | 0-based into the shared surface mesh |
| `mesh` | `struct<x, y, z, i, j, k>` | the structure's own mesh, faces 0-based |
| `centerline`, `tangents` | `list<struct<x, y, z>>` | tract centerlines |

File metadata: `ggseg.atlas`, `ggseg.type`, `ggseg.schema` (the ggseg.formats
atlas schema version it was built against).

## Usage in ggsegpy

```python
from ggsegpy import fetch_atlas

# Downloads from this repo's releases, caches locally
schaefer = fetch_atlas("schaefer_400_7n")
```

## Manual Trigger

To re-export an atlas, run its own workflow against its latest release:

```bash
gh workflow run export-python-atlas.yaml -R ggsegverse/ggsegSchaefer
```

To rebuild the index without waiting for the daily run:

```bash
gh workflow run build-registry.yml
```

## Available Atlases

See [registry.json](registry.json) for the current list.

| Source | Count |
|--------|-------|
| [ggsegverse r-universe](https://ggsegverse.r-universe.dev) | ~22 atlas packages |

## License

Atlas data is subject to the original atlas licenses. See individual R package documentation for details.
