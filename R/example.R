# Analytic moving target with an independent, wavelength-selective pulse.
hv_example <- function(gap = FALSE) {
  .guard(
    isTRUE(gap) || isFALSE(gap),
    "profile", "Choose TRUE or FALSE for gap."
  )
  nm <- seq(480, 800, by = 20)
  y <- row(matrix(0, 64, 96)) - 32
  x <- col(y) - 32
  backdrop <- 125 + 45 * sin(x / 8 + cos(y / 7)) +
    24 * cos(y / 4) + 10 * sin(x * y) +
    160 * exp(-((y + 22 - 4 * sin(x / 6)) / 1.6)^2) +
    105 * exp(-((y - 19 + 6 * cos(x / 13)) / 2.4)^2)
  pulse <- exp(-((1:17 - 9) / 3.2)^2)
  response <- exp(-((nm - 600) / 39)^2)
  response[1] <- 0
  shape <- .83 + .23 * cos((nm - 500) / 36)
  a <- array(0, c(64, 96, 17, 17))
  for (j in 1:17) {
    u <- x - (j - 1)
    r <- sqrt((u / 1.18)^2 + y^2)
    edge <- stats::plogis(2 * (17 - r))
    core <- 375 + 64 * cos(r * 1.55) + 47 * sin(u + y / 2) +
      64 * sin(u * y * .38) + 115 * exp(-((r - 15) / 1.5)^2)
    base <- backdrop * (1 - edge) + core * edge
    active <- 375 * exp(-(r / 10)^2) * pulse[j]
    for (k in seq_along(nm)) {
      a[, , k, j] <- round(base * shape[k] + active * response[k])
    }
  }
  quality <- array(0L, c(64, 96, 17))
  quality[5:9, 6:12, ] <- NA_integer_
  quality[56:60, 85:91, ] <- 1L
  states <- rep("present", 17)
  if (gap) states[9] <- "missing"
  hv_source(
    a, ticks = c(0, cumsum(rep(c(180, 220), 8))),
    wavelengths = nm, quality = quality, states = states,
    frame_flags = rep(0L, 17)
  )
}
