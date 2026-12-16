# hypervideoR <picture class="cttir-readme-logo"><source class="cttir-logo-dark-source" media="(prefers-color-scheme: dark)" srcset="man/figures/logo-with-name-dark.png" /><img src="man/figures/logo-with-name.png" align="right" alt="hypervideoR logo" width="120" height="139" /></picture>

[![R package checks](https://github.com/CTTIR/hypervideoR/actions/workflows/R-CMD-check.yaml/badge.svg)](https://github.com/CTTIR/hypervideoR/actions/workflows/R-CMD-check.yaml)
[![Coverage check](https://github.com/CTTIR/hypervideoR/actions/workflows/test-coverage.yaml/badge.svg)](https://github.com/CTTIR/hypervideoR/actions/workflows/test-coverage.yaml)

**Recorded hyperspectral imaging in R**

Inspect a single shot, a TIVITA scan or a sequence of Cubert measurements. Select spatial windows without losing the source clock, original frame identity, wavelength indices or unresolved quality. Part of the [CTTIR spectral imaging suite](https://github.com/CTTIR/hyperloom).

## Installation

```r
install.packages("remotes")
remotes::install_github("CTTIR/hypervideoR")
```

The in-memory example requires no camera software. For files install the corresponding [tivis.r](https://github.com/CTTIR/tivis.r) or [cuvis.r](https://github.com/CTTIR/cuvis.r) reader from its current main branch. Cubert requires a linked CUVIS SDK. Initialize it explicitly in the reading process.

## A reproducible recording

```r
library(hypervideoR)
scene <- array(seq_len(3 * 5 * 7 * 4), c(3, 5, 7, 4))
x <- hv_source(scene, ticks = c(0, 71, 143, 214),
               wavelengths = seq(500, 560, 10),
               quality = array(0L, c(3, 5, 4)), frame_flags = rep(0L, 4))
h <- hv_open(x)
b <- hv_read_block(h, slots = c(4, 2), rows = 1:2, cols = 2:5, bands = c(7, 2))
b$frames[c("slot", "capture_tick", "time", "timing_quality")]
stopifnot(identical(dim(b$values), c(2L, 4L, 2L, 2L)))
hv_close(h)
```

## Native file workflows

```r
# Supply the verified local source path. Keep file resolution private.
scan_tile <- function(path) {
  x <- hv_source(path, profile = list(row_order = "bottom_up"))
  h <- hv_open(x, path)
  on.exit(hv_close(h))
  hv_read_block(h, rows = 10:30, cols = 4:28, space = "display")
}

recording_tile <- function(path) {
  cuvis.r::cuvis_init()
  on.exit(cuvis.r::cuvis_shutdown())
  x <- hv_source(path)
  h <- hv_open(x, path)
  on.exit(hv_close(h), add = TRUE, after = FALSE)
  hv_read_block(h, slots = 1L, rows = 10:30, cols = 4:28)
}
```

Declare the actual row order for the file profile. A display photo requires its own registration. Use `mode = "raw"` or `mode = "reflectance"` only to request an explicit SDK reconstruction. A stored read will refuse a missing cube. Reference warnings, unresolved support and absent clocks remain visible.

## Working with the suite

The signal and joint validity arrays follow row, column, band, slot order. All selectors are one-based. Spatial transforms map zero-based pixel centres to the native grid. A repeated or irregular axis retains its exact lookup. A physical conversion requires identified units, gain and offset. Exclude unknown support for quantitative summaries and keep it available for inspection.

Use [hyperspectaculR](https://github.com/CTTIR/hyperspectaculR) for fixed-scale rendering and [segmantR](https://github.com/CTTIR/segmantR) for per-frame image proposals. [hypermodR](https://github.com/CTTIR/hypermodR) owns training, model evaluation and independent-unit splits. Keep subject and acquisition linkage alongside the data.

Research software. The examples establish array and clock semantics. They provide no validation of clinical endpoints, live hardware timing or cross-instrument equivalence.

## Interchange and repeated scans

Save one bounded block with `hv_write_block(b, path)`. Check it with
`hv_load_block(path, expected = b$provenance$product)`. The optional rhdf5
backend preserves the native signal, quality words, validity, band support
and slot records. A Python reader sees `signal[slot, band, row, column]` and
`quality[slot, row, column]`. The JSON dataset `record_json` carries the
ordered frame and band tables. Unknown masks use code 2 and unavailable
quality words use -1. Use trusted files and keep metadata private.

`hv_scan_series()` requires evidence of an already registered common grid,
a linked group, explicit capture times and an exposure policy. Independent
visits and scans with incompatible axes cannot be pooled by this constructor.
For repeated passes, use `hv_cache_walk(h, directory, FUN, rows = 1:32,
cols = 1:32, disk_bytes = 128 * 1024^2)`. Choose a private local directory
and a callback such as `function(block) print(block$frames$slot)`.
Each request returns a receipt of reused and newly read slots. The callback
runs on every visit. The cache evicts older committed entries and needs
space for one additional staged block. Keep source files read-only.
Unverified SDK reconstructions are excluded from reuse.

## Inspect a recording

![The viewer shows a moving synthetic signal in the fifth slot, with a selected pixel and its nine-band spectrum.](man/figures/recorded-viewer.png)

The fixed scale stays the same as the recording plays. Select a pixel for
its spectrum, turn on the quality overlay or step through the original slots.
Outside the input controls, the arrow keys step and the space bar toggles playback.
Playback uses measured intervals and pauses at a discontinuity. The dataset
remains available to the analysis even if the display falls behind.

```r
v <- array(0, c(28, 36, 9, 5))
for (i in 1:5) for (j in 1:9) {
  v[, , j, i] <- outer(1:28, 1:36, function(r, c)
    120 * exp(-((r - 12)^2 + (c - 5 * i)^2) / 55) + r + c + j)
}
source_video <- hv_source(v, ticks = c(0, 320, 660, 970, 1300),
  quality = array(0, c(28, 36, 5)), frame_flags = rep(0, 5),
  wavelengths = seq(440, 840, 50))
h <- hv_open(source_video)
if (interactive()) shiny::runApp(hv_viewer(h, limits = c(0, 200), band = 4))
hv_close(h)
```

Install `shiny` and `later` for the viewer. See the [CTTIR walkthrough](https://cttir.github.io/website/projects/hsi-tissue-characterization/#replay-a-spectral-sequence-with-a-missing-frame) for a recording with a missing observation.

## Quantify supported intervals

An eight-second gap in a synthetic ramp hides the threshold crossing.
The three supported seconds contribute 34 native unit-seconds of area.

```r
seconds <- c(0, 1, 2, 10, 11)
ramp <- array(rep(2 * seconds + 3, each = 6), c(2, 3, 1, 5))
h <- hv_open(hv_source(ramp, ticks = seconds, tick_seconds = 1,
  quality = array(0, c(2, 3, 5)), frame_flags = rep(0, 5)))
s <- hv_roi_series(hv_read_block(h), weights = matrix(1, 2, 3), band = 1)
hv_close(h)
event <- hv_events(s, max_gap = 2, threshold = 15)
stopifnot(event$duration == 3, event$area == 34,
          event$status == "interval_censored", all(event$crossing == c(2, 10)))
```

Use a fractional area mask per slot for moving regions. For integer translation,
`hv_track()` checks the return match and stops on lost support. Start again
from a reviewed seed after loss. Use `hv_proposal()` to transfer a candidate
to [hyperannotatR](https://github.com/CTTIR/hyperannotatR) for review.
`hv_register()` and `hv_sync()` reserve independent anchors for checking
spatial and clock errors. Time outside the observed anchor range stays unknown.

## Licence

MIT © R. Heller
