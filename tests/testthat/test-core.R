test_that("an absent centre differs from an impossible wavelength", {
  signal <- array(1:4, c(1, 2, 2))
  for (v in list(c(0, 550), c(NaN, 550), c(510, Inf), matrix(1:2))) {
    expect_error(hv_source(signal, wavelengths = v), class = "hv_profile")
  }
  x <- hv_source(signal, wavelengths = c(NA_real_, 550))
  expect_identical(x$bands$wavelength_evidence,
                   c("unavailable", "caller_declared"))
})

test_that("clock failures and typed identity survive filtering", {
  x <- hv_source(
    array(1:24, c(2, 3, 1, 4)),
    ticks = c(2, NA, 1, 3),
    vendor_id = rep("0", 4)
  )
  i <- hv_frame_index(x)
  expect_equal(i$timing_quality, c("start", "missing", "reversed", "ordered"))
  expect_equal(length(unique(i$frame_id)), 4L)
  expect_equal(hv_time_axis(x)[3], -.001)
  expect_true(hv_segments(x)$break_before[3])
  y <- x
  y$frames$slot[1] <- 5
  expect_error(hv_validate(y), class = "hv_identity")
  expect_error(
    hv_source(array(1:4, c(1, 1, 1, 4)), ticks = c(1, 2)),
    class = "hv_time"
  )
})
test_that("asymmetric repeated requests retain native selectors and masks", {
  y <- array(seq_len(3 * 5 * 7 * 4), c(3, 5, 7, 4))
  q <- array(0L, c(3, 5, 4))
  q[2, 3, 4] <- 24L
  x <- hv_source(
    y,
    ticks = c(100, 171, 243, 314),
    quality = q,
    frame_flags = rep(0, 4)
  )
  h <- hv_open(x)
  b <- hv_read_block(h, c(4, 1, 4), 2, c(3, 1), c(7, 2, 7))
  expect_equal(b$values, y[2, c(3, 1), c(7, 2, 7), c(4, 1, 4), drop = FALSE])
  expect_equal(b$frames$slot, c(4, 1, 4))
  expect_false(b$valid[1, 1, 1, 3])
  expect_identical(dim(b$quality), c(1L, 2L, 3L))
  expect_error(hv_read_block(h, 1.3), class = "hv_bounds")
  expect_error(hv_read_block(h, 1, budget_bytes = 1), class = "hv_resource")
  expect_error(hv_walk(h, function(b) base::stop("interrupted")), "interrupted")
  hv_close(h)
  hv_close(h)
  expect_error(hv_read_block(h), class = "hv_closed")
})
test_that("physical scaling and frame evidence stay separate from pixel QC", {
  x <- hv_source(
    array(5000L, c(1, 1, 1)),
    quality = matrix(0, 1, 1),
    frame_flags = 16,
    quantity = list(
      domain = "reflectance",
      unit = "fraction",
      gain = 1e-4,
      offset = 0,
      applied = FALSE
    )
  )
  h <- hv_open(x)
  on.exit(hv_close(h))
  expect_true(is.na(hv_read_block(h)$valid[1]))
  expect_error(hv_read_block(h, values = "physical"), class = "hv_quality")
  expect_equal(
    hv_read_block(h, values = "physical", policy = "exploratory")$values[1],
    0.5
  )
  y <- hv_open(hv_source(array(5000L, c(1, 1, 1))))
  expect_error(hv_read_block(y, values = "physical"), class = "hv_scale")
  expect_true(all(is.na(hv_time_axis(y))))
})

test_that("decimal tick precision, independent resets and manifest privacy", {
  src <- hv_source(
    array(1:4, c(1, 1, 1, 4)),
    ticks = c("1732182460519000000", "1732182460519000002", "0", "3"),
    clock_id = c("a", "a", "b", "b"),
    tick_seconds = 1e-9
  )
  expect_equal(hv_time_axis(src) * 1e9, c(0, 2, 0, 3))
  expect_error(hv_validate(src, "time"), class = "hv_time")
  rec <- jsonlite::fromJSON(hv_manifest(src))
  expect_null(rec$payload)
  expect_identical(rec$frames$capture_tick[2], "1732182460519000002")
})
