# ggsegpy-data <img src="man/figures/logo.png" align="right" height="139" alt="ggsegpy-data logo" />

Brain atlas data for [ggsegpy](https://github.com/ggsegverse/ggsegpy), auto-synced from the [ggsegverse r-universe](https://ggsegverse.r-universe.dev).

## How It Works

1. **Weekly sync** checks [ggsegverse.r-universe.dev](https://ggsegverse.r-universe.dev/api/packages) for atlas updates
2. **Changed atlases** (by SHA/version) are exported from R to compressed parquet
   via `scripts/export_atlas.R`; the format is defined once in
   `scripts/export_fun.R`, which ggsegpy also sources to rebuild its bundled
   atlases
3. **GitHub releases** host the parquet files with checksums
4. **registry.json** tracks all available atlases and their download URLs

## Registry Format

```json
{
  "ggsegSchaefer": {
    "version": "2.0.0",
    "sha": "abc123...",
    "title": "Schaefer Atlas for the 'ggseg' Ecosystem",
    "exported": true,
    "release_tag": "ggsegSchaefer-v2.0.0",
    "files": [
      {
        "name": "schaefer_400_7n.parquet",
        "url": "https://github.com/ggsegverse/ggsegpy-data/releases/download/...",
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

To force re-export an atlas:

```bash
gh workflow run sync-atlases.yml -f atlas=ggsegSchaefer
```

To re-export all atlases:

```bash
gh workflow run sync-atlases.yml -f force_all=true
```

## Available Atlases

See [registry.json](registry.json) for the current list.

| Source | Count |
|--------|-------|
| [ggsegverse r-universe](https://ggsegverse.r-universe.dev) | ~22 atlas packages |

## License

Atlas data is subject to the original atlas licenses. See individual R package documentation for details.
