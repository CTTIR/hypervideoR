test_that("a missing or altered original plane cannot become clean", {
  z <- list(
    before = list(measurement_flags = 2L),
    values = array(1, c(2, 4, 1)),
    provenance = list(stored_quality_status = "missing_plane")
  )
  expect_true(all(is.na(.original_plane(z, 2L))))
  expect_error(.original_plane(z, 0L), class = "hv_identity")
  z$provenance$stored_quality_status <- "no_stored_image"
  expect_null(.original_plane(z, 2L))
  z$provenance$stored_quality_status <- "available"
  expect_error(.original_plane(z, 2L), class = "hv_quality")
  z$stored_quality <- matrix(0, 4, 2)
  expect_error(.original_plane(z, 2L), class = "hv_quality")
})

test_that("an absent quality plane and unknown flags remain unresolved", {
  decode <- function(flags, mask, domain) {
    list(
      eligible = mask == 0 & NA,
      frame_reasons = "unknown_bits",
      evidence = list(
        contract = "cuvis-quality-v1", scope = "cube",
        calibration_verified = FALSE
      )
    )
  }
  local_mocked_bindings(.reader_api = function(package, symbol) decode)
  a <- .cube_support(list(frame_flags = 2048), c(3L, 2L, 4L))
  expect_identical(a$reason, "unknown_bits+missing_pixel_quality")
  expect_true(all(is.na(a$valid)))
})

test_that("native viewer reports the actual scan context", {
  skip_if_not_installed("tivis.r")
  skip_if_not_installed("shiny")
  skip_if_not_installed("later")
  skip_if_not_installed("bslib", minimum_version = "0.6.2")
  skip_if_not("tivis_numeric_support" %in% getNamespaceExports("tivis.r"))
  path <- .reader_api("tivis.r", "tivis_example_file")()
  h <- hv_open(hv_source(path), path)
  on.exit(hv_close(h))
  app <- hv_viewer(h, c(0, 1), policy = "native")
  shiny::testServer(app$serverFuncSource(), {
    session$setInputs(position = 1, band = 1, qc = TRUE)
    expect_match(output$support$html, "Uncalibrated native only")
    expect_match(output$support$html, "no_pixel_quality")
    expect_true(all(is.na(block()$quality)))
    expect_true(all(block()$valid))
  })
})
