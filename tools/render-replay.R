# Optional moving illustration. Use a dark-on-light, fixed native scale.
# Run from the package root with hypervideoR, ragg and magick installed.
library(hypervideoR)
render_replay <- function() {
  h <- hv_open(hv_example())
  b <- tryCatch(hv_read_block(h), finally = hv_close(h))
  nm <- b$bands$wavelength
  w <- matrix(0, 64, 96)
  w[28:36, 36:44] <- 1
  s <- hv_roi_series(b, w, band = 7)
  spectra <- vapply(1:17, function(k) {
    hv_roi_series(b, w, band = k)$value
  }, numeric(17))
  files <- vapply(s$slot, function(j) tempfile(fileext = ".png"), "")
  on.exit(unlink(files))
  ink <- "#173451"
  teal <- "#00796b"
  blue <- "#1565c0"
  light <- "#d3dfe9"
  draw <- function(j) {
    ragg::agg_png(files[j], width = 1000, height = 432, res = 120)
    on.exit(grDevices::dev.off())
    layout(matrix(c(1, 1, 2, 3), 2), widths = c(1.11, 1))
    par(mar = c(1.4, .6, 2.4, .8), fg = ink, col = ink,
        col.lab = ink, col.axis = ink, family = "sans")
    values <- b$values[, , 7, j]
    valid <- b$valid[, , 7, j]
    color <- matrix(hcl.colors(256, "Viridis")[1 + round(values * 255 / 700)],
                    64, 96)
    color[valid %in% FALSE] <- "#ce267b"
    color[is.na(valid)] <- "#969fa2"
    plot.new()
    plot.window(c(.5, 96.5), c(64.5, .5), asp = 1, xaxs = "i", yaxs = "i")
    rasterImage(color, .5, 64.5, 96.5, .5, interpolate = FALSE)
    rect(35.5, 27.5, 44.5, 36.5, border = "white", lwd = 2)
    mtext(sprintf("600 nm    /    Slot %02d    /    %.2f s", j, s$time[j]),
          side = 3, line = .3, font = 2, col = ink)
    mtext("Fixed region     9 x 9 pixels     /     Scale 0 to 700",
          side = 1, line = .1, cex = .83, col = ink)
    par(mar = c(2.9, 3.5, 1.7, 1.1), mgp = c(1.7, .45, 0), tcl = -.22,
        cex = .86, las = 1)
    panel <- function(axis, data, k, col, label, title) {
      plot(axis, data, ylim = c(0, 700), type = "n", xlab = label,
           ylab = "", bty = "n")
      abline(h = axTicks(2), col = light)
      lines(axis, data, col = col, lwd = 2.6)
      abline(v = axis[k], lty = 2, col = "#b35212", lwd = 1.6)
      points(axis[k], data[k], col = "white", bg = col, pch = 21, cex = 1.8)
      mtext(title, 3, line = .3, adj = 0, col = ink, font = 2, cex = .94)
    }
    panel(nm, spectra[j, ], 7, blue, "Wavelength (nm)", "Regional spectrum")
    panel(s$time, s$value, j, teal, "Elapsed time (s)",
          sprintf("600 nm mean    /    %.1f native units", s$value[j]))
  }
  for (j in s$slot) draw(j)
  frames <- magick::image_read(files)
  delay <- as.integer(round(c(diff(s$time), .2) * 100))
  replay <- magick::image_animate(frames, delay = delay, loop = 1,
                                 optimize = TRUE)
  magick::image_write(replay, "man/figures/spectral-replay.gif")
}
render_replay()
