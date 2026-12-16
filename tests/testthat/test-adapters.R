test_that("a linked reader must also expose the required API", {
  expect_identical(.reader_api("stats", "median"), stats::median)
  expect_identical(
    .reader_version("stats"),
    as.character(utils::packageVersion("stats"))
  )
  expect_error(
    .reader_api("stats", "cuvis_read_slot"),
    class = "hv_unavailable"
  )
  expect_error(hv_source(tempfile()), class = "hv_unavailable")
  expect_error(
    hv_source(system.file("DESCRIPTION", package = "stats")),
    class = "hv_profile"
  )
})

test_that("scan windows recheck the sidecar and native layout at every read", {
  p <- tempfile(fileext = ".dat")
  q <- tempfile(fileext = ".dat")
  on.exit(unlink(c(p, q)))
  writeLines("scan one", p)
  writeLines("scan two", q)
  a <- array(1:24, c(3, 4, 2))
  qc <- list(
    ambient = FALSE, log_status = "matched", context = "ambient_clear"
  )
  profile <- structure(
    list(
      height = 3L,
      width = 4L,
      bands = 2L,
      wavelengths = c(505, 670),
      row_order = "bottom_up",
      value_unit = "reflectance",
      scale = 0.01
    ),
    class = "tivis_profile"
  )
  api <- list(
    tivis_numeric_support = function(z, expected) {
      expect_identical(z$qc, expected)
      list(
        valid = is.finite(z$data), spatial = matrix(TRUE, nrow(z$data), 4L),
        calibrated = FALSE, context = qc$context, basis = "finite_native",
        qc = qc
      )
    },
    tivis_profile = function(path, declaration) profile,
    tivis_read_window = function(path, r, c, b, profile, space = "storage") {
      if (space == "display") {
        r <- 4L - r
      }
      signal <- a[r, c, b, drop = FALSE]
      if (identical(normalizePath(path), normalizePath(q))) {
        signal <- signal + 10L
      }
      list(data = signal, flags = array(0L, dim(signal)), qc = qc)
    }
  )
  version <- "1"
  local_mocked_bindings(
    .need = function(pkg, api) invisible(TRUE),
    .reader_api = function(package, symbol) api[[symbol]],
    .reader_version = function(package) version
  )
  expect_error(hv_source(p, "rgb"), class = "hv_unavailable")
  expect_error(hv_source(p, source_sha256 = "stale"), class = "hv_identity")
  x <- hv_source(p)
  y <- hv_source(q, profile = profile)
  grid <- profile
  grid$evidence <- list(wavelengths = "nominal")
  nominal <- hv_source(q, profile = grid)
  expect_true(all(is.na(nominal$bands$wavelength)))
  expect_identical(nominal$bands$nominal_nm, c(505, 670))
  expect_true(all(nominal$bands$wavelength_evidence == "nominal"))
  expect_true(all(y$bands$wavelength_evidence == "caller_declared"))
  grid$evidence$wavelengths <- "unavailable"
  withheld <- hv_source(q, profile = grid)
  expect_true(all(is.na(withheld$bands$wavelength)))
  expect_true(all(withheld$bands$wavelength_evidence == "unavailable"))
  expect_identical(x$topology, "single_scan")
  expect_identical(x$quantity$gain, 0.01)
  expect_error(hv_open(x, q), class = "hv_identity")
  version <- "2"
  expect_error(hv_open(x, p), class = "hv_identity")
  version <- "1"
  h <- hv_open(x, function(sha) p)
  on.exit(hv_close(h), add = TRUE)
  z <- hv_read_block(
    h,
    rows = c(1, 3, 1),
    cols = 2,
    bands = 2,
    space = "display",
    values = "physical",
    policy = "exploratory"
  )
  expect_equal(as.vector(z$values), a[c(3, 1, 3), 2, 2] * 0.01)
  expect_equal(z$geometry$rows, c(3, 1, 3))
  expect_identical(z$provenance$details[[1]]$qc, qc)
  expect_true(all(is.na(z$valid)))
  expect_error(hv_read_block(h, values = "physical"), class = "hv_quality")
  expect_error(hv_channel(h, 1, "cube"), class = "hv_profile")
  repeat_scans <- hv_scan_series(
    list(x, y),
    "linked",
    1:2,
    registration = "grid",
    exposure = "constant"
  )
  expect_error(hv_open(repeat_scans, list(p, p)), class = "hv_identity")
  g <- hv_open(repeat_scans, list(p, q))
  on.exit(hv_close(g), add = TRUE)
  repeat_values <- hv_read_block(g, slots = c(2, 1))$values
  expect_equal(repeat_values[, , , 1], a + 10)
  expect_equal(repeat_values[, , , 2], a)
  expect_true(.cache_source(g, 1))
  native <- hv_read_block(g, policy = "native")
  expect_true(all(native$valid))
  expect_true(all(is.na(native$quality)))
  expect_identical(native$quantity, .quantity())
  expect_identical(
    native$frames$support_reason, rep("no_pixel_quality+ambient_clear", 2)
  )
  w <- matrix(1, 3, 4)
  series <- hv_roi_series(native, w, 1)
  expect_equal(series$value, c(6.5, 16.5))
  expect_equal(hv_events(series, 1)$mean, 11.5)
  expect_identical(hv_events(series, 1)$analysis$support, .native_contract())
  expect_error(hv_track(native, 1:3, 1:3, 1, policy = "exploratory"),
               class = "hv_quality")
  expect_error(hv_roi_series(native, w, 1, policy = "exploratory"),
               class = "hv_quality")
  series$support_scope[1] <- "other"
  expect_error(hv_events(series, 1), class = "hv_quality")
  expect_equal(hv_quality_report(native)$word_missing, c(12, 12))
  expect_equal(.plot_unit(native), "native only")
  expect_true(hv_validate_block(native, native$provenance$product))
  for (field in c("signal", "row", "nm", "id", "removed", "scope")) {
    changed <- native
    if (field == "signal") changed$values[1] <- 1000
    if (field == "row") changed$geometry$rows[1] <- 12
    if (field == "nm") changed$bands$wavelength[1] <- 591
    if (field == "id") changed$frames$frame_id[1] <- "other"
    if (field == "removed") changed$provenance$observation_sha256 <- NULL
    if (field == "scope") changed$provenance$policy <- "strict"
    expect_error(hv_quality_report(changed))
  }
  expect_error(hv_validate_block(native, "different"), class = "hv_identity")
  native$valid[1] <- FALSE
  expect_error(hv_quality_report(native), class = "hv_quality")
  qc$ambient <- TRUE
  expect_error(hv_open(x, p), class = "hv_identity")
  expect_error(hv_read_block(h), class = "hv_identity")
  expect_error(.cache_source(h, 1), class = "hv_identity")
  writeLines("changed length", p)
  expect_error(hv_read_block(h), class = "hv_identity")
})

