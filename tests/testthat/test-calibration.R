test_that("a reviewed layout is specific to the stored source", {
  path <- tempfile()
  on.exit(unlink(path))
  writeLines("capture", path)
  sha <- .file_hash(path)
  x <- .descriptor(
    "cuvis", sha, "cube", c(2L, 3L, 1L, 1L), list(),
    frame_flags = 2L, metadata = list(mode = "stored", sdk = "test")
  )
  x$frames$stored_flags <- 2L
  x <- .seal(x)
  expect_error(hv_quality_layout(x, "wrong", "audit"), class = "hv_identity")
  y <- hv_quality_layout(x, sha, "audit")
  expect_false(identical(x$interpretation, y$interpretation))
  expect_error(hv_quality_layout(y, sha, "again"), class = "hv_identity")
  h <- hv_open(hv_source(array(1, c(2, 3, 1))))
  expect_error(hv_calibration_audit(h), class = "hv_profile")
  h$path <- path
  h$stamp <- .stamp(path)
  h$descriptor <- y
  flag <- 2L
  api <- list(
    cuvis_calibration_audit = function(...) {
      list(
        acquisition = data.frame(slot = 1L, frame_flags = flag),
        provenance = list(source_sha256 = sha, calibration_verified = FALSE)
      )
    },
    cuvis_read_slot = function(..., quality_layout = "sdk") {
      list(
        values = array(1, c(2, 3, 1)), status = "ok", frame_flags = 2L,
        quality = matrix(0L, 2, 3),
        provenance = list(quality_layout = quality_layout)
      )
    }
  )
  local_mocked_bindings(.reader_api = function(package, symbol) api[[symbol]])
  expect_identical(hv_calibration_audit(h)$frames, x$frames)
  flag <- 0L
  expect_error(hv_calibration_audit(h), class = "hv_identity")
  b <- hv_read_block(h)
  expect_identical(b$provenance$details[[1]]$quality_layout, "column_major")
  expect_true(all(is.na(b$valid)))
  api$cuvis_read_slot <- function(...) NULL
  expect_error(hv_read_block(h), class = "hv_unavailable")
  hv_close(h)
  expect_error(hv_calibration_audit(h), class = "hv_closed")
})

test_that("a reviewed scale gives aligned uncertainty without device words", {
  path <- tempfile()
  protocol <- tempfile()
  on.exit(unlink(c(path, protocol)))
  writeLines("scan", path)
  p <- list(
    id = "test", evidence = "simulation", uncertainty_evidence = "bench",
    independent = TRUE, max_uncertainty = .1
  )
  jsonlite::write_json(p, protocol, auto_unbox = TRUE)
  qc <- list(context = "ambient_clear")
  profile <- list(
    row_order = "unknown", wavelengths = NA_real_, scale = NA_real_
  )
  sha <- .file_hash(path)
  x <- .descriptor(
    "tivita", sha, "cube", c(2L, 3L, 1L, 1L), profile,
    metadata = list(qc = qc)
  )
  h <- hv_open(hv_source(array(1, c(2, 3, 1))))
  h$path <- path
  h$stamp <- .stamp(path)
  h$descriptor <- x
  ref <- list(
    source_sha256 = sha, qc = qc, profile = profile,
    roles = list(sample = list(protocol_sha256 = .file_hash(protocol))),
    method = "scale", id = "review", scale = .01, scale_uncertainty = .001,
    uncertainty_nm = .25
  )
  data <- array(c(10, -5, 20, 30, 200, 1), c(2, 3, 1))
  z <- list(
    reference = ref, qc = qc, data = data, wavelengths = 600, bands = 1L,
    source_rows = 1:2, source_cols = 1:3, qa = matrix(TRUE, 2, 3)
  )
  z$qa[2, 3] <- FALSE
  local_mocked_bindings(.reader_api = function(package, symbol) function(...) z)
  expect_identical(hv_calibration_audit(h)$qc, qc)
  u <- list(signal = array(1, dim(data)))
  read <- function() hv_reference_block(h, ref, "", c(protocol = protocol), u)
  b <- read()
  expect_true(hv_validate_calibration(b))
  expect_error(hv_validate_calibration(b, "wrong"), class = "hv_identity")
  expect_true(all(is.na(b$quality)))
  expect_identical(hv_quality_report(b)$included, 3L)
  expect_equal(b$values[b$valid], c(.1, .2, .3))
  expect_equal(b$uncertainty[1], sqrt(.01^2 + .01^2))
  expect_true(all(is.na(b$uncertainty[!b$valid])))
  y <- hv_roi_series(b, matrix(TRUE, 2, 3), 1L, coverage = .5)
  expect_identical(attr(y, "analysis")$calibration, b$provenance$calibration)
  original <- b
  b$uncertainty[1] <- 0
  expect_error(hv_quality_report(b), class = "hv_identity")
  b <- read()
  b$valid[2] <- TRUE
  expect_error(hv_quality_report(b), class = "hv_identity")
  z$data[1] <- 11
  z$source_rows <- 2:1
  expect_error(read(), class = "hv_identity")
  z$source_rows <- 1:2
  u$signal[1] <- 0
  expect_error(read(), class = "hv_quality")
  writeLines("changed", protocol)
  expect_error(read(), class = "hv_identity")
  hv_close(h)
  skip_if_not_installed("rhdf5")
  file <- tempfile(fileext = ".h5")
  on.exit(unlink(file), add = TRUE)
  hv_write_block(original, file)
  copy <- hv_load_block(file, original$provenance$product)
  expect_identical(copy$uncertainty, original$uncertainty)
})

test_that("linear exposures and detector masks travel together", {
  qa <- matrix(TRUE, 2, 1)
  a <- array(1, c(2, 1, 1))
  r <- list(
    roles = list(sample = list(), dark = list(), white = list()),
    profile = list(wavelengths = 601), pair_ready = TRUE
  )
  z <- list(
    reference = r, qa = qa, white_qa = qa, dark_qa = qa, bands = 1L,
    data = a, dark = a, white = a, wavelengths = 601
  )
  p <- list(
    gain = 1, panel = data.frame(wavelength = 601, reflectance = .8, std = .01)
  )
  api <- list(
    hsi_cube = function(data, wl, metadata, mask) {
      expect_identical(mask, qa)
      expect_s3_class(metadata$external_qa, "hs_external_qa")
      metadata$reference$role
    },
    hs_reference_calibrate = function(s, d, w, panel, u, protocol) {
      expect_identical(c(s, d, w), c("signal", "dark", "white"))
      expect_identical(u$panel, .01)
      list(
        cube = list(data = a), valid = a > 0, uncertainty = a * .01,
        flags = list(low = a < 0), provenance = list(method = "linear")
      )
    },
    hs_reference_validate = function(fit) is.list(fit)
  )
  local_mocked_bindings(.reader_api = function(package, symbol) api[[symbol]])
  u <- list(signal = a, white = a, dark = a)
  expect_equal(.reference_pair(z, u, p)$std, a * .01)
  p$panel$wavelength <- 600
  expect_error(.reference_pair(z, u, p), class = "hv_quality")
})
