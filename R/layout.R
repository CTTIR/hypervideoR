hv_quality_layout <- function(x, source_sha256, evidence) {
  hv_validate(x)
  .guard(
    inherits(x, "hv_sequence") && x$backend == "cuvis" &&
      x$stream == "cube" && x$metadata$mode == "stored" &&
      is.null(x$metadata$layout) && identical(x$source_sha256, source_sha256) &&
      .text(evidence) && nzchar(trimws(evidence)),
    "identity", "Supply a reviewed layout for this exact stored recording."
  )
  x$metadata$layout <- list(
    quality_layout = "column_major", source_sha256 = source_sha256,
    evidence = evidence, sdk = x$metadata$sdk
  )
  .seal(x)
}

.layout_slot <- function(h, slot, key, rows, cols, bands) {
  x <- .src(h)
  read <- .reader_api("cuvis.r", "cuvis_read_slot")
  layout <- x$metadata$layout
  if (is.null(layout) || key != "cube") {
    return(read(
      h$session, slot, key, rows, cols, bands, mode = x$metadata$mode
    ))
  }
  .guard(
    "quality_layout" %in% names(formals(read)), "unavailable",
    "Install a cuvis.r reader with explicit quality layout support."
  )
  z <- read(
    h$session, slot, key, rows, cols, bands, mode = "stored",
    quality_layout = layout$quality_layout
  )
  .guard(
    identical(z$provenance$quality_layout, layout$quality_layout),
    "identity", "Reader quality layout disagrees with the declaration."
  )
  z$provenance$layout_evidence <- layout
  z
}
