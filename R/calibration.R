.reference_reader <- function(h) {
  .guard(inherits(h, "hv_reader"), "closed", "Open the acquisition first.")
  hv_validate(h)
  x <- .src(h)
  .guard(
    x$backend %in% c("cuvis", "tivita") && x$stream == "cube",
    "profile", "Use a single instrument source and its cube stream."
  )
  .guard(
    identical(.stamp(h$path), h$stamp) &&
      identical(.file_hash(h$path), x$source_sha256),
    "identity", "The acquisition changed while open."
  )
  x
}

hv_calibration_audit <- function(h, slots = NULL, verify_content = FALSE) {
  x <- .reference_reader(h)
  s <- unique(.sel(slots, x$shape[4]))
  f <- x$frames[s, , drop = FALSE]
  if (x$backend == "tivita") {
    .cache_source(h, 1L)
    return(list(
      acquisition = f, qc = x$metadata$qc, profile = x$profile,
      provenance = list(
        source_sha256 = x$source_sha256,
        calibration_verified = FALSE,
        required = "Independent reference certificate and quality evidence"
      )
    ))
  }
  z <- .reader_api("cuvis.r", "cuvis_calibration_audit")(
    h$session, slots = s, verify_content = verify_content,
    source_sha256 = x$source_sha256
  )
  i <- match(s, z$acquisition$slot)
  flags <- z$acquisition$frame_flags[i]
  .guard(
    identical(z$provenance$source_sha256, x$source_sha256) &&
      isFALSE(z$provenance$calibration_verified) &&
      !anyNA(i) && identical(flags, f$stored_flags),
    "identity", "Calibration audit disagrees with the stored acquisition."
  )
  z$frames <- f
  z
}

.reference_protocol <- function(path, ref) {
  # Parse the very bytes whose hash the acquisition certificate pins.
  bytes <- readBin(path, "raw", n = 1048577L)
  .guard(
    length(bytes) <= 1048576L &&
      identical(
        digest::digest(bytes, "sha256", serialize = FALSE),
        ref$roles$sample$protocol_sha256
      ),
    "identity", "Invalid or changed calibration protocol."
  )
  p <- jsonlite::parse_json(rawToChar(bytes), simplifyVector = TRUE)
  limit <- p[["max_uncertainty"]]
  .guard(
    is.list(p) && !anyDuplicated(names(p)) &&
      .text(p[["id"]]) && .text(p[["evidence"]]) &&
      .text(p[["uncertainty_evidence"]]) &&
      isTRUE(p[["independent"]]) &&
      is.numeric(limit) && length(limit) == 1L &&
      is.finite(limit) && limit > 0,
    "quality", "Require a reviewed independent uncertainty model and limit."
  )
  p
}

.reference_scale <- function(z, u, p) {
  r <- z$reference
  a <- u[["signal"]]
  .guard(
    identical(names(u), "signal") && is.numeric(a) &&
      identical(dim(a), dim(z$data)) && all(is.finite(a) & a > 0),
    "quality", "Supply positive standard uncertainties on the signal grid."
  )
  y <- z$data * r$scale
  left <- a * r$scale
  right <- abs(z$data) * r$scale_uncertainty
  large <- pmax(left, right)
  small <- pmin(left, right)
  std <- large * sqrt(1 + (small / large)^2)
  valid <- array(z$qa, dim(y)) & is.finite(y) & y >= 0 &
    is.finite(std) & std > 0 & std <= p$max_uncertainty
  y[!valid] <- std[!valid] <- NA_real_
  list(
    values = y, valid = valid, std = std, spatial = z$qa,
    model = "independent-scale-v1", gain = r$scale,
    scale_uncertainty = r$scale_uncertainty
  )
}

