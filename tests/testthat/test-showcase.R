test_that("event support stays inside one clock and one observation set", {
  x <- data.frame(
    slot = 1:4, time = 0:3, segment = 1L, valid = TRUE, value = 2:5,
    sequence_id = "one", clock_id = "clock", state = "present"
  )
  for (field in c("clock_id", "sequence_id")) {
    mixed <- x
    mixed[[field]][4] <- "other"
    expect_error(hv_events(mixed, 1), class = "hv_time")
    mixed[[field]][4] <- NA
    expect_error(hv_events(mixed, 1), class = "hv_time")
  }
  x$state[2] <- "missing"
  expect_equal(hv_events(x, 1)$duration, 1)
  x$valid[2] <- FALSE
  expect_error(hv_events(x, 1, baseline = 0:1), class = "hv_time")
  expect_error(hv_events(x, 1, baseline = c(0, 4)), class = "hv_time")
})

test_that("the moving phantom has independent motion and pulse controls", {
  expect_error(hv_example(1), class = "hv_profile")
  h <- hv_open(hv_example())
  on.exit(hv_close(h))
  b <- hv_read_block(h, bands = c(1, 7))
  expect_equal(dim(b$values), c(64, 96, 2, 17))
  motion <- hv_track(b, 25:39, 25:39, 1, radius = 3)
  expect_equal(motion$dx, 0:16)
  expect_equal(motion$dy, rep(0, 17))
  expect_equal(b$values[32, 32, 1, 1], b$values[32, 48, 1, 17])
  expect_gt(b$values[32, 40, 2, 9], b$values[32, 32, 2, 1] + 200)
})

test_that("plots retain selection order, unknown support and real gaps", {
  h <- hv_open(hv_example(gap = TRUE))
  on.exit(hv_close(h))
  b <- hv_read_block(h, slots = 7:11, bands = c(7, 1))
  w <- matrix(0, 64, 96)
  w[28:36, 36:44] <- 1
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  before <- graphics::par("mar")
  lim <- c(0, 700)
  frames <- hv_plot(b, limits = lim)
  expect_equal(frames$slot, c(7, 9, 11))
  expect_equal(graphics::par("mar"), before)
  strip <- hv_plot(b, slots = c(5, 1), limits = lim)
  expect_equal(strip$slot, c(11, 7))
  expect_error(hv_plot(b, limits = c(0, 0)), class = "hv_profile")
  expect_error(hv_plot(b, limits = lim, slots = 1:5), class = "hv_bounds")
  expect_error(hv_plot(b, "time_band", lim, slots = 1), class = "hv_bounds")
  expect_error(hv_plot(b, "trajectory", lim, weights = w), class = "hv_time")
  trace <- hv_plot(b, "trajectory", lim, weights = w, max_gap = .25)
  expect_equal(trace$event$duration, .4)
  empty <- hv_plot(b, "trajectory", lim, max_gap = .25)
  expect_equal(empty$event$duration, 0)
  first <- hv_read_block(h, slots = 1:4, bands = 7)
  full <- hv_plot(first, "trajectory", lim, weights = w, max_gap = .25)
  expect_equal(full$event$duration, .58)
  map <- hv_plot(b, "time_band", lim, weights = w)
  expect_equal(map$value[1, ], trace$series$value)
  expect_false(map$valid[1, 3])
  unknown <- hv_plot(b, "time_band", lim)
  expect_true(is.na(unknown$valid[1, 1]))
  expect_equal(map$bands$wavelength, c(600, 480))
  expect_identical(graphics::par("mar"), before)
  b$frames$time[2] <- NA_real_
  expect_error(
    hv_plot(b, "trajectory", lim, weights = w, max_gap = .25),
    class = "hv_time"
  )
})

test_that("one untimed sample and one band need no artificial axis", {
  h <- hv_open(hv_source(array(2, c(1, 1, 1))))
  on.exit(hv_close(h))
  b <- hv_read_block(h)
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  expect_equal(hv_plot(b, limits = 1:2)$slot, 1)
  expect_true(is.na(hv_plot(b, "time_band", 1:2)$value[1, 1]))
})
