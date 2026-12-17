# Explicitly transposed horizontal axes compensate for rhdf5's default
# dimension reversal. In a row-major reader signal has shape t,b,y,x.
.swap <- function(v) aperm(v, c(2L, 1L, seq_along(dim(v))[-(1:2)]))
.mask_words <- function(x) {
  y <- array(as.integer(x), dim(x))
  y[is.na(y)] <- 2L
  y
}
.unmask <- function(x) {
  x <- array(as.integer(x), dim(x))
  .guard(all(x %in% 0:2), "quality", "Invalid quality state.")
  x[x == 2L] <- NA_integer_
  x == 1L
}
.datasets <- function(b) {
  q <- b$quality
  q[is.na(q)] <- -1L
  datasets <- list(
    signal = .swap(b$values),
    quality = .swap(q),
    valid = .swap(.mask_words(b$valid)),
    spatial = .swap(.mask_words(b$spatial)),
    band_valid = .mask_words(b$band_valid)
  )
  if (!is.null(b$stored_quality)) {
    original <- b$stored_quality
    original[is.na(original)] <- -1L
    datasets$stored_quality <- .swap(original)
  }
  if (!is.null(b$uncertainty)) datasets$uncertainty <- .swap(b$uncertainty)
  datasets
}
.store_hash <- function(x) {
  .hash(list(dim(x), as.numeric(x)))
}
.portable_record <- function(meta) {
  as.character(jsonlite::toJSON(
    meta,
    auto_unbox = TRUE,
    na = "null",
    null = "null",
    digits = 17,
    force = TRUE
  ))
}
.block_shape <- function(b) {
  d <- dim(b$values)
  .guard(
    length(d) == 4L &&
      all(d > 0) &&
      identical(d, dim(b$valid)) &&
      identical(dim(b$spatial), d[c(1, 2, 4)]) &&
      identical(dim(b$quality), dim(b$spatial)) &&
      (is.null(b$stored_quality) ||
         identical(dim(b$stored_quality), dim(b$quality))) &&
      identical(dim(b$band_valid), d[3:4]) &&
      nrow(b$frames) == d[4] &&
      nrow(b$bands) == d[3] &&
      identical(b$provenance$schema, "hsi/v1") &&
      .text(b$provenance$product),
    "identity",
    "Inconsistent spectral block."
  )
  .check_support(b)
  if (
    !is.null(b$uncertainty) || !is.null(b$provenance$calibration) ||
      !is.null(b$frames$calibration_id)
  ) {
    hv_validate_calibration(b)
  }
  d
}
hv_write_block <- function(
  block,
  path,
  chunk = c(32L, 32L, 16L, 1L),
  budget_bytes = 512 * 1024^2
) {
  .need("rhdf5", "h5write")
  d <- .block_shape(block)
  .guard(
    .text(path) && dir.exists(dirname(path)) && !file.exists(path),
    "conflict",
    "Choose a new file in an existing directory."
  )
  .guard(
    prod(d) * 96 <= .budget(budget_bytes),
    "resource",
    "Split this block before writing."
  )
  .guard(
    length(chunk) == 4L,
    "bounds",
    "Supply four positive chunk extents in R order."
  )
  chunk <- pmin(.sel(chunk, .Machine$integer.max), d)
  lock <- paste0(path, ".lock")
  .guard(
    dir.create(lock, showWarnings = FALSE),
    "conflict",
    "Generation is locked."
  )
  on.exit(unlink(lock, recursive = TRUE), add = TRUE)
  tmp <- tempfile(".block-", tmpdir = dirname(path), fileext = ".h5")
  on.exit(unlink(tmp), add = TRUE)
  .guard(rhdf5::h5createFile(tmp), "resource", "Could not stage HDF5 output.")
  a <- .datasets(block)
  native <- !isTRUE(block$quantity$applied)
  sigtype <- "H5T_IEEE_F64LE"
  if (native && identical(block$provenance$backend, "tivita")) {
    sigtype <- "H5T_IEEE_F32LE"
  }
  if (
    native &&
      identical(block$provenance$backend, "cuvis") &&
      all(
        is.finite(a$signal) &
          a$signal >= 0 &
          a$signal <= 65535 &
          a$signal == floor(a$signal)
      )
  ) {
    sigtype <- "H5T_STD_U16LE"
  }
  for (key in names(a)) {
    v <- a[[key]]
    type <- switch(
      key,
      signal = sigtype,
      uncertainty = "H5T_IEEE_F64LE",
      quality = "H5T_STD_I32LE",
      stored_quality = "H5T_STD_I32LE",
      "H5T_STD_U8LE"
    )
    ck <- switch(
      length(dim(v)) - 1L,
      chunk[3:4],
      chunk[c(2, 1, 4)],
      chunk[c(2, 1, 3, 4)]
    )
    .guard(
      rhdf5::h5createDataset(
        tmp,
        key,
        dims = dim(v),
        H5type = type,
        chunk = ck,
        level = 1
      ),
      "resource",
      "Could not create chunked dataset."
    )
    rhdf5::h5write(v, tmp, key)
  }
  meta <- unclass(block)[setdiff(names(block), c("values", names(a)))]
  portable <- .portable_record(meta)
  typed <- as.character(jsonlite::serializeJSON(meta, digits = 17))
  checks <- c(
    vapply(a, .store_hash, character(1)),
    .hash(portable),
    .hash(typed)
  )
  rhdf5::h5write(portable, tmp, "record_json")
  rhdf5::h5write(typed, tmp, "typed_json")
  rhdf5::h5write(.hash(unname(checks)), tmp, "commit_sha256")
  .guard(!file.exists(path), "conflict", "Output appeared during write.")
  invisible(hv_load_block(
    tmp,
    expected = block$provenance$product,
    budget_bytes = budget_bytes
  ))
  .guard(
    file.rename(tmp, path),
    "resource",
    "Could not publish verified generation."
  )
  invisible(path)
}

