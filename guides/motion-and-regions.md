# Follow a moving region and check the geometry

[Quickstart](hypervideoR.md) · [All guides](../README.md#guides) · [Executable source](../vignettes/motion-and-regions.Rmd)



**CTTIR · Hyperspectral imaging** · [hypervideoR](https://github.com/CTTIR/hypervideoR) · [Suite](https://github.com/CTTIR/hyperloom)

A fixed region measures the field under a coordinate. A moving region
measures the field under a target. This experiment separates those
questions and gives an independent check on the translation.

## Track structure independently of the response


``` r
library(hypervideoR)
h <- hv_open(hv_example())
b <- tryCatch(hv_read_block(h, bands = c(1, 7)), finally = hv_close(h))
hv_plot(b, limits = c(0, 700), band = 1)
```

<div class="figure">
<img src="../man/figures/motion-and-regions-structure-1.png" alt="At 480 nm the textured target translates without the central pulse."  />
<p class="caption">plot of chunk structure</p>
</div>

``` r
track <- hv_track(b, rows = 25:39, cols = 25:39, band = 1, radius = 3,
                  max_gap = .25)
track[c(1, 2, 9, 17), c("slot", "dx", "dy", "score", "reverse_error",
                        "visibility", "accepted")]
#>    slot dx dy score reverse_error visibility accepted
#> 1     1  0  0    NA            NA       seed    FALSE
#> 2     2  1  0     1             0   proposed    FALSE
#> 9     9  8  0     1             0   proposed    FALSE
#> 17   17 16  0     1             0   proposed    FALSE
```

The 480 nm structural channel contains no pulse. We reserve 600 nm for
analysis. The tracker searches integer offsets near the previous patch.
It checks correlation, distance from the runner-up and the reverse match.
It stops at ambiguous matches, search boundaries or unsupported patches.
A high score indicates similar texture. It cannot identify anatomy.

## Check every displacement against a known trajectory


``` r
truth <- seq_len(nrow(track)) - 1
plot(track$time, truth, type = "l", col = "#1565c0", lwd = 2, las = 1,
     xlab = "Elapsed time (s)", ylab = "Column displacement (pixels)",
     bty = "n")
points(track$time, track$dx, pch = 21, bg = "#00796b", col = "white", cex = 1.3)
legend("topleft", c("Programmed motion", "Proposed shift"), bty = "n",
       col = c("#1565c0", "#00796b"), lty = c(1, NA), pch = c(NA, 16))
```

<div class="figure">
<img src="../man/figures/motion-and-regions-errors-1.png" alt="Displacement proposals follow the expected line from zero to sixteen pixels."  />
<p class="caption">plot of chunk errors</p>
</div>

``` r
if (!all(track$dx == truth & track$dy == 0) || any(track$accepted)) {
  cli::cli_abort("Review displacement proposals.", class = "hv_example")
}
```

The shift is one pixel per observation. Unequal time intervals mean its
speed in pixels per second varies. No proposed shift is accepted
automatically. For a real recording, review the overlay against independent
landmarks before using a region. A rigid translation cannot model
deformation, out-of-plane motion or loss of visibility.

## Compare two estimands on the same recorded band

Use the programmed motion as ground truth for the moving mask. The fixed
mask is centred at the target's starting position. Both cover 81 pixels.
The second position in this two-band block contains source band 7.


``` r
fixed <- matrix(0, 64, 96)
fixed[28:36, 28:36] <- 1
moving <- array(0, c(64, 96, 17))
for (i in seq_along(truth)) {
  moving[28:36, 28:36 + truth[i], i] <- 1
}
a <- hv_roi_series(b, fixed, band = 2)
z <- hv_roi_series(b, moving, band = 2)
cols <- c("#1565c0", "#00796b")
matplot(a$time, cbind(a$value, z$value), type = "o", col = cols,
        lwd = 2, lty = 1:2, pch = c(1, 16), bty = "n", ylim = c(0, 700),
        xlab = "Elapsed time (s)", ylab = "600 nm mean (native)", las = 1)
legend("topleft", c("Fixed", "Moving"), col = cols, pch = c(1, 16),
       lty = 1:2, lwd = 2, bty = "n")
```

<div class="figure">
<img src="../man/figures/motion-and-regions-compare-1.png" alt="A stationary mask loses the target, while the moving mask recovers the complete 600 nm pulse."  />
<p class="caption">plot of chunk compare</p>
</div>

``` r
c(fixed = hv_events(a, .25)$area, moving = hv_events(z, .25)$area)
#>    fixed   moving
#> 1001.885 1136.128
```

The difference in integrated signal is caused by the choice of region.
Comparing these traces provides a sensitivity check. Calling the second
curve motion-corrected in an experiment would require independent evidence
that the mask stayed attached to the intended structure.

## Test the moving mask and the fixed grid separately

Propagate only the central seed weights. The code checks every recovered
mean against the independently programmed mask. Changing a displacement,
using the same native band for tracking and measurement, or moving the
seed outside the structural patch invalidates the procedure.


``` r
proposed <- hv_track_series(b, track, fixed, band = 2, max_gap = .25)
hv_validate_series(proposed, b$provenance$product)
if (!isTRUE(all.equal(proposed$value, z$value))) {
  cli::cli_abort("Check the moving means.", class = "hv_example")
}
proposed[c(1, 9, 17), c("time", "dx", "value", "motion_state", "accepted")]
#>    time dx    value motion_state accepted
#> 1   0.0  0 236.9136         seed    FALSE
#> 9   1.6  8 571.5309     proposed    FALSE
#> 17  3.2 16 236.9136     proposed    FALSE
```

For the fixed grid, subtract each pixel's mean over the first three
observations. Integrate from observation three through the end using
measured seconds. Divide by the covered duration to recover mean change.
The default coverage of one requires every interval. A lower threshold
can admit very different observation windows, so always compare support.


``` r
base_time <- b$frames$time[c(1, 3)]
m <- hv_response_map(b, band = 2, baseline = base_time, max_gap = .25)
hv_validate_response(m, b$provenance$product)
draw_map <- function(z, title, limits, colours) {
  rows <- rev(seq_len(nrow(z)))
  image(t(z[rows, ]), col = colours, zlim = limits, asp = 2 / 3,
        main = title, axes = FALSE, xlab = "", ylab = "", useRaster = TRUE)
  missing <- which(is.na(z), arr.ind = TRUE)
  if (nrow(missing)) {
    points((missing[, 2] - 1) / (ncol(z) - 1),
           1 - (missing[, 1] - 1) / (nrow(z) - 1), pch = 15,
           col = "#52677b", cex = .4)
  }
  box(col = "#b0bec5")
}
op <- par(mfrow = c(1, 2), mar = c(2.2, .5, 2.4, .5))
draw_map(m$mean, "Mean change (native)", c(-400, 400),
         hcl.colors(101, "Blue-Red 3"))
mtext("Blue -400     White 0     Red +400", side = 1, line = .7, cex = .9)
draw_map(m$coverage, "Time coverage", c(0, 1), hcl.colors(101, "Viridis"))
mtext("Purple 0     Yellow 1", side = 1, line = .7, cex = .9)
```

<div class="figure">
<img src="../man/figures/motion-and-regions-fixed-grid-1.png" alt="The moving target leaves a trail of positive and negative changes over fixed coordinates. Missing baseline and invalid areas have no supported duration."  />
<p class="caption">plot of chunk fixed-grid</p>
</div>

``` r
par(op)
m$peak_time[32, 40]
#> [1] 1.6
```

Grey marks missing signal in the first panel. White denotes zero change.
Check the corresponding support in the second panel. A peak time is the earliest
observed maximum among supported interval endpoints. The moving texture
also contributes to the response, so a spatial pattern alone cannot
establish a physiological change. Reference noise and serial dependence
would need separate uncertainty analyses.

## Stop at loss of support


``` r
h <- hv_open(hv_example(gap = TRUE))
g <- tryCatch(hv_read_block(h, bands = 1), finally = hv_close(h))
lost <- hv_track(g, 25:39, 25:39, 1, radius = 3)
lost[8:11, c("slot", "visibility", "reason", "dx")]
#>    slot visibility         reason dx
#> 8     8   proposed                 7
#> 9     9       lost            gap NA
#> 10   10 unobserved needs_reanchor NA
#> 11   11 unobserved needs_reanchor NA
if (lost$reason[9] != "gap" || any(is.finite(lost$dx[9:17]))) {
  cli::cli_abort("Tracking crossed a gap.", class = "hv_example")
}
```

A large time jump can also occur between consecutive slot numbers. Supply
a study-specific `max_gap` to `hv_track()` so that no patch comparison or
annotation proposal crosses that interval. The default has no elapsed
limit. A limit supplied only to `hv_track_series()` screens the summary
later, after the proposals have been made.

Start a new block at the first trustworthy observation and seed it again.
Do not fill missing offsets with zero. Record a new track identity when
continuity cannot be established.

## Test where the region choice matters most

Subtract the fixed-region estimate from the moving one at each capture.
A larger difference can arise when the fixed region drifts off the target
even after the pulse has subsided. Plot displacement alongside the
difference by using the known travel distance on the horizontal axis.


``` r
delta <- z$value - a$value
plot(truth, delta, type = "o", pch = 16, col = "#00796b", lwd = 2,
     xlab = "Travel from seed (pixels)", ylab = "Tracked minus fixed",
     bty = "n", las = 1)
abline(h = 0, col = "#78909c", lty = 2)
```

<div class="figure">
<img src="../man/figures/motion-and-regions-paired-motion-1.png" alt="Difference between tracked and fixed signals as the target moves away from its starting region."  />
<p class="caption">plot of chunk paired-motion</p>
</div>

``` r
data.frame(slot = z$slot, distance = truth, difference = delta)[c(1, 9, 17), ]
#>    slot distance difference
#> 1     1        0   0.000000
#> 9     9        8 120.296296
#> 17   17       16  -6.432099
```

These are paired measurements from one trajectory. Pooling the 17
differences as independent replicates would overstate the evidence.

## Verify the coordinate transform separately

Pixel centres in geometry transforms are zero-based. Selectors in R are
one-based. Here a synthetic second grid shifts points two columns right
and one row up. Keep two landmarks out of the fit.


``` r
from <- rbind(c(0, 0), c(90, 0), c(0, 60), c(90, 60), c(36, 24), c(61, 43))
to <- sweep(from, 2, c(2, -1), "+")
fit <- hv_register(from, to, holdout = 5:6, tolerance = .1)
round(fit$matrix, 6)
#>      [,1] [,2] [,3]
#> [1,]    1    0    2
#> [2,]    0    1   -1
#> [3,]    0    0    1
fit$residuals[fit$holdout]
#> [1] 0 0
```

Set a tolerance in target units before fitting. Inspect residuals on
independent controls and avoid extrapolating beyond their region.
Use `hv_proposal()` only with the original tracked block and a compatible
seed ROI. Hand off that proposal to **hyperannotatR** for review. Keep
the review decision, reviewer and mapping revision with the result.