.reference_pair <- function(z, u, p) {
  r <- z$reference
  .guard(
    isTRUE(r$pair_ready) && is.data.frame(p$panel) &&
      is.numeric(p[["gain"]]) && length(p$gain) == 1L &&
      is.finite(p$gain) && p$gain > 0 &&
      identical(names(p$panel), c("wavelength", "reflectance", "std")) &&
      is.numeric(p$panel$wavelength) &&
      identical(as.numeric(p$panel$wavelength), r$profile$wavelengths) &&
      is.numeric(p$panel$std) && is.numeric(p$panel$reflectance) &&
      all(is.finite(p$panel$std) & p$panel$std > 0) &&
      all(p$panel$reflectance > 0 & p$panel$reflectance <= 1) &&
      setequal(names(u), c("signal", "dark", "white")),
    "quality", "Require complete raw QA, uncertainties and panel evidence."
  )
  capture <- function(key, data, qa) {
    id <- r$roles[[key]]
    id$role <- if (key == "sample") "signal" else key
    # The reviewed effective gain is separate from the two dial settings.
    id$gain <- p$gain
    id$verified <- id$linear <- TRUE
    external <- structure(list(
      verified = TRUE, raw_linear = TRUE, source_sha256 = id$source_sha256,
      certificate_sha256 = r$certificate_sha256, qa_sha256 = id$qa_sha256
    ), class = "hs_external_qa")
    metadata <- list(
      source = "TIVITA", processing_mode = "raw", encoding = "linear",
      reference = id, acquisition_qc = id$qc, external_qa = external,
      selection = list(z$source_rows, z$source_cols, z$bands),
      sample_valid = is.finite(data)
    )
    .reader_api("hyperspectR", "hsi_cube")(
      data, z$wavelengths, metadata = metadata, mask = qa
    )
  }
  panel <- p$panel[z$bands, , drop = FALSE]
  u$panel <- panel$std
  fit <- .reader_api("hyperspectR", "hs_reference_calibrate")(
    capture("sample", z$data, z$qa),
    capture("dark", z$dark, z$dark_qa),
    capture("white", z$white, z$white_qa),
    panel[c("wavelength", "reflectance")], u, p
  )
  .reader_api("hyperspectR", "hs_reference_validate")(fit)
  list(
    values = fit$cube$data, valid = fit$valid, std = fit$uncertainty,
    spatial = z$qa & z$dark_qa & z$white_qa, model = fit$provenance$method,
    gain = NA_real_, result = fit$digest,
    counts = vapply(fit$flags, sum, numeric(1), na.rm = TRUE)
  )
}

.reference_hash <- function(b) {
  # Hash typed numeric planes separately from portable metadata.
  p <- b$provenance
  p$product <- NULL
  .hash(list(
    .portable_record(list(p, b$frames, b$geometry, b$quantity, b$bands)),
    .store_hash(b$values), .store_hash(b$uncertainty),
    .store_hash(b$quality), .store_hash(b$valid),
    .store_hash(b$spatial), .store_hash(b$band_valid)
  ))
}

hv_validate_calibration <- function(block, expected = NULL) {
  b <- block
  v <- b$valid
  u <- b$uncertainty
  p <- b$provenance
  .guard(
    inherits(b, "hv_block") && identical(p$policy, "strict") &&
      identical(p$backend, "tivita") &&
      identical(p$calibration$contract, "reference-v1") &&
      .text(b$frames$calibration_id) &&
      identical(b$frames$calibration_id, p$calibration$reference_id) &&
      isTRUE(b$quantity$applied) && identical(b$quantity$unit, "fraction") &&
      identical(b$quantity$domain, "reflectance") &&
      length(b$frames$frame_flags) == 1L && is.na(b$frames$frame_flags) &&
      is.null(b$frames$stored_flags) && !is.null(b$quality) &&
      is.null(b$stored_quality) && all(is.na(b$quality)) &&
      is.logical(v) && !anyNA(v) && is.numeric(u) &&
      identical(dim(u), dim(b$values)) && identical(dim(u), dim(v)) &&
      is.logical(b$spatial) && is.logical(b$band_valid) &&
      all(!v | array(b$spatial, dim(v))) &&
      all(!v | array(rep(b$band_valid, each = prod(dim(v)[1:2])), dim(v))) &&
      all(is.finite(u[v]) & u[v] > 0) &&
      all(is.finite(b$values[v])) &&
      all(is.na(u[!v])) && all(is.na(b$values[!v])) &&
      identical(.reference_hash(b), p$product) &&
      (is.null(expected) || identical(expected, p$product)),
    "identity", "Missing, inconsistent or altered reference product."
  )
  invisible(TRUE)
}

