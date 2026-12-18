test_that("a sparse sequence is split before any pixels are read", {
  x <- hv_source(
    array(1:10, c(1, 1, 1, 10)),
    ticks = c(0, 100, NA, NA, 400, 500, 1400, 1500, 1600, 1700),
    states = c("present", "present", "missing", rep("present", 7)),
    frame_flags = c(0, 0, NA, 0, 0, 0, 0, 0, 1, NA)
  )
  a <- hv_time_runs(x, .1)
  expect_identical(a$runs$first_slot, c(1L, 5L, 7L))
  expect_identical(a$runs$last_slot, c(2L, 6L, 8L))
  expect_equal(a$runs$duration, rep(.1, 3))
  expect_true(all(a$runs$candidate))
  expect_equal(a$slots$run, c(1, 1, NA, NA, 2, 2, 3, 3, NA, NA))
  expect_identical(
    a$slots$reason[c(3, 4, 7, 9, 10)],
    c("missing", "untimed", "elapsed_gap", "flagged", "unknown")
  )
  b <- hv_time_runs(x, .1, min_frames = 3, flags = "retain")
  expect_equal(b$runs$frames, c(2, 2, 4))
  expect_identical(b$runs$candidate, c(FALSE, FALSE, TRUE))
  expect_equal(b$runs$flagged, c(0, 0, 1))
  expect_equal(b$runs$unknown, c(0, 0, 1))
  expect_false(identical(a$revision, b$revision))
  expect_identical(a$source, x$interpretation)
  expect_identical(a$slots$frame_id, hv_frame_index(x)$frame_id)
  x$frames$slot[4] <- 5
  expect_error(hv_time_runs(x, .1), class = "hv_identity")
})

test_that("runs do not join ties, resets, independent clocks or thinned data", {
  x <- hv_source(
    array(1:8, c(1, 1, 1, 8)),
    ticks = c(50, 60, 60, 70, 10, 20, 200, 201),
    clock_id = rep(c("a", "b"), c(6, 2)), frame_flags = rep(0, 8)
  )
  h <- hv_open(x)
  on.exit(hv_close(h))
  z <- hv_time_runs(h, .1)
  expect_identical(z$runs$first_slot, c(1L, 3L, 5L, 7L))
  expect_identical(z$runs$last_slot, c(2L, 4L, 6L, 8L))
  expect_identical(
    z$slots$reason[c(3, 5, 7)], c("duplicate", "reversed", "clock_change")
  )
  b <- hv_read_block(h, slots = c(1, 4, 5, 6))
  expect_identical(hv_time_runs(b, .1)$runs$frames, c(1L, 1L, 2L))
  expect_identical(hv_time_runs(b, .1)$slots$reason[2], "slot_gap")
  b$frames$stored_flags <- c(1, NA, 0, 0)
  expect_identical(hv_time_runs(b, .1)$runs$first_slot, 5L)
  b$frames$stored_flags[4] <- -1
  expect_error(hv_time_runs(b, .1), class = "hv_quality")
  b$frames$stored_flags <- NULL
  b$provenance$backend <- "cuvis"
  expect_error(hv_time_runs(b, .1), class = "hv_quality")
  expect_error(hv_time_runs(hv_read_block(h, c(1, 1)), .1), class = "hv_time")
  expect_error(hv_time_runs(hv_read_block(h, c(4, 1)), .1), class = "hv_time")
})

test_that("single observations, no evidence and invalid limits are explicit", {
  x <- hv_source(array(1:4, c(2, 2, 1)))
  expect_equal(nrow(hv_time_runs(x, .1)$runs), 0)
  x <- hv_source(array(1:4, c(2, 2, 1)), ticks = 1)
  expect_equal(nrow(hv_time_runs(x, .1)$runs), 0)
  a <- hv_time_runs(x, .1, flags = "retain")
  expect_identical(a$runs$duration, 0)
  expect_false(a$runs$candidate)
  for (k in list(NULL, 0, Inf, NA_real_, "2", c(1, 2), matrix(2))) {
    expect_error(hv_time_runs(x, k), class = "hv_time")
    expect_error(hv_time_runs(x, .1, min_frames = k), class = "hv_time")
  }
  expect_error(hv_time_runs(x, .1, min_frames = 1.5), class = "hv_time")
})

test_that("one inclusive time limit governs tracking, events and maps", {
  ticks <- c(0, 100, 200, 300, 400, 501)
  v <- outer(1:15, 1:15, function(a, b) sin(a * b))
  x <- hv_source(
    array(rep(v, 12), c(15, 15, 2, 6)),
    ticks = ticks, frame_flags = rep(0, 6), quality = array(0, c(15, 15, 6))
  )
  h <- hv_open(x)
  on.exit(hv_close(h))
  b <- hv_read_block(h)
  r <- hv_time_runs(b, .1)
  expect_equal(r$runs$duration, c(.4, 0))
  m <- hv_track(b, 5:11, 5:11, 1, radius = 3, max_gap = .1)
  expect_identical(which(m$visibility == "proposed"), 2:5)
  expect_identical(m$reason[6], "elapsed_gap")
  expect_true(is.na(m$score[6]))
  expect_error(hv_proposal(b, m, 6, list(), "x", "y"), class = "hv_identity")
  weights <- matrix(0, 15, 15)
  weights[7:9, 7:9] <- 1
  s <- hv_track_series(b, m, weights, 2, .5)
  expect_identical(which(s$valid), 1:5)
  expect_equal(hv_events(s, .1, baseline = c(0, .4))$duration, .4)
  map <- hv_response_map(b, 2, c(0, .1), .1, .6)
  expect_equal(map$duration[1], .3)
  expect_error(hv_track(b, 5:11, 5:11, 1, max_gap = 0), class = "hv_time")
})
