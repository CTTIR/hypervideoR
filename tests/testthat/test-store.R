test_that("exchange retains selection, flags, dtype and unknown values", {
  skip_if_not_installed("rhdf5")
  x <- hv_source(array(c(65535, 0:28), c(3, 5, 1, 2)), ticks = c(5, 20))
  h <- hv_open(x)
  on.exit(hv_close(h))
  b <- hv_read_block(h, slots = c(2, 1))
  p <- tempfile(fileext = ".h5")
  on.exit(unlink(p), add = TRUE)
  hv_write_block(b, p)
  y <- hv_load_block(p, expected = b$provenance$product)
  expect_equal(y$values, b$values)
  expect_identical(y$valid, b$valid)
  expect_identical(y$frames, b$frames)
  expect_error(hv_load_block(p, expected = "stale"), class = "hv_identity")
  expect_error(hv_write_block(b, p), class = "hv_conflict")
  expect_error(hv_load_block(p, budget_bytes = 1), class = "hv_resource")
  rhdf5::h5write(array(99, c(5, 3, 1, 2)), p, "signal")
  expect_error(hv_load_block(p), class = "hv_identity")
})
test_that("registered scan series demands verified same-grid support", {
  a <- hv_source(array(1:24, c(3, 4, 2)))
  b <- hv_source(array(25:48, c(3, 4, 2)))
  expect_error(
    hv_scan_series(list(a, b), "visit", c(10, 30)),
    class = "hv_geometry"
  )
  x <- hv_scan_series(
    list(a, b),
    "visit",
    c(10, 30),
    registration = "paired landmarks",
    exposure = "bounded",
    tick_seconds = 1
  )
  h <- hv_open(x, list(NULL, NULL))
  on.exit(hv_close(h))
  expect_equal(hv_time_axis(x), c(0, 20))
  expect_equal(hv_read_block(h, c(2, 1), 2, 1, 1)$values[1, 1, 1, ], c(26, 2))
})

test_that("unsigned native words survive projection to the numerical R array", {
  skip_if_not_installed("rhdf5")
  h <- hv_open(hv_source(array(c(0, 65535), c(2, 1, 1))))
  b <- hv_read_block(h)
  hv_close(h)
  b$provenance$backend <- "cuvis"
  p <- tempfile(fileext = ".h5")
  on.exit(unlink(p))
  hv_write_block(b, p)
  expect_identical(hv_load_block(p)$values, b$values)
})

test_that("elapsed clock values round-trip at double precision", {
  skip_if_not_installed("rhdf5")
  h <- hv_open(hv_source(
    array(1:46, c(1, 1, 1, 46)),
    ticks = round(0:45 * 1000 / 14)
  ))
  b <- hv_read_block(h, slots = 46:1)
  hv_close(h)
  p <- tempfile(fileext = ".h5")
  on.exit(unlink(p))
  hv_write_block(b, p)
  expect_identical(hv_load_block(p)$frames, b$frames)
})

test_that("a valid checksum cannot hide conflicting frame records", {
  skip_if_not_installed("rhdf5")
  h <- hv_open(hv_source(array(1:24, c(2, 3, 2, 2)), ticks = c(0, 40)))
  b <- hv_read_block(h)
  hv_close(h)
  p <- tempfile(fileext = ".h5")
  on.exit(unlink(p))
  hv_write_block(b, p)
  portable <- as.character(rhdf5::h5read(p, "record_json"))
  typed <- as.character(rhdf5::h5read(p, "typed_json"))
  changed <- sub('"slot":1', '"slot":9', portable, fixed = TRUE)
  expect_false(identical(changed, portable))
  checks <- c(
    vapply(.datasets(b), .store_hash, character(1)),
    .hash(changed),
    .hash(typed)
  )
  rhdf5::h5write(changed, p, "record_json")
  rhdf5::h5write(.hash(unname(checks)), p, "commit_sha256")
  expect_error(hv_load_block(p), "records disagree", class = "hv_identity")
})