hv_reference_block <- function(
  h, reference, certificate, materials, uncertainty,
  rows = NULL, cols = NULL, bands = NULL,
  space = c("storage", "display")
) {
  x <- .reference_reader(h)
  space <- match.arg(space)
  .guard(
    x$backend == "tivita" &&
      identical(reference$source_sha256, x$source_sha256) &&
      identical(reference$qc, x$metadata$qc) &&
      reference$method %in% c("scale", "pair") &&
      identical(x$profile$row_order, reference$profile$row_order) &&
      all(is.na(x$profile$wavelengths)) && is.na(x$profile$scale),
    "profile", "Use an unscaled scan with matching acquisition evidence."
  )
  b <- .sel(bands, x$shape[3])
  d <- lengths(list(.sel(rows, x$shape[1]), .sel(cols, x$shape[2]), b))
  needed <- prod(d) * 768 + prod(x$shape[1:2]) * 32 + 2^20
  .guard(
    needed <= h$budget && all(diff(b) > 0),
    "resource", "Use increasing unique bands and a smaller window."
  )
  out <- hv_read_block(h, rows = rows, cols = cols, bands = b, space = space)
  z <- .reader_api("tivis.r", "tivis_read_reference")(
    h$path, reference, certificate, materials, rows, cols, b, space
  )
  .guard(
    identical(z$reference, reference) &&
      identical(z$qc$context, "ambient_clear") &&
      identical(z$source_rows, out$geometry$rows) &&
      identical(z$source_cols, out$geometry$cols) &&
      identical(z$bands, b) && identical(dim(z$data), d) &&
      identical(as.numeric(out$values), as.numeric(z$data)) &&
      is.logical(z$qa) && !anyNA(z$qa) && identical(dim(z$qa), d[1:2]),
    "identity", "Reference or selected native samples disagree."
  )
  p <- .reference_protocol(materials[["protocol"]], reference)
  y <- switch(reference$method,
    scale = .reference_scale(z, uncertainty, p),
    pair = .reference_pair(z, uncertainty, p)
  )
  out$values <- array(y$values, c(d, 1L))
  out$valid <- array(y$valid, c(d, 1L))
  out$uncertainty <- array(y$std, c(d, 1L))
  out$spatial <- array(y$spatial, c(d[1:2], 1L))
  out$bands$wavelength <- z$wavelengths
  out$bands$wavelength_evidence <- "reference"
  out$bands$uncertainty_nm <- reference$uncertainty_nm[b]
  out$frames$calibration_id <- reference$id
  out$quantity <- list(
    domain = "reflectance", unit = "fraction", gain = y$gain, offset = 0,
    applied = TRUE
  )
  out$provenance$estimated_bytes <- needed
  out$provenance$calibration <- list(
    contract = "reference-v1", method = reference$method, model = y$model,
    reference_id = reference$id, protocol_id = p$id,
    certificate_sha256 = reference$certificate_sha256,
    materials = as.list(reference$materials_sha256),
    response_id = reference$profile$response_id,
    input_product = out$provenance$product,
    input_uncertainty = .hash(uncertainty),
    max_uncertainty = p$max_uncertainty,
    scale_uncertainty = y$scale_uncertainty,
    result = y$result, flags = as.list(y$counts),
    above_one = sum(y$values > 1, na.rm = TRUE)
  )
  out$provenance$product <- .reference_hash(out)
  hv_validate_calibration(out)
  out
}
