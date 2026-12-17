# Replay and measure a spectral recording

[Quickstart](hypervideoR.md) · [All guides](../README.md#guides) · [Executable source](../vignettes/recorded-replay.Rmd)



**CTTIR · Hyperspectral imaging** · [hypervideoR](https://github.com/CTTIR/hypervideoR) · [Suite](https://github.com/CTTIR/hyperloom)

A sequence can contain missing images, repeated device identifiers or
irregular intervals. Keeping all original slot positions lets us describe
what was observed and what was lost. This example uses synthetic values in
native units and works without a vendor runtime.

## Keep the original clock

Make an asymmetric recording with a deliberate interruption. The fifth
observation takes place ten seconds after capture began. Slot four marks a
missing image at three seconds.


``` r
library(hypervideoR)
seconds <- c(0, 1, 2, 3, 10, 11, 12)
signal <- array(0, c(8, 12, 3, 7))
for (i in seq_along(seconds)) {
  for (j in 1:3) {
    signal[, , j, i] <- outer(
      1:8, 1:12,
      function(r, c) 2 * seconds[i] + j + r / 10 + c / 100
    )
  }
}
x <- hv_source(
  signal,
  ticks = seconds,
  tick_seconds = 1,
  wavelengths = c(510, 570, 760),
  quality = array(0L, c(8, 12, 7)),
  frame_flags = rep(0, 7),
  states = replace(rep("present", 7), 4, "missing")
)
hv_segments(x)
#>   slot clock_id segment timing_quality break_before
#> 1    1   source       1          start         TRUE
#> 2    2   source       1        ordered        FALSE
#> 3    3   source       1        ordered        FALSE
#> 4    4   source       2        ordered         TRUE
#> 5    5   source       3        ordered         TRUE
#> 6    6   source       3        ordered        FALSE
#> 7    7   source       3        ordered        FALSE
```

Look up an image using its original key. A second seek makes the first
request stale. A missing slot carries a missing image and explicit exclusion.


``` r
h <- hv_open(x)
cursor <- hv_playhead(h)
ticket <- hv_seek(cursor, x$frames$frame_id[4])
absent <- hv_view(cursor, ticket)
if (!all(is.na(absent$values)) || any(absent$valid)) {
  cli::cli_abort("Unexpected support in a missing slot.", class = "hv_example")
}
hv_seek(cursor, 5L)
hv_view(cursor, rows = 3, cols = 4)$values
#> , , 1, 1
#>
#>       [,1]
#> [1,] 21.34
#>
#> , , 2, 1
#>
#>       [,1]
#> [1,] 22.34
#>
#> , , 3, 1
#>
#>       [,1]
#> [1,] 23.34
```

## Inspect a region on its native grid

Read one short temporal window. For larger sources, iterate over bounded
windows with `hv_walk()` and retain the summaries needed for analysis.
Here the same region is visible in each measured image. A moving target
would require separately reviewed weights for each slot.


``` r
b <- hv_read_block(h, rows = 3:6, cols = 4:8)
hv_close(h)
weights <- matrix(1, 4, 5)
r <- hv_roi_series(b, weights, band = 2)
r[c("slot", "time", "coverage", "value", "reason")]
#>   slot time coverage value               reason
#> 1    1    0        1  2.51                   ok
#> 2    2    1        1  4.51                   ok
#> 3    3    2        1  6.51                   ok
#> 4    4    3        0    NA insufficient_support
#> 5    5   10        1 22.51                   ok
#> 6    6   11        1 24.51                   ok
#> 7    7   12        1 26.51                   ok
event <- hv_events(r, max_gap = 2, threshold = 15)
matches <- identical(event$status, "interval_censored") &&
  event$duration == 4 &&
  isTRUE(all.equal(event$area, 58.04)) &&
  all(event$crossing == c(2, 10))
if (!matches) {
  cli::cli_abort("Unexpected event estimate.", class = "hv_example")
}
event[c("status", "duration", "area", "crossing")]
#> $status
#> [1] "interval_censored"
#>
#> $duration
#> [1] 4
#>
#> $area
#> [1] 58.04
#>
#> $crossing
#> [1]  2 10
```

The measured region has mean row 4.5 and mean column 6. At band two
its independent reference value is therefore `2 * time + 2.51`.
Integrating the two disjoint two-second intervals yields 58.04 native
unit-seconds. The eight seconds between observations at 2 and 10
contribute no area. A larger gap limit cannot restore missing images.


``` r
plot(r$time, r$value, type = "n", xlab = "Elapsed seconds",
     ylab = "Native signal at 570 nm", las = 1)
rect(2, par("usr")[3], 10, par("usr")[4], col = "#e7edf1", border = NA)
abline(h = 15, col = "#bd4f39", lty = 2)
for (k in which(event$supported)) {
  points(r$time[k + 0:1], r$value[k + 0:1], col = "#006c61",
         type = "o", lwd = 2, pch = 16)
}
text(6, 8, "No supported interval", col = "#123b51")
```

<div class="figure">
<img src="../man/figures/recorded-replay-plot-1.png" alt="Two rising line segments separated by an eight-second unknown interval."  />
<p class="caption">plot of chunk plot</p>
</div>

## Compare the recorded duration with a naive integral

A spreadsheet that simply removes blank rows joins observations across
the interruption. Quantify that error on the known synthetic signal.


``` r
keep <- which(is.finite(r$value))
v <- r$value[keep]
rectangles <- diff(r$time[keep]) * (v[-1] + v[-length(v)]) / 2
data.frame(method = c("contiguous", "drop missing rows"),
           seconds = c(event$duration, diff(range(r$time[keep]))),
           area = c(event$area, sum(rectangles)))
#>              method seconds   area
#> 1        contiguous       4  58.04
#> 2 drop missing rows      12 174.12
```

Both calculations use identical measured values. The difference is
entirely the assumed path through the gap. A supported duration of four
seconds leaves eight seconds outside the estimate. Report the duration
with the integral when comparing recordings.

## Move to measured inputs

For a single TIVITA scan, declare the row order only after verifying the
file profile. Use storage coordinates when display alignment is unknown.
The scan has no measured inter-frame interval. Group repeated acquisitions
only after establishing a common grid, group identity and exposure policy.

For a Cubert session, initialize `cuvis.r` in the process that owns the
reader. Preserve stored values and retrieve technical channels through
`hv_channel()`. A reconstructed measurement needs an explicit processing
mode. Keep its references and flags with the result. A zero quality code
at one pixel does not resolve a frame warning. The default strict summaries
exclude unresolved support. Inspect `unknown`, `included` and `excluded` before
making any interpretation.

Use `hv_viewer()` for inspection with a fixed native display range. Close the
reader when the app exits. To compare sensors, first establish calibration,
response functions, timing and matched support on independently acquired
targets. This synthetic example supplies none of that evidence.
