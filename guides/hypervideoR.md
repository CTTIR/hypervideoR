# Quickstart for spectral recordings

[Quickstart](hypervideoR.md) · [All guides](../README.md#guides) · [Executable source](../vignettes/hypervideoR.Rmd)



**CTTIR · Hyperspectral imaging** · [hypervideoR](https://github.com/CTTIR/hypervideoR) · [Suite](https://github.com/CTTIR/hyperloom)

What changes as a target moves through a spectral recording? Start with a
known signal, find its peak in space and wavelength, then measure how much
time you can actually support. This example uses only **hypervideoR** and
base R. All public figures use synthetic observations.

## Read the recording once

The target moves one column to the right in every observation. An independent
pulse changes the centre most strongly at 600 nm. The instrument clock in this
example alternates 180 and 220 millisecond intervals.


``` r
library(hypervideoR)
x <- hv_example()
h <- hv_open(x)
b <- tryCatch(hv_read_block(h), finally = hv_close(h))
dim(b$values)
#> [1] 64 96 17 17
b$frames[1:4, c("slot", "capture_tick", "time", "segment")]
#>   slot capture_tick time segment
#> 1    1            0 0.00       1
#> 2    2          180 0.18       1
#> 3    3          400 0.40       1
#> 4    4          580 0.58       1
b$bands[c(1, 7, 17), ]
#>    native_index wavelength wavelength_evidence
#> 1             1        480     caller_declared
#> 7             7        600     caller_declared
#> 17           17        800     caller_declared
```

Read dimensions as **row, column, band, slot**. Selectors in a block are
one-based positions. If you request bands 7 and 1 in that order, position 1
now addresses source band 7. Original identifiers stay in `b$bands` and
`b$frames`. You can close the reader after obtaining a block.

## Compare frames on one scale


``` r
limits <- c(0, 700)
hv_plot(b, "frames", limits, band = 7, slots = c(1, 9, 17))
```

<div class="figure">
<img src="../man/figures/hypervideoR-strip-1.png" alt="The same textured target moves right and brightens centrally at the middle slot."  />
<p class="caption">plot of chunk strip</p>
</div>

The central yellow patch is strongest in the middle frame. Every panel uses
the same limits. The grey patch at upper left has unknown quality. The
magenta patch at lower right is excluded. Both remain visible even when the
underlying values are finite.

## Find the response by wavelength

Set a nine by nine pixel region around the centre of the field at slot 9.
The mask stays put while the target moves. This answers a question about a
fixed location. Following the object would answer a different question.


``` r
w <- matrix(0, 64, 96)
w[28:36, 36:44] <- 1
m <- hv_plot(b, "time_band", limits, weights = w)
```

<div class="figure">
<img src="../man/figures/hypervideoR-bands-1.png" alt="The brightest part of the regional mean map lies at 600 nm and slot nine."  />
<p class="caption">plot of chunk bands</p>
</div>

``` r
peak <- which(m$value == max(m$value), arr.ind = TRUE)
c(nm = m$bands$wavelength[peak[1, 1]], slot = m$frames$slot[peak[1, 2]])
#>   nm slot
#>  600    9
```

Each square represents one mean at a recorded band and slot. The map uses
equal slot spacing so every observation remains visible. It cannot show
elapsed duration. Use the measured clock for that.

## Measure an event


``` r
trace <- hv_plot(b, "trajectory", limits, band = 7, weights = w,
                 max_gap = .25)
abline(h = 400, col = "#b65019", lty = 2, lwd = 2)
```

<div class="figure">
<img src="../man/figures/hypervideoR-trace-1.png" alt="Measured regional signal rises above 400 between 0.98 and 1.20 seconds."  />
<p class="caption">plot of chunk trace</p>
</div>

``` r
event <- hv_events(trace$series, max_gap = .25, threshold = 400)
event[c("status", "crossing", "duration", "area", "mean")]
#> $status
#> [1] "bracketed"
#>
#> $crossing
#> [1] 0.98 1.20
#>
#> $duration
#> [1] 3.2
#>
#> $area
#> [1] 1111.069
#>
#> $mean
#> [1] 347.2091
if (abs(event$area - 1111.069) > .001 ||
      !isTRUE(all.equal(event$crossing, c(.98, 1.2)))) {
  cli::cli_abort("Check the clock and fixed ROI.", class = "hv_example")
}
```

A limit of 0.25 seconds admits both expected intervals. The first rising
crossing of 400 is bracketed by 0.98 and 1.20 seconds. The integrated signal
is about 1,111.07 native unit-seconds over 3.2 seconds. Divide by supported
duration for a time-weighted mean. Equal weighting of the 17 samples would
answer a different question.

## Remove one observation


``` r
h <- hv_open(hv_example(gap = TRUE))
g <- tryCatch(hv_read_block(h, bands = 7), finally = hv_close(h))
interrupted <- hv_plot(g, "trajectory", limits, weights = w, max_gap = .25)
```

<div class="figure">
<img src="../man/figures/hypervideoR-gap-1.png" alt="A shaded interval across the peak separates the two supported traces."  />
<p class="caption">plot of chunk gap</p>
</div>

``` r
interrupted$event[c("duration", "excluded_duration")]
#> $duration
#> [1] 2.8
#>
#> $excluded_duration
#> [1] 0.4
```

One missing slot removes **two adjacent intervals**. Their durations add to
0.40 seconds. No line spans the grey area. In this example the peak itself
is unobserved, so even the maximum eligible measurement has changed.

## Inspect a pixel interactively

Install `shiny`, `later` and `bslib` for local replay. Move to slot 9 and
click row 32, column 40. The selected band reads 645 native units and the
linked spectrum shows the response around 600 nm. Use the arrow keys to step
or the space bar to play outside text controls. Press **Next** to inspect a
missing slot that stopped automatic playback.


``` r
h <- hv_open(x)
tryCatch(
  shiny::runApp(hv_viewer(h, limits, band = 7, max_gap = .25)),
  finally = hv_close(h)
)
```

The viewer connects adjacent eligible measurements and marks excluded or
unresolved values separately. Turning off the overlay exposes the underlying
image for inspection. It leaves all analysis masks unchanged.

## Check the support behind the peak

At the pulse centre, compare the central region with the whole detector.
Keep unknown pixels separate from rejected ones. The quality map spans
17 bands per pixel, so a pixel count and a sample count answer different
questions.


``` r
q <- hv_quality_report(b)
q[q$slot == 9, c("pixels", "samples", "included", "excluded", "unknown")]
#>   pixels samples included excluded unknown
#> 9   6144  104448   103258      595     595
state <- b$valid[, , 7, 9]
table(region = ifelse(w > 0, "central", "outside"),
      status = ifelse(is.na(state), "unknown",
                      ifelse(state, "included", "excluded")))
#>          status
#> region    excluded included unknown
#>   central        0       81       0
#>   outside       35     5993      35
```

In this example every central pixel is supported. A change to the region
would also change the population behind the trace. Save the region and
the quality counts with the peak.

## Continue with a specific question

| Question | Worked example |
|:--|:--|
| Which pixels count? | [Support and fractional weights](https://github.com/CTTIR/hypervideoR/blob/main/guides/signal-and-quality.md) |
| What if the target moves? | [Tracking and registration](https://github.com/CTTIR/hypervideoR/blob/main/guides/motion-and-regions.md) |
| What happened during a gap? | [Crossing bounds and a known integral](https://github.com/CTTIR/hypervideoR/blob/main/guides/recorded-replay.md) |
| What can a slow reader lose? | [Clock drift and replay queues](https://github.com/CTTIR/hypervideoR/blob/main/guides/clocks-and-queues.md) |
| How do I work with large recordings? | [Native files and bounded exchange](https://github.com/CTTIR/hypervideoR/blob/main/guides/native-files.md) |
