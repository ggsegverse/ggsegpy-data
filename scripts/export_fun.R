# Shared by ggsegpy-data (registry) and ggseg.py (bundled atlases):
# ggseg.py/export_atlases.R sources this file from GitHub.
#
# Output per atlas (parquet, zstd):
#   {name}_core.parquet  atlas_core() columns + color
#   {name}_2d.parquet    label, view, geometry_wkt
#   {name}_3d.parquet    cortical/cerebellar/hippocampal: label, vertex_indices (0-based)
#                        subcortical/white_matter: label, vertices_{x,y,z}, faces_{i,j,k} (0-based)
#                        tract: label, centerline, tangents (column-major n x 3)
#   {name}_nuclei.parquet cerebellar only: the deep nuclei meshes, as above
#   {name}_meta.json     atlas, type

write_table <- function(df, out_dir, atlas_name, suffix) {
  out_file <- file.path(out_dir, paste0(atlas_name, "_", suffix, ".parquet"))
  arrow::write_parquet(as.data.frame(df), out_file, compression = "zstd")
  cat("    Wrote:", out_file, "(", nrow(df), "rows )\n")
}

# One row per mesh: label, vertices_{x,y,z}, faces_{i,j,k}, faces 0-based.
mesh_table <- function(meshes) {
  df <- data.frame(label = meshes$label)
  mesh_column <- function(part, col, offset = 0L) {
    unname(lapply(meshes$mesh, function(m) m[[part]][[col]] - offset))
  }
  df$vertices_x <- mesh_column("vertices", "x")
  df$vertices_y <- mesh_column("vertices", "y")
  df$vertices_z <- mesh_column("vertices", "z")
  face_base <- min(vapply(meshes$mesh, function(m) min(as.matrix(m$faces)), numeric(1)))
  df$faces_i <- mesh_column("faces", "i", face_base)
  df$faces_j <- mesh_column("faces", "j", face_base)
  df$faces_k <- mesh_column("faces", "k", face_base)
  df
}

export_atlas <- function(atlas, atlas_name, out_dir) {
  cat("  Exporting:", atlas_name, "\n")
  dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

  core <- ggseg.formats::atlas_core(atlas)
  core$color <- unname(ggseg.formats::atlas_plot_palette(atlas)[core$label])
  write_table(core, out_dir, atlas_name, "core")

  if (ggseg.formats::has_atlas_geom(atlas)) {
    sf_data <- ggseg.formats::atlas_sf(atlas)
    write_table(
      data.frame(
        label = sf_data$label,
        view = sf_data$view,
        geometry_wkt = sf::st_as_text(sf::st_geometry(sf_data))
      ),
      out_dir, atlas_name, "2d"
    )
  }

  if (ggseg.formats::has_atlas_vertices(atlas)) {
    vertices <- ggseg.formats::atlas_vertices(atlas)
    df <- data.frame(label = vertices$label)
    df$vertex_indices <- unname(lapply(vertices$vertices, as.integer))
    write_table(df, out_dir, atlas_name, "3d")
  }
  if (ggseg.formats::has_atlas_meshes(atlas)) {
    # A cerebellar atlas carries both: vertices on the SUIT surface and
    # meshes for the deep nuclei, which go in their own table.
    suffix <- if (ggseg.formats::has_atlas_vertices(atlas)) "nuclei" else "3d"
    write_table(mesh_table(ggseg.formats::atlas_meshes(atlas)), out_dir, atlas_name, suffix)
  }
  if (ggseg.formats::has_atlas_centerlines(atlas)) {
    centerlines <- ggseg.formats::atlas_centerlines(atlas)
    flatten <- function(col) unname(lapply(centerlines[[col]], function(m) as.vector(as.matrix(m))))
    df <- data.frame(label = centerlines$label)
    df$centerline <- flatten("points")
    df$tangents <- flatten("tangents")
    write_table(df, out_dir, atlas_name, "3d")
  }

  meta <- list(
    atlas = ggseg.formats::atlas_name(atlas),
    type = ggseg.formats::atlas_type(atlas)
  )
  writeLines(
    jsonlite::toJSON(meta, auto_unbox = TRUE, pretty = TRUE),
    file.path(out_dir, paste0(atlas_name, "_meta.json"))
  )
}
