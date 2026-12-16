.limits <- function(x) {
  .guard(
    length(x) == 2L && .monotone(x),
    "profile", "Supply two fixed increasing finite limits."
  )
}

.colours <- function(x, valid, limits, overlay = TRUE) {
  z <- 1L + round(255 * pmax(0, pmin(1, (x - limits[1]) / diff(limits))))
  out <- grDevices::hcl.colors(256, "Viridis")[z]
  out[!is.finite(x)] <- "#ce267b"
  if (overlay) {
    out[valid %in% FALSE] <- "#ce267b"
    out[is.na(valid)] <- "#969fa2"
  }
  out
}

.band_label <- function(b, k) {
  nm <- b$bands$wavelength[k]
  ifelse(is.finite(nm), paste(nm, "nm"), paste("Band", b$bands$native_index[k]))
}

.plot_unit <- function(b) {
  if (is.null(b$provenance$support)) b$quantity$unit else "native only"
}

.key <- function(limits, unit) {
  graphics::rasterImage(
    matrix(grDevices::hcl.colors(256, "Viridis"), 1),
    .08, .10, .45, .16, interpolate = FALSE
  )
  graphics::text(c(.08, .45), .048, labels = format(limits), cex = .84)
  graphics::text(.48, .13, unit, adj = 0, cex = .85)
  graphics::points(
    c(.65, .82), rep(.13, 2), pch = 15, col = c("#ce267b", "#969fa2")
  )
  graphics::text(
    c(.67, .84), .13, c("Excluded", "Unknown"), adj = 0, cex = .8
  )
}

.strip <- function(b, k, slots, limits) {
  d <- dim(b$values)
  if (is.null(slots)) slots <- unique(round(seq(1, d[4], length.out = 3)))
  j <- .sel(slots, d[4])
  .guard(length(j) <= 4L, "bounds", "Choose up to four positions.")
  n <- length(j)
  step <- .98 / n
  pin <- graphics::par("pin")
  ratio <- (d[2] / d[1]) * (pin[2] / pin[1])
  width <- min(step - .012, .58 * ratio)
  height <- width / ratio
  for (i in seq_along(j)) {
    col <- .colours(b$values[, , k, j[i]], b$valid[, , k, j[i]], limits)
    x <- .01 + step * (i - .5)
    graphics::rasterImage(
      matrix(col, d[1], d[2]),
      x - width / 2, .54 - height / 2,
      x + width / 2, .54 + height / 2, interpolate = FALSE
    )
    f <- b$frames[j[i], ]
    detail <- if (f$state != "present") {
      f$state
    } else if (is.finite(f$time)) {
      paste(format(f$time), "s")
    } else {
      "untimed"
    }
    graphics::text(
      x, .91, paste("Slot", f$slot, " / ", detail), font = 2, cex = .95
    )
  }
  .key(limits, .plot_unit(b))
  b$frames[j, , drop = FALSE]
}

.band_map <- function(block, weights, limits, coverage) {
  d <- dim(block$values)
  idx <- seq_len(d[3])
  series <- lapply(idx, function(k) {
    .roi_series(block, weights, k, coverage, "strict", d)
  })
  z <- do.call(rbind, lapply(series, function(s) s$value))
  valid <- do.call(rbind, lapply(series, function(s) {
    replace(s$valid, !s$valid & s$unknown > 0, NA)
  }))
  pixels <- matrix(.colours(z, valid, limits), d[3], d[4])
  graphics::rasterImage(
    pixels, .16, .34, .98, .97, interpolate = FALSE
  )
  ticks <- function(n) unique(round(seq(1, n, length.out = min(n, 9L))))
  k <- ticks(d[3])
  j <- ticks(d[4])
  graphics::text(
    .146, .97 - .63 * (k - .5) / d[3],
    .band_label(block, k), adj = 1, cex = .84
  )
  graphics::text(
    .16 + .82 * (j - .5) / d[4], .29,
    block$frames$slot[j], cex = .84
  )
  graphics::text(.57, .225, "Original slot", font = 2, cex = .88)
  .key(limits, .plot_unit(block))
  list(value = z, valid = valid, frames = block$frames, bands = block$bands)
}

.trace_plot <- function(block, weights, k, limits, coverage, max_gap) {
  s <- hv_roi_series(block, weights, k, coverage)
  event <- hv_events(s, max_gap)
  .guard(
    all(is.finite(s$time)),
    "time", "Use a slot plot when timestamps are missing."
  )
  graphics::par(mar = c(3.6, 4.5, 1, 1), mgp = c(2.4, .6, 0), tcl = -.22)
  graphics::plot(
    s$time, s$value, xlab = "Elapsed time (s)",
    ylab = paste(.band_label(block, k), "/", .plot_unit(block)),
    ylim = limits, type = "n", las = 1, bty = "n", yaxs = "i"
  )
  missing <- which(!event$supported)
  if (length(missing)) {
    graphics::rect(
      s$time[missing], limits[1], s$time[missing + 1], limits[2],
      col = "#e3ebf2", border = NA
    )
  }
  graphics::abline(h = graphics::axTicks(2), col = "#d2dee7")
  j <- which(event$supported)
  if (length(j)) {
    graphics::segments(
      s$time[j], s$value[j], s$time[j + 1], s$value[j + 1],
      col = "#00796b", lwd = 2.6
    )
  }
  graphics::points(s$time, s$value, pch = 21, bg = "#00796b", col = "white")
  list(series = s, event = event)
}

hv_plot <- function(
  block,
  view = c("frames", "time_band", "trajectory"),
  limits,
  band = 1L,
  slots = NULL,
  weights = NULL,
  coverage = 1,
  max_gap = NULL
) {
  view <- match.arg(view)
  d <- .block_shape(block)
  .limits(limits)
  k <- .sel(band, d[3])
  .guard(length(k) == 1, "bounds", "Choose one block band.")
  .guard(
    view == "frames" || is.null(slots),
    "bounds", "Select slots in hv_read_block for analysis views."
  )
  if (is.null(weights)) weights <- matrix(1, d[1], d[2])
  ink <- "#173451"
  old <- graphics::par(
    mar = rep(0, 4), col = ink, col.axis = ink, col.lab = ink,
    fg = ink, family = "sans", xaxs = "i", yaxs = "i"
  )
  on.exit(graphics::par(old))
  if (view == "trajectory") {
    return(invisible(.trace_plot(block, weights, k, limits, coverage, max_gap)))
  }
  graphics::plot.new()
  graphics::plot.window(c(0, 1), c(0, 1))
  if (view == "frames") {
    return(invisible(.strip(block, k, slots, limits)))
  }
  invisible(.band_map(block, weights, limits, coverage))
}
