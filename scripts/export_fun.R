# Shared by ggsegpy-data (registry) and ggseg.py (bundled atlases):
# ggseg.py/scripts/rebuild_atlases.R sources this file from GitHub.
#
# One parquet file per atlas, one row per label, nested columns for the
# geometry so nothing is repeated:
#   label                 string
#   <core columns>        hemi, region, display, ... ; null on context rows
#   color                 string; null on context rows
#   context               bool: geometry with no core row (medial wall, outline)
#   geometry              list<struct<view: string, wkb: binary>>
#   vertex_indices        list<int32>, 0-based into the shared surface mesh
#   mesh                  struct<x, y, z: list<double>, i, j, k: list<int32>>,
#                         faces 0-based
#   centerline, tangents  list<struct<x, y, z: double>>
# File metadata: ggseg.atlas, ggseg.type, ggseg.schema (the ggseg.formats
# atlas schema version the file was built against).

null_or <- function(values, where, n, labels) {
  if (length(values) != length(where)) stop("null_or: values and positions differ in length")
  if (anyNA(where)) {
    stop("Labels with geometry but no core or 2D row: ", paste(labels[is.na(where)], collapse = ", "))
  }
  out <- vector("list", n)
  out[where] <- values
  out
}

# Faces are rebased to 0. Without a declared face_index_base, an index 0
# proves 0-based and an index equal to the vertex count proves 1-based.
rebase_faces <- function(mesh) {
  faces <- as.matrix(mesh$faces)
  n <- nrow(mesh$vertices)
  base <- attr(mesh, "face_index_base")
  if (is.null(base)) {
    base <- if (min(faces) == 0) 0L else if (max(faces) == n) 1L else
      stop("index base is ambiguous: no face_index_base, no index 0 and no index ", n)
  }
  faces <- faces - base
  stopifnot(min(faces) >= 0, max(faces) < n)
  faces
}

mesh_struct <- function(mesh) {
  faces <- rebase_faces(mesh)
  list(
    x = mesh$vertices$x, y = mesh$vertices$y, z = mesh$vertices$z,
    i = as.integer(faces[, 1]), j = as.integer(faces[, 2]), k = as.integer(faces[, 3])
  )
}

points_frame <- function(m) {
  m <- as.matrix(m)
  data.frame(x = m[, 1], y = m[, 2], z = m[, 3])
}

atlas_table <- function(atlas) {
  core <- ggseg.formats::atlas_core(atlas)
  core$color <- unname(ggseg.formats::atlas_plot_palette(atlas)[core$label])
  labels <- core$label

  geometry <- NULL
  if (ggseg.formats::has_atlas_geom(atlas)) {
    sf_data <- ggseg.formats::atlas_sf(atlas)
    labels <- union(labels, unique(sf_data$label))
    wkb <- unclass(sf::st_as_binary(sf::st_geometry(sf_data)))
    by_label <- split(seq_len(nrow(sf_data)), sf_data$label)
    geometry <- null_or(
      lapply(by_label, function(i) data.frame(view = sf_data$view[i], wkb = I(wkb[i]))),
      match(names(by_label), labels), length(labels), names(by_label)
    )
  }

  rows <- data.frame(label = labels)
  rows <- merge(rows, core, by = "label", all.x = TRUE, sort = FALSE)
  rows <- rows[match(labels, rows$label), ]
  rows$context <- !(labels %in% core$label)
  columns <- c(as.list(rows), list(geometry = geometry))

  if (ggseg.formats::has_atlas_vertices(atlas)) {
    v <- ggseg.formats::atlas_vertices(atlas)
    columns$vertex_indices <- null_or(lapply(v$vertices, as.integer), match(v$label, labels), length(labels), v$label)
  }
  if (ggseg.formats::has_atlas_meshes(atlas)) {
    m <- ggseg.formats::atlas_meshes(atlas)
    structs <- Map(
      function(mesh, label) {
        tryCatch(mesh_struct(mesh), error = function(e) {
          stop(label, ": ", conditionMessage(e), call. = FALSE)
        })
      },
      m$mesh, m$label
    )
    where <- match(m$label, labels)
    # A data.frame of list columns becomes a struct of lists; rows without a
    # mesh get null lists.
    mesh <- data.frame(row.names = seq_along(labels))
    for (field in c("x", "y", "z", "i", "j", "k")) {
      mesh[[field]] <- null_or(lapply(structs, `[[`, field), where, length(labels), m$label)
    }
    columns$mesh <- mesh
  }
  if (ggseg.formats::has_atlas_centerlines(atlas)) {
    cl <- ggseg.formats::atlas_centerlines(atlas)
    where <- match(cl$label, labels)
    columns$centerline <- null_or(lapply(cl$points, points_frame), where, length(labels), cl$label)
    columns$tangents <- null_or(lapply(cl$tangents, points_frame), where, length(labels), cl$label)
  }
  columns <- Filter(Negate(is.null), columns)

  table <- do.call(arrow::arrow_table, columns)
  table$metadata$ggseg.atlas <- ggseg.formats::atlas_name(atlas)
  table$metadata$ggseg.type <- ggseg.formats::atlas_type(atlas)
  table$metadata$ggseg.schema <- as.character(ggseg.formats::atlas_schema(atlas))
  # R's arrow records the writer's R version in an `r` key; it is R-only
  # serialisation and would make identical exports differ across R versions.
  table$metadata$r <- NULL
  table
}

export_atlas <- function(atlas, atlas_name, out_dir) {
  cat("  Exporting:", atlas_name, "\n")
  dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)
  table <- atlas_table(atlas)
  out_file <- file.path(out_dir, paste0(atlas_name, ".parquet"))
  arrow::write_parquet(table, out_file, compression = "zstd")
  cat("    Wrote:", out_file, "(", table$num_rows, "rows )\n")
}

# Self-checks for the guards above, run whenever this file is sourced.
local({
  stopifnot(inherits(try(null_or(list(1), NA_integer_, 1, "x"), silent = TRUE), "try-error"))
  one_based <- list(vertices = data.frame(x = 1:3, y = 1:3, z = 1:3), faces = data.frame(i = 1L, j = 2L, k = 3L))
  stopifnot(identical(min(rebase_faces(one_based)), 0L))
  ambiguous <- list(vertices = data.frame(x = 1:3, y = 1:3, z = 1:3), faces = data.frame(i = 1L, j = 2L, k = 2L))
  stopifnot(inherits(try(rebase_faces(ambiguous), silent = TRUE), "try-error"))
})
