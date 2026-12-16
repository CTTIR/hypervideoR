test_that("optional capabilities remain distinct from evidence", {
  cap <- hv_capabilities()
  expect_false(any(cap$qualified))
  expect_true(cap$readable[1])
  expect_true(all(is.na(cap$readable[-1])))
  x <- hv_source(array(1:24, c(4, 3, 2)))
  y <- hv_source(array(25:48, c(4, 3, 2)))
  expect_error(hv_validate(x, "physical"), class = "hv_scale")
  z <- hv_scan_series(list(x, y), "linked", c(1, 3), "landmarks", "scan centre")
  snapshot <- jsonlite::fromJSON(hv_manifest(z))
  expect_identical(snapshot$metadata$sources$source_sha256[1], x$source_sha256)
  expect_false(grepl("payload", hv_manifest(z), fixed = TRUE))
  h <- hv_open(z, list(NULL, NULL))
  on.exit(hv_close(h))
  expect_equal(hv_walk(h, function(b) b$frames$slot < 2), 2)
  expect_equal(hv_walk(h, function(b) FALSE), 1)
  failed <- hv_replay_queue(h, rows = 30, FUN = identity)
  expect_true(all(failed$slots$reason == "read_error"))
})

test_that("an ambiguous patch and incomplete support cannot supply precision", {
  v <- array(rep(1:24, 4), c(4, 6, 1, 4))
  quality <- array(0L, c(4, 6, 4))
  quality[1, 1, ] <- c(NA, 1, 0, NA)
  src <- hv_source(v, ticks = 1:4, quality = quality, frame_flags = rep(0, 4))
  h <- hv_open(src)
  on.exit(hv_close(h))
  b <- hv_read_block(h)
  weights <- array(1, c(4, 6, 4))
  weights[, , 4] <- 0
  z <- hv_roi_series(b, weights, 1, coverage = 0.9)
  expect_equal(z$reason, c("partial", "partial", "ok", "insufficient_support"))
  expect_equal(z$included, c(23, 23, 24, 0))
  diag <- hv_roi_series(b, weights, 1, coverage = 0.9, policy = "exploratory")
  expect_equal(diag$reason[1], "exploratory")
  track <- hv_track(b, 2:4, 2:4, 1, radius = 3, policy = "exploratory")
  expect_equal(track$visibility[2], "lost")
  b$values[] <- 0
  expect_equal(hv_track(b, 2:4, 2:4, 1)$reason[2], "no_support")
  b$frames$segment[2] <- 2
  expect_equal(hv_track(b, 2:4, 2:4, 1)$reason[2], "gap")
})

test_that("only the starting continuous baseline can define an event", {
  s <- data.frame(
    slot = 1:5, time = 0:4, segment = 1, valid = TRUE, value = 2:6
  )
  expect_error(hv_events(s, 1, baseline = c(2, 4)), class = "hv_time")
  a <- hv_events(s, 1, baseline = c(0, 1), threshold = 2)
  expect_equal(a$crossing, c(2, 3))
  expect_equal(a$status, "bracketed")
  expect_equal(a$area, 6)
  expect_equal(hv_events(s, 1, 1)$status, "left_censored")
  expect_equal(hv_events(s, 1, 7)$status, "right_censored")
  s$valid[] <- FALSE
  expect_equal(hv_events(s, 1, 3)$status, "unsupported")
})

test_that("original frame keys resolve to the original slot", {
  v <- array(1:24, c(2, 3, 1, 4))
  x <- hv_source(v, ticks = 1:4, vendor_id = rep("0", 4))
  h <- hv_open(x)
  on.exit(hv_close(h))
  p <- hv_playhead(h)
  token <- hv_seek(p, x$frames$frame_id[4])
  expect_equal(hv_view(p, token)$frames$slot, 4)
  expect_error(hv_seek(p, "0"), class = "hv_identity")
})
