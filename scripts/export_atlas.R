#!/usr/bin/env Rscript
# Export every atlas exported by a ggseg atlas package to parquet.
# See export_fun.R for the output format.

args <- commandArgs(trailingOnly = TRUE)
if (length(args) < 1) {
  stop("Usage: export_atlas.R <package_name>")
}

package_name <- args[1]
cat("Exporting:", package_name, "\n")

options(repos = c(
  ggsegverse = "https://ggsegverse.r-universe.dev",
  CRAN = "https://cloud.r-project.org"
))

if (!requireNamespace(package_name, quietly = TRUE)) {
  install.packages(package_name)
}

source(file.path(dirname(sub("--file=", "", grep("--file=", commandArgs(), value = TRUE))), "export_fun.R"))

out_dir <- file.path("exports", package_name)
ns <- asNamespace(package_name)

atlases <- list()
for (obj_name in getNamespaceExports(ns)) {
  obj <- get(obj_name, envir = ns)
  atlas <- if (is.function(obj)) tryCatch(obj(), error = function(e) NULL) else obj
  if (ggseg.formats::is_ggseg_atlas(atlas)) {
    atlases[[obj_name]] <- atlas
  }
}

cat("Found atlases:", paste(names(atlases), collapse = ", "), "\n")
if (length(atlases) == 0) {
  cat("No ggseg_atlas objects found\n")
  quit(status = 0)
}

for (atlas_name in names(atlases)) {
  export_atlas(atlases[[atlas_name]], atlas_name, out_dir)
}

cat("Done exporting", package_name, "\n")