hv_load_block <- function(path, expected = NULL, budget_bytes = 512 * 1024^2) {
  .need("rhdf5", "h5read")
  .guard(.text(path) && file.exists(path), "unavailable", "Missing HDF5 block.")
  ls <- rhdf5::h5ls(path, recursive = FALSE)
  names <- c("signal", "quality", "valid", "spatial", "band_valid")
  if ("stored_quality" %in% ls$name) names <- c(names, "stored_quality")
  if ("uncertainty" %in% ls$name) names <- c(names, "uncertainty")
  .guard(
    setequal(ls$name, c(names, "record_json", "typed_json", "commit_sha256")) &&
      all(ls$otype == "H5I_DATASET"),
    "identity",
    "Incomplete block."
  )
  sizes <- vapply(
    strsplit(ls$dim, " x ", fixed = TRUE),
    function(v) prod(as.double(v)),
    numeric(1)
  )
  .guard(
    all(is.finite(sizes) & sizes >= 1) &&
      sum(sizes) * 24 <= .budget(budget_bytes),
    "resource",
    "Stored block exceeds working budget."
  )
  read <- function(key) rhdf5::h5read(path, key, drop = FALSE)
  a <- lapply(names, read)
  names(a) <- names
  portable <- as.character(read("record_json"))
  typed <- as.character(read("typed_json"))
  checks <- c(
    vapply(a, .store_hash, character(1)),
    .hash(portable),
    .hash(typed)
  )
  .guard(
    identical(as.character(read("commit_sha256")), .hash(unname(checks))),
    "identity",
    "Damaged or incomplete block."
  )
  meta <- jsonlite::unserializeJSON(typed)
  # A writer can checksum two conflicting accounts of the same acquisition.
  # Parse only when needed so whitespace changes do not break interchange.
  projected <- .portable_record(meta)
  agree <- identical(portable, projected) ||
    tryCatch(
      identical(
        jsonlite::parse_json(portable),
        jsonlite::parse_json(projected)
      ),
      error = function(e) FALSE
    )
  .guard(agree, "identity", "Portable and typed spectral records disagree.")
  q <- .swap(a$quality)
  q[q < 0] <- NA_integer_
  storage.mode(a$signal) <- "double"
  b <- structure(
    c(
      list(
        values = .swap(a$signal),
        quality = q,
        valid = .unmask(.swap(a$valid)),
        spatial = .unmask(.swap(a$spatial)),
        band_valid = .unmask(a$band_valid)
      ),
      meta
    ),
    class = "hv_block"
  )
  if (!is.null(a$stored_quality)) {
    original <- .swap(a$stored_quality)
    original[original < 0] <- NA_integer_
    b$stored_quality <- original
  }
  if (!is.null(a$uncertainty)) b$uncertainty <- .swap(a$uncertainty)
  .block_shape(b)
  if (!is.null(expected)) {
    .guard(
      identical(expected, b$provenance$product),
      "identity",
      "Block does not match the requested product."
    )
  }
  b
}

hv_scan_series <- function(
  scans,
  group,
  ticks,
  registration = NULL,
  exposure = NULL,
  tick_seconds = .001
) {
  .guard(
    is.list(scans) && length(scans) > 1L && .text(group),
    "identity",
    "Supply a linked scan series."
  )
  .guard(
    .text(registration) && .text(exposure),
    "geometry",
    "Require verified same-grid registration and an exposure policy."
  )
  first <- scans[[1L]]
  for (x in scans) {
    hv_validate(x)
    .guard(
      x$shape[4] == 1L &&
        identical(first$shape, x$shape) &&
        identical(first$bands, x$bands) &&
        identical(first$quantity, x$quantity) &&
        identical(first$profile$row_order, x$profile$row_order) &&
        first$backend == x$backend,
      "geometry",
      "Registered repeats require matching native grids, units and band axes."
    )
  }
  sha <- vapply(scans, function(x) x$source_sha256, character(1))
  .guard(
    !anyDuplicated(sha),
    "identity",
    "Exact copies are not repeat acquisitions."
  )
  n <- length(scans)
  v <- .descriptor(
    "series",
    .hash(sha),
    first$stream,
    c(first$shape[1:3], n),
    list(registration = registration, exposure = exposure),
    ticks,
    tick_seconds,
    frame_flags = unlist(lapply(scans, function(x) x$frames$frame_flags)),
    quantity = first$quantity,
    wavelengths = first$bands$wavelength,
    band_valid = do.call(cbind, lapply(scans, function(x) x$band_valid)),
    acquisition_id = group,
    metadata = list(sources = scans),
    topology = "registered_scans"
  )
  v$bands <- first$bands
  if (!is.null(first$frames$stored_flags)) {
    v$frames$stored_flags <- unlist(lapply(scans, function(x) {
      x$frames$stored_flags
    }))
  }
  v$frames$source_sha256 <- sha
  v$frames$frame_id <- vapply(
    scans,
    function(x) x$frames$frame_id,
    character(1)
  )
  v$frames$acquisition_id <- vapply(
    scans,
    function(x) x$frames$acquisition_id,
    character(1)
  )
  v <- .seal(v)
  hv_validate(v, "time")
  v
}
