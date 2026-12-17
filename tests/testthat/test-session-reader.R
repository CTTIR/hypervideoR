test_that("a timeline uses one compatible reader and propagates failures", {
  made <- 0L
  factory <- function(session, mode) {
    made <<- made + 1L
    function(slot, rows, cols) {
      list(session, mode, slot, rows, cols)
    }
  }
  local_mocked_bindings(.reader_api = function(package, symbol) {
    expect_identical(symbol, "cuvis_slot_reader")
    factory
  })
  read <- .timeline_reader("a", "raw")
  expect_equal(read(7, 1, 2), list("a", "raw", 7, 1, 2))
  expect_equal(read(2, 1, 3), list("a", "raw", 2, 1, 3))
  expect_identical(made, 1L)
  factory <- function(...) cli::cli_abort("invalid references")
  expect_error(.timeline_reader("b", "raw"), "invalid references")
})

test_that("older SDK wrappers use the original session and exact mode", {
  local_mocked_bindings(.reader_api = function(package, symbol) {
    if (symbol == "cuvis_slot_reader") {
      .guard(FALSE, "unavailable", "Older reader.")
    }
    function(s, j, rows, cols, mode) list(s, j, rows, cols, mode)
  })
  read <- .timeline_reader("a", "reflectance")
  expect_equal(read(7, 1, 2), list("a", 7, 1, 2, "reflectance"))
})
