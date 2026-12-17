test_that("a transported seed recovers the independent moving signal", {
  h <- hv_open(hv_example(gap = TRUE))
  on.exit(hv_close(h))
  b <- hv_read_block(h, bands = c(1, 7, 1))
  m <- hv_track(b, 25:39, 25:39, 1, radius = 3)
  w <- matrix(0, 64, 96)
  w[28:36, 28:36] <- .5
  w[30:34, 30:34] <- 1
  s <- hv_track_series(b, m, w, 2, .25)
  expect_true(hv_validate_series(s, b$provenance$product))
  expected <- vapply(1:8, function(i) {
    stats::weighted.mean(b$values[28:36, 27:35 + i, 2, i], w[28:36, 28:36])
  }, numeric(1))
  expect_equal(s$value[1:8], expected)
  expect_true(all(!s$valid[9:17]))
  expect_false(any(s$accepted))
  expect_equal(hv_events(s, .25)$duration, s$time[8])
  early <- hv_track_series(b, m, w, 2, .2)
  expect_identical(which(early$valid), 1:2)
  expect_error(hv_track_series(b, m, w, 3, .25), class = "hv_geometry")
  w[1, 1] <- 1
  expect_error(hv_track_series(b, m, w, 2, .25), class = "hv_geometry")
  s$value[2] <- 13
  expect_error(hv_events(s, .25), class = "hv_identity")
  attr(m, "seed")$rows <- 1:10
  expect_error(hv_track_series(b, m, w, 2, .25), class = "hv_identity")
})

test_that("maps use supported time and never span missing intervals", {
  time <- c(0, 1, 3, 10, 11)
  q <- array(0L, c(2, 3, 5))
  q[2, 1, 2] <- 2L
  q[1, 2, 3] <- NA_integer_
  q[2, 2, 5] <- 1L
  x <- hv_source(
    array(rep(time * 2 + 1, each = 6), c(2, 3, 1, 5)),
    ticks = time, tick_seconds = 1, quality = q, frame_flags = rep(0, 5)
  )
  h <- hv_open(x)
  on.exit(hv_close(h))
  b <- hv_read_block(h)
  m <- hv_response_map(b, 1, c(0, 1), 2, .3)
  expect_true(hv_validate_response(m, b$provenance$product))
  expect_equal(m$baseline[1, 1], 2)
  expect_equal(m$duration[1, 1], 3)
  expect_equal(m$area[1, 1], 26)
  expect_equal(m$mean[1, 1], 26 / 3)
  expect_equal(m$peak[1, 1], 21)
  expect_equal(m$peak_time[1, 1], 11)
  expect_equal(m$coverage[1, 2], .1)
  expect_equal(m$unknown[1, 2], 1)
  expect_equal(m$coverage[2, 2], .2)
  expect_true(all(is.na(m$area[c(2, 3, 4)])))
  expect_false(any(hv_response_map(b, 1, c(0, 1), 2)$valid))
  a <- hv_response_map(b, 1, c(0, 1), 2, .3, "exploratory")
  expect_equal(a$area[1, 2], 26)
  expect_false(a$valid[2, 1])
  expect_error(hv_response_map(b, 1, c(0, 10), 2), class = "hv_time")
  expect_error(hv_response_map(b, 1, c(1, 3), 2), class = "hv_time")
  expect_error(hv_response_map(b, 1, c(0, 1), Inf), class = "hv_time")
  thin <- hv_read_block(h, slots = c(1, 2, 4, 5), rows = 1, cols = 1)
  u <- hv_response_map(thin, 1, c(0, 1), 12, 0)
  expect_equal(u$area, matrix(20, 1, 1))
  expect_equal(u$duration, matrix(1, 1, 1))
  expect_error(hv_validate_response(m, "other"), class = "hv_identity")
  m$area[1, 1] <- 3
  expect_error(hv_validate_response(m), class = "hv_identity")
})
