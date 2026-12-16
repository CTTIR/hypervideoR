test_that("resumed chunks bind selectors and survive callback cancellation", {
  skip_if_not_installed("rhdf5")
  d <- tempfile()
  dir.create(d)
  on.exit(unlink(d, recursive = TRUE))
  h <- hv_open(hv_source(array(1:24, c(2, 3, 1, 4)), ticks = 1:4))
  on.exit(hv_close(h), add = TRUE)
  read <- function(callback, ...) {
    hv_cache_walk(h, d, callback, slots = c(3, 1, 3), ...)
  }
  expect_error(read(function(b) base::stop("interrupted")), "interrupted")
  a <- read(function(b) TRUE)
  expect_equal(a$hit, c(TRUE, FALSE, TRUE))
  expect_equal(a$slot, c(3, 1, 3))
  z <- read(function(b) FALSE, rows = 2)
  expect_false(z$hit)
  expect_error(read(function(b) TRUE, disk_bytes = 1), class = "hv_resource")
  expect_true(all(read(function(b) TRUE)$hit))
  e <- read(function(b) TRUE, disk_bytes = max(a$bytes))
  expect_true(
    sum(file.size(list.files(
      d,
      "[.]h5$",
      recursive = TRUE,
      full.names = TRUE
    ))) <=
      max(a$bytes)
  )
  expect_false(e$hit[3])
  p <- list.files(d, "[.]h5$", recursive = TRUE, full.names = TRUE)
  rhdf5::h5write(array(99, c(3, 2, 1, 1)), p, "signal")
  expect_error(read(function(b) TRUE), class = "hv_identity")
  expect_error(read(function(b) TRUE), class = "hv_identity")
})
test_that("cache preserves user files and refuses busy generations", {
  skip_if_not_installed("rhdf5")
  d <- tempfile()
  dir.create(d)
  on.exit(unlink(d, recursive = TRUE))
  h <- hv_open(hv_source(array(1:6, c(2, 3, 1))))
  on.exit(hv_close(h), add = TRUE)
  dir.create(file.path(d, "hypervideoR-v1"))
  file.create(file.path(d, "hypervideoR-v1", "keep.h5"))
  expect_error(hv_cache_walk(h, d, identity), class = "hv_conflict")
  expect_true(file.exists(file.path(d, "hypervideoR-v1", "keep.h5")))
})