test_that("Cubert retains original slots and binds derived provenance", {
  p <- tempfile(fileext = ".cu3s")
  writeLines("recording", p)
  on.exit(unlink(p))
  ch <- data.frame(
    key = c("cube", "rgb", "log"),
    type = c("image", "image", "metadata"),
    height = c(3L, 3L, NA_integer_),
    width = c(4L, 4L, NA_integer_),
    bands = c(2L, 3L, NA_integer_)
  )
  i <- data.frame(
    status = c("ok", "missing", "ok"),
    processing_mode = 2L,
    frame_flags = c(0L, NA_integer_, 2L),
    wavelength_sha256 = "hash",
    capture_time_ms = c(5000, NA, 7200),
    sdk_frame_id = "0",
    source_sha256 = .file_hash(p),
    sensor_frame_id = "0",
    source_sequence = 1L,
    readout_time_ms = 25L,
    integration_time_ms = 20L,
    temperature = 30,
    gain = 1,
    compressed_index = c(1L, NA, 2L),
    error_class = NA_character_
  )
  i$channels <- list(ch, NULL, ch)
  initialized <- TRUE
  sdk <- "synthetic-1"
  revision <- "A"
  status <- "ok"
  wl <- c(505, 670)
  api <- list(
    cuvis_quality = function(flags, mask, domain) {
      expect_identical(domain, "native")
      list(
        evidence = list(
          contract = "cuvis-quality-v1", scope = "cube",
          calibration_verified = FALSE
        ),
        eligible = mask == 0,
        frame_reasons = if (flags == 2) "poor_reference"
      )
    },
    cuvis_is_initialized = function() initialized,
    cuvis_session = identity,
    cuvis_slot_index = function(s, sha) i,
    cuvis_session_info = function(s) list(slots = 3L, frames = 2L),
    cuvis_get_measurement = function(s, k, type) {
      expect_equal(k, 1L)
      expect_identical(type, "all_frames")
      list(wavelengths = wl)
    },
    cuvis_get_wavelengths = function(m) m$wavelengths,
    cuvis_version = function() sdk,
    cuvis_read_slot = function(
      s,
      slot,
      key = "cube",
      rows = NULL,
      cols = NULL,
      bands = NULL,
      mode = "stored"
    ) {
      j <- match(key, ch$key)
      d <- c(ch$height[j], ch$width[j], ch$bands[j])
      a <- array(seq_len(prod(d)) + slot * 100L, d)
      rr <- .sel(rows, d[1])
      cc <- .sel(cols, d[2])
      bb <- .sel(bands, d[3])
      list(
        values = a[rr, cc, bb, drop = FALSE],
        quality = matrix(0L, length(rr), length(cc)),
        status = status,
        channels = ch,
        frame_flags = if (mode == "stored") i$frame_flags[slot] else 0L,
        wavelengths = wl,
        before = list(measurement_flags = i$frame_flags[slot]),
        after = list(processing_mode = 2L),
        stored_quality = matrix(16L, length(rr), length(cc)),
        provenance = list(
          mode = mode, revision = revision, slot = slot,
          stored_quality_status = "available"
        )
      )
    }
  )
  local_mocked_bindings(
    .need = function(pkg, api) invisible(TRUE),
    .reader_api = function(package, symbol) api[[symbol]],
    .reader_version = function(package) "1"
  )
  initialized <- FALSE
  expect_error(hv_source(p), class = "hv_unavailable")
  initialized <- TRUE
  expect_error(hv_source(p, "absent"), class = "hv_unavailable")
  expect_error(hv_source(p, "rgb", mode = "raw"), class = "hv_profile")
  expect_error(hv_source(p, profile = list(gain = 1e-4)), class = "hv_scale")
  i$wavelength_sha256[3] <- "changed"
  expect_error(hv_source(p), class = "hv_profile")
  i$wavelength_sha256[3] <- "hash"
  profile <- list(gain = 1e-4, evidence = "fixture")
  x <- hv_source(p, profile = profile)
  expect_equal(x$shape, c(3L, 4L, 2L, 3L))
  expect_equal(x$bands$wavelength, wl)
  expect_equal(x$frames$state, c("present", "missing", "present"))
  expect_equal(x$frames$stored_flags, c(0L, NA_integer_, 2L))
  expect_equal(hv_source(p, "rgb")$shape[3], 3L)
  sdk <- "synthetic-2"
  expect_error(hv_open(x, p), class = "hv_identity")
  sdk <- "synthetic-1"
  h <- hv_open(x, p)
  on.exit(hv_close(h), add = TRUE)
  z <- hv_read_block(h, c(3, 1, 2, 3), 1, 2, 2)
  expect_equal(as.vector(z$values), c(316, 116, NA, 316))
  b <- hv_read_block(h, c(3, 1, 2, 3), 1, 2, 2, policy = "native")
  expect_identical(as.vector(b$valid), c(TRUE, TRUE, FALSE, TRUE))
  expect_identical(b$values, z$values)
  expect_identical(b$quality, z$quality)
  expect_false(identical(b$provenance$product, z$provenance$product))
  expect_identical(
    b$frames$support_reason,
    c("poor_reference", "no_frame_warning", "missing", "poor_reference")
  )
  expect_equal(hv_quality_report(b)$included, c(1, 1, 0, 1))
  expect_equal(hv_quality_report(z)$unknown, c(1, 0, 0, 1))
  expect_error(
    hv_read_block(h, values = "physical", policy = "native"),
    class = "hv_quality"
  )
  if (requireNamespace("rhdf5", quietly = TRUE)) {
    cache <- tempfile()
    dir.create(cache)
    on.exit(unlink(cache, recursive = TRUE), add = TRUE)
    obtain <- function(policy) {
      hv_cache_walk(h, cache, hv_quality_report, slots = 3, policy = policy)
    }
    expect_false(obtain("native")$hit)
    expect_false(obtain("strict")$hit)
    expect_true(obtain("native")$hit)
  }
  expect_identical(as.vector(z$valid), c(NA, TRUE, FALSE, NA))
  f <- hv_read_block(h, 1, 1, 2, 2, values = "physical")
  expect_equal(as.numeric(f$values), 116e-4)
  expect_equal(hv_channel(h, 1, "rgb")$values[3, 4, 3], 136)
  expect_error(hv_channel(h, 1, "absent"), class = "hv_unavailable")
  expect_error(hv_read_block(h, 1, space = "display"), class = "hv_geometry")
  initialized <- FALSE
  expect_error(.cache_source(h, 1), class = "hv_closed")
  initialized <- TRUE
  status <- "error"
  expect_error(hv_read_block(h, 1), class = "hv_identity")
  expect_error(hv_source(p, mode = "reflectance"), class = "hv_unavailable")
  status <- "ok"
  derived <- hv_source(p, mode = "reflectance", profile = profile)
  k <- hv_open(derived, p)
  on.exit(hv_close(k), add = TRUE)
  expect_error(.cache_source(k, 1), class = "hv_profile")
  expect_error(hv_read_block(k, policy = "native"), class = "hv_quality")
  expect_equal(hv_read_block(k, 3)$values[3, 4, 2, 1], 324)
  expect_equal(derived$frames$stored_flags[3], 2L)
  expect_equal(derived$frames$frame_flags[3], 0L)
  reprocessed <- hv_read_block(k, 3)
  expect_true(all(reprocessed$stored_quality == 16L))
  expect_true(all(reprocessed$quality == 0L))
  expect_true(all(!reprocessed$valid))
  expect_true(all(!hv_read_block(k, 1)$valid))
  if (requireNamespace("rhdf5", quietly = TRUE)) {
    path <- tempfile(fileext = ".h5")
    on.exit(unlink(path), add = TRUE)
    hv_write_block(reprocessed, path)
    copy <- hv_load_block(path)
    expect_identical(copy$stored_quality, reprocessed$stored_quality)
    expect_equal(hv_quality_report(copy)$original_nonzero, 12)
  }
  expect_error(hv_validate(derived, "physical"), class = "hv_quality")
  expect_error(hv_read_block(k, 3, values = "physical"), class = "hv_quality")
  expect_error(hv_read_block(k, 3, policy = "native"), class = "hv_quality")
  expect_identical(hv_channel(k, 1, "rgb")$provenance$revision, "A")
  revision <- "B"
  expect_error(hv_read_block(k, 1), class = "hv_identity")
  expect_error(hv_channel(k, 1, "cube"), class = "hv_identity")
  writeLines("recording changed", p)
  expect_error(hv_channel(h, 1, "rgb"), class = "hv_identity")
})
