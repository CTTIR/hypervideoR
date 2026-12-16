test_that("a measured gap censors area and threshold timing", {
  t <- c(0, 1, 2, 10, 11)
  s <- hv_source(
    array(rep(2 * t + 3, each = 6), c(2, 3, 1, 5)),
    ticks = t,
    tick_seconds = 1,
    quality = array(0, c(2, 3, 5)),
    frame_flags = rep(0, 5)
  )
  h <- hv_open(s)
  on.exit(hv_close(h))
  b <- hv_read_block(h)
  r <- hv_roi_series(b, matrix(1, 2, 3), 1)
  expect_equal(r$value, 2 * t + 3)
  a <- hv_events(r, max_gap = 2, threshold = 15)
  expect_equal(a$duration, 3)
  expect_equal(a$area, 34)
  expect_equal(a$excluded_duration, 8)
  expect_equal(a$status, "interval_censored")
  expect_equal(a$crossing, c(2, 10))
  expect_error(hv_events(r[5:1, ], max_gap = 2), class = "hv_time")
  r$valid[] <- FALSE
  expect_true(is.na(hv_events(r, max_gap = 2)$area))
})
test_that("tracking abstains on lost texture", {
  set.seed(24)
  v <- array(0, c(24, 30, 1, 4))
  patch <- matrix(runif(49), 7)
  v[9:15, 10:16, 1, 1] <- patch
  v[8:14, 12:18, 1, 2] <- 2 * patch
  v[7:13, 12:18, 1, 4] <- patch
  x <- hv_source(
    v,
    ticks = 1:4,
    quality = array(0, c(24, 30, 4)),
    frame_flags = rep(0, 4)
  )
  h <- hv_open(x)
  on.exit(hv_close(h))
  z <- hv_track(hv_read_block(h), 9:15, 10:16, 1, radius = 4)
  a <- hv_proposal(
    hv_read_block(h),
    z,
    2,
    list(label = "target"),
    "target",
    "track-1"
  )
  expect_false(a$transforms[[1]]$verified)
  expect_identical(chartr(":", "/", a$records[[1]]$frame_id), z$frame_id[2])
  expect_equal(a$transforms[[1]]$matrix[1:2, 3], c(2, -1))
  changed <- z
  changed$dx[2] <- 100
  expect_error(
    hv_proposal(hv_read_block(h), changed, 2, list(), "target", "track-1"),
    class = "hv_identity"
  )
  moved <- hv_read_block(h)
  moved$geometry$transform[1, 3] <- 1
  expect_error(
    hv_proposal(moved, z, 2, list(), "target", "track-1"),
    class = "hv_identity"
  )
  expect_equal(z$dx[2], 2)
  expect_equal(z$dy[2], -1)
  expect_equal(z$visibility, c("seed", "proposed", "lost", "unobserved"))
  expect_true(all(is.na(z$dx[3:4])))
  expect_error(hv_track(hv_read_block(h, 1), 9:15, 10:16, 1), class = "hv_time")
})
test_that("independent anchors check drift and spatial transfer", {
  p <- cbind(c(0, 1, 0, 1, 2), c(0, 0, 1, 1, 2))
  m <- hv_register(p, sweep(p, 2, c(4, 3), "+"), holdout = 5, tolerance = 1e-8)
  expect_equal(m$matrix[1:2, 3], c(4, 3))
  expect_error(
    hv_register(p, p * 0, holdout = 5, tolerance = 1),
    class = "hv_geometry"
  )
  x <- seq(0, 10, 2)
  s <- hv_sync(
    x,
    2 + x * 1.1,
    holdout = 3,
    tolerance = .01,
    query = c(-1, 5, 11)
  )
  expect_equal(s$mapped, c(NA, 7.5, NA))
  expect_error(hv_sync(x, rev(x), 3, .1), class = "hv_time")
})
test_that("virtual playback respects missing slots and stale requests", {
  x <- hv_source(
    array(1:24, c(2, 3, 1, 4)),
    ticks = c(0, 71, 143, 214),
    states = c("present", "missing", "present", "present")
  )
  h <- hv_open(x)
  on.exit(hv_close(h))
  p <- hv_playhead(h)
  a <- hv_seek(p, 2)
  expect_equal(hv_view(p, a)$frames$state, "missing")
  hv_seek(p, 3)
  expect_error(hv_view(p, a), class = "hv_identity")
  expect_equal(hv_view(p)$frames$slot, 3L)
  expect_error(hv_seek(p, 1.3), class = "hv_bounds")
})

test_that("event support and independent controls fail closed", {
  s <- data.frame(
    slot = 1:3,
    time = 0:2,
    segment = c(1, 1, 2),
    valid = TRUE,
    value = 1:3
  )
  expect_error(hv_events(s, 2, baseline = c(0, 2)), class = "hv_time")
  s$slot <- c(1.1, 2.1, 3.1)
  expect_error(hv_events(s, 2), class = "hv_time")
  s$slot <- NULL
  expect_error(hv_events(s, 2), class = "hv_time")
  p <- rbind(c(0, 0), c(0, 1), c(1, 0), c(0, 0))
  expect_error(hv_register(p, p, 4, 1e-8), class = "hv_geometry")
  expect_error(hv_sync(1:4, 1:4, c(2, 2), 1e-8), class = "hv_time")
})

test_that("a display view indexes signal and quality on the same native rows", {
  x <- hv_source(
    array(1:24, c(4, 3, 2)),
    profile = list(row_order = "bottom_up"),
    quality = matrix(0:11, 4, 3),
    frame_flags = 0
  )
  h <- hv_open(x)
  on.exit(hv_close(h))
  b <- hv_read_block(
    h,
    rows = c(1, 4, 1),
    cols = 1,
    bands = 1,
    space = "display"
  )
  expect_equal(b$geometry$rows, c(4, 1, 4))
  expect_equal(as.vector(b$values), c(4, 1, 4))
  expect_equal(as.vector(b$quality), c(3, 0, 3))
  expect_equal(as.vector(b$valid), c(FALSE, TRUE, FALSE))
})
