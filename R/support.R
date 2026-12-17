# A reconstruction may change the SDK word and the entire pixel plane.
# Carry both observations. No original plane is expected for a raw-only file.
.original_plane <- function(z, stored_flag) {
  status <- z$provenance$stored_quality_status
  .guard(
    identical(z$before$measurement_flags, stored_flag),
    "identity", "Original frame quality changed or is unavailable."
  )
  if (identical(status, "no_stored_image")) return(NULL)
  d <- dim(z$values)[1:2]
  if (!identical(status, "available")) return(matrix(NA_integer_, d[1], d[2]))
  .guard(
    is.numeric(z$stored_quality) && identical(dim(z$stored_quality), d),
    "quality", "Inconsistent original quality plane."
  )
  z$stored_quality
}

# Delivered values and evidence for a physical measurement are distinct.
.stored_cube <- function(x) {
  if (x$backend == "series") {
    return(all(vapply(x$metadata$sources, .stored_cube, logical(1))))
  }
  x$backend == "tivita" ||
    (x$backend == "cuvis" && x$stream == "cube" && x$metadata$mode == "stored")
}

.native_contract <- function() {
  list(scope = "native", calibrated = FALSE, rule = "native-v1")
}

.cube_support <- function(z, shape) {
  mask <- z$quality
  if (is.null(mask)) mask <- matrix(NA_integer_, shape[1], shape[2])
  a <- .reader_api("cuvis.r", "cuvis_quality")(
    z$frame_flags, mask, domain = "native"
  )
  .guard(
    identical(a$evidence$contract, "cuvis-quality-v1") &&
      identical(a$evidence$scope, "cube") &&
      isFALSE(a$evidence$calibration_verified) &&
      is.logical(a$eligible) && identical(dim(a$eligible), shape[1:2]) &&
      identical(dim(mask), shape[1:2]) &&
      !any(a$eligible %in% TRUE & (is.na(mask) | mask != 0)),
    "quality", "Inconsistent cube quality evidence."
  )
  reasons <- a$frame_reasons
  if (anyNA(mask)) reasons <- c(reasons, "missing_pixel_quality")
  if (!length(reasons)) reasons <- "no_frame_warning"
  list(
    spatial = a$eligible,
    valid = array(a$eligible, shape),
    reason = paste(reasons, collapse = "+")
  )
}

.scan_support <- function(z, expected) {
  a <- .reader_api("tivis.r", "tivis_numeric_support")(z, expected)
  .guard(
    identical(a$basis, "finite_native") && isFALSE(a$calibrated) &&
      identical(a$qc, expected) && identical(a$context, expected$context) &&
      .text(a$context) && is.null(a$quality) &&
      is.logical(a$valid) && identical(dim(a$valid), dim(z$data)) &&
      is.logical(a$spatial) && identical(dim(a$spatial), dim(z$data)[1:2]),
    "quality", "Inconsistent scan quality evidence."
  )
  list(
    spatial = a$spatial, valid = a$valid,
    reason = paste("no_pixel_quality", a$context, sep = "+")
  )
}

.support_digest <- function(b) {
  .hash(list(
    b$provenance$product, b$frames$support_reason, b$frames$frame_flags,
    b$frames$slot, b$frames$time, b$quality, b$valid, b$spatial, b$band_valid
  ))
}

.observation_digest <- function(b) {
  # Bind the actual observation as well as the request. Cache location is
  # operational metadata and may differ between equivalent reads.
  p <- b$provenance
  p$observation_sha256 <- p$cache_key <- NULL
  .hash(list(
    .portable_record(list(p, b$frames, b$geometry, b$quantity, b$bands)),
    .store_hash(b$values), .store_hash(b$stored_quality)
  ))
}

hv_validate_block <- function(block, expected = NULL) {
  .block_shape(block)
  .guard(
    inherits(block, "hv_block") &&
      (is.null(expected) || identical(block$provenance$product, expected)),
    "identity", "Expected an indexed block from the selected product."
  )
  invisible(TRUE)
}

.check_support <- function(b) {
  p <- b$provenance
  if (
    identical(p$policy, "native") || !is.null(p[["support"]]) ||
      !is.null(p$support_digest) || !is.null(p$observation_sha256) ||
      !is.null(b$frames$support_reason) ||
      !is.null(b$frames$support_scope)
  ) {
    .guard(
      identical(p$policy, "native") &&
        identical(p[["support"]], .native_contract()) &&
        is.character(b$frames$support_reason) &&
        !anyNA(b$frames$support_reason) &&
        all(nzchar(b$frames$support_reason)) &&
        identical(b$quantity, .quantity()) &&
        identical(b$frames$support_scope, rep("native", nrow(b$frames))) &&
        identical(p$support_digest, .support_digest(b)),
      "quality", "Native support changed. Read the original block again."
    )
    .guard(
      identical(p$observation_sha256, .observation_digest(b)),
      "identity", "Missing or changed native data. Read the source again."
    )
  }
}

.analysis_scope <- function(block, policy) {
  .guard(
    policy == "strict" || is.null(block$provenance$support),
    "quality", "Native scope cannot include unresolved samples."
  )
}

hv_quality_report <- function(block) {
  d <- .block_shape(block)
  f <- block$frames
  f$scope <- if (!is.null(block$provenance$calibration)) {
    "reference"
  } else if (is.null(f$support_scope)) {
    "joint"
  } else {
    f$support_scope
  }
  counts <- lapply(seq_len(d[4]), function(j) {
    v <- block$valid[, , , j]
    q <- block$quality[, , j]
    data.frame(
      pixels = length(q), word_missing = sum(is.na(q)),
      word_nonzero = sum(q != 0, na.rm = TRUE),
      original_nonzero = if (!is.null(block$stored_quality)) {
        sum(block$stored_quality[, , j] != 0, na.rm = TRUE)
      } else {
        NA_integer_
      },
      samples = length(v), included = sum(v %in% TRUE),
      excluded = sum(v %in% FALSE), unknown = sum(is.na(v)),
      coverage = sum(v %in% TRUE) / length(v),
      unit = block$quantity$unit
    )
  })
  cbind(f, do.call(rbind, counts))
}
