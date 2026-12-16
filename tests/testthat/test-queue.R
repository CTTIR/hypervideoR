test_that("a bounded waiting queue never evicts the running observation", {
  x <- hv_source(array(1:6, c(1, 1, 1, 6)), ticks = 1:6)
  x0 <- x
  run <- function(policy) {
    hv_replay_queue(x, service = 10, capacity = 2, policy = policy)
  }
  a <- run("reject_new")
  expect_identical(a$slots$status, rep(c("delivered", "rejected"), each = 3))
  expect_equal(a$slots$complete[1:3], c(10, 20, 30))
  expect_identical(
    which(run("drop_oldest")$slots$status == "delivered"),
    c(1L, 5L, 6L)
  )
  expect_identical(which(run("latest")$slots$status == "delivered"), c(1L, 6L))
  b <- run("block")
  expect_equal(b$counts[["delivered"]], 6)
  expect_equal(b$peak_waiting, 2)
  expect_true(any(b$slots$blocked > 0))
  expect_identical(run("block"), b)
  expect_identical(b$hardware$status, "BLOCKED")
  expect_false(b$hardware$qualified)
  expect_identical(x, x0)
  p <- hv_replay_queue(x, service = 10, capacity = 2, drain = FALSE)
  expect_equal(p$counts[["pending"]], 3)
  expect_error(hv_replay_queue(x, capacity = 0.1), class = "hv_queue")
  expect_error(hv_replay_queue(x, arrival = c(1:5, 1)), class = "hv_queue")
  expect_error(hv_replay_queue(x, faults = "invented"), class = "hv_queue")
})

test_that("faults, source gaps and restarts partition every physical slot", {
  fault <- c(
    "none",
    "disconnect",
    "none",
    "reconnect",
    "cancel",
    "restart",
    "host_reset",
    "device_reset",
    "write_error",
    "unpublished",
    "heartbeat_lost",
    "reconnect",
    "read_error",
    "none"
  )
  x <- hv_source(
    array(seq_along(fault), c(1, 1, 1, length(fault))),
    states = c(rep("present", 13), "missing"),
    vendor_id = rep("0", 14),
    ticks = seq_along(fault)
  )
  q <- hv_replay_queue(x, faults = fault)
  expect_identical(q$slots$slot, seq_along(fault))
  expect_equal(sum(q$counts), length(fault))
  expect_equal(q$counts[["unknown"]], 4)
  expect_equal(q$counts[["pending"]], 1)
  expect_equal(q$counts[["rejected"]], 3)
  expect_identical(q$slots$reason[14], "missing")
  expect_true(all(diff(q$slots$segment[6:8]) == 1))
  expect_false(q$slots$heartbeat[11])
  expect_true(q$slots$heartbeat[12])
  expect_true(all(is.na(q$latency$readout)))
  p <- hv_replay_queue(x, service = 4, faults = fault)
  expect_identical(p$slots$reason[1], "interrupted")
  expect_true(is.na(p$slots$complete[1]))
})

test_that("callbacks only consume completed slots and keep failures local", {
  h <- hv_open(hv_source(array(1:24, c(2, 2, 1, 6)), ticks = 1:6))
  on.exit(hv_close(h))
  ids <- integer()
  callback <- function(b) {
    ids <<- c(ids, b$frames$slot)
    if (b$frames$slot == 2) {
      base::stop("private callback context")
    }
    if (b$frames$slot == 3) {
      return(FALSE)
    }
    TRUE
  }
  q <- hv_replay_queue(
    h,
    arrival = seq(0, by = 0.5, length.out = 6),
    service = 0.25,
    telemetry = data.frame(readout = rep(.12, 6), temperature = 18:23),
    FUN = callback,
    rows = 1,
    cols = 1,
    bands = 1
  )
  expect_identical(ids, 1:6)
  expect_equal(q$counts[["delivered"]], 4)
  expect_identical(q$slots$reason[2:3], c("callback_error", "declined"))
  expect_true(q$peak_block_bytes > 0)
  expect_equal(unname(q$latency$readout), rep(.12, 3))
  expect_equal(unname(q$latency$delivery), rep(.25, 3))
  expect_false(any(grepl("private callback", capture.output(str(q)))))
  h$pid <- -1L
  expect_error(hv_replay_queue(h), class = "hv_closed")
  h$pid <- Sys.getpid()
  hv_close(h)
  expect_error(hv_replay_queue(h), class = "hv_closed")
})

test_that("a failing worker cannot upgrade a still into a timed stream", {
  h <- hv_open(hv_source(array(1:6, c(2, 3, 1))))
  on.exit(hv_close(h))
  before <- hv_read_block(h)
  pending <- hv_replay_queue(h, faults = "unpublished", FUN = function(b) {
    base::stop("unreachable")
  })
  expect_identical(pending$counts[["pending"]], 1L)
  expect_identical(pending$peak_block_bytes, 0)
  expect_identical(hv_read_block(h), before)
  expect_error(hv_validate(h, "time"), class = "hv_time")
  expect_identical(
    hv_replay_queue(h, faults = "cancel")$counts[["rejected"]],
    1L
  )
  expect_false(hv_replay_queue(h)$hardware$qualified)
})
