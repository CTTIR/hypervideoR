# hypervideoR <picture class="cttir-readme-logo"><source class="cttir-logo-dark-source" media="(prefers-color-scheme: dark)" srcset="man/figures/logo-with-name-dark.png" /><img src="man/figures/logo-with-name.png" align="right" alt="hypervideoR logo" width="120" height="139" /></picture>

The Zenodo DOI `10.5281/zenodo.25522730` is reserved for `hypervideoR` and will resolve after publication.

[![R package checks](https://github.com/CTTIR/hypervideoR/actions/workflows/R-CMD-check.yaml/badge.svg)](https://github.com/CTTIR/hypervideoR/actions/workflows/R-CMD-check.yaml)
[![Coverage check](https://github.com/CTTIR/hypervideoR/actions/workflows/test-coverage.yaml/badge.svg)](https://github.com/CTTIR/hypervideoR/actions/workflows/test-coverage.yaml)

[CTTIR](https://cttir.github.io/website/) · [Hyperspectral imaging](https://cttir.github.io/website/projects/hsi-tissue-characterization/) · [hyperloom](https://github.com/CTTIR/hyperloom)

**Inspect a spectral recording, follow a region and measure what changed.**
Read single shots, TIVITA scans and stored Cubert sequences. Keep the
original frame keys, capture clock, wavelengths and quality evidence with
every selected window.

<picture>
  <source media="(prefers-reduced-motion: reduce)" srcset="man/figures/hypervideoR-strip-1.png" />
  <img src="man/figures/spectral-replay.gif" alt="A moving synthetic target at 600 nm, the spectrum of a fixed square and its synchronised mean over 3.2 seconds." width="1000" />
</picture>

The target moves one column per observation. Inside the white square the
600 nm response rises and falls. The blue curve shows the regional spectrum
at the current slot. The teal curve shows the full recording. All example
images are synthetic. [Recreate the replay](https://github.com/CTTIR/hypervideoR/blob/main/tools/render-replay.R).

## Installation

```r
install.packages("remotes")
remotes::install_github("CTTIR/hypervideoR", build_vignettes = TRUE)
```

The example runs without vendor software. For native files use
[tivis.r](https://github.com/CTTIR/tivis.r) or
[cuvis.r](https://github.com/CTTIR/cuvis.r) with its linked SDK.
The [hyperloom](https://github.com/CTTIR/hyperloom) metapackage installs
all nine members. Attach them with `library(hyperloom)` or use the
individual namespaces. Check local features with `hv_capabilities()`.

For exchange, save `b$provenance$product` and use
`hv_validate_block(b, expected)` before analysis. Re-read older native
blocks once to bind their data, band evidence and geometry to the quality
record. A nominal TIVITA grid belongs in `nominal_nm` with explicit
profile evidence. Never infer measured centres from a band count.

## Quickstart

Read a 64 × 96 pixel target at 17 wavelengths and 17 time points. Compare
slots 1, 9 and 17 at 600 nm on one fixed scale.

```r
library(hypervideoR)
x <- hv_example()
h <- hv_open(x)
b <- tryCatch(hv_read_block(h), finally = hv_close(h))
limits <- c(0, 700)
hv_plot(b, "frames", limits, band = 7)
```

![Three original slots on a single native scale. Grey marks unknown pixels and magenta marks exclusions.](man/figures/hypervideoR-strip-1.png)

Select a fixed nine by nine pixel square. First compare all wavelengths by
slot. Then use **elapsed seconds** to integrate the signal at 600 nm.

```r
w <- matrix(0, 64, 96)
w[28:36, 36:44] <- 1
m <- hv_plot(b, "time_band", limits, weights = w)
trace <- hv_plot(b, "trajectory", limits, band = 7, weights = w,
                 max_gap = .25)
abline(h = 400, col = "#b65019", lty = 2, lwd = 2)
event <- hv_events(trace$series, max_gap = .25, threshold = 400)
event[c("status", "crossing", "duration", "area")]
```

![Regional spectrum by original slot. The highest mean is at 600 nm in slot nine.](man/figures/hypervideoR-bands-1.png)

![Regional signal at 600 nm with a dashed threshold at 400 native units.](man/figures/hypervideoR-trace-1.png)

The first rising crossing lies between **0.98 and 1.20 seconds**. The
supported area is 1,111.07 native unit-seconds over 3.2 seconds. Replace
`hv_example()` with `hv_example(gap = TRUE)` to remove the central observation.
The two neighbouring intervals then contribute no area.

![A missing peak removes 0.40 seconds of support, shown in grey.](man/figures/hypervideoR-gap-1.png)

## Guides

Read the [documentation site](https://cttir.github.io/hypervideoR/), browse the illustrated guides on GitHub or open the executable vignettes
locally with `vignette("hypervideoR", package = "hypervideoR")` and
`vignette(package = "hypervideoR")`.

| Guide | What you will learn |
|:--|:--|
| [Quickstart](https://github.com/CTTIR/hypervideoR/blob/main/guides/hypervideoR.md) | Go from the recording to a reproducible regional estimate and inspect the peak. |
| [Signal and quality](https://github.com/CTTIR/hypervideoR/blob/main/guides/signal-and-quality.md) | Read quality words, compare spectra and audit fractional weights. |
| [Motion and regions](https://github.com/CTTIR/hypervideoR/blob/main/guides/motion-and-regions.md) | Check translations, stop at lost support and verify landmarks. |
| [Gaps and censoring](https://github.com/CTTIR/hypervideoR/blob/main/guides/recorded-replay.md) | Recover a known integral and bound a crossing hidden by a missing frame. |
| [Clock drift and queues](https://github.com/CTTIR/hypervideoR/blob/main/guides/clocks-and-queues.md) | Check held-out anchors and compare four replay policies under load. |
| [Native files and exchange](https://github.com/CTTIR/hypervideoR/blob/main/guides/native-files.md) | Open TIVITA and Cubert inputs, process bounded windows and preserve masks in HDF5. |

Each [vignette](https://github.com/CTTIR/hypervideoR/tree/main/vignettes)
includes its plotting code. [Rebuild the illustrated guides](https://github.com/CTTIR/hypervideoR/blob/main/tools/render-guides.R)
from those sources.

## Inspect a recording in Shiny

```r
install.packages(c("shiny", "later", "bslib"))
library(hypervideoR)
h <- hv_open(hv_example())
if (interactive()) {
  tryCatch(
    shiny::runApp(hv_viewer(h, limits = c(0, 700), band = 7, max_gap = .25)),
    finally = hv_close(h)
  )
} else {
  hv_close(h)
}
```

![At slot nine the viewer shows a 600 nm frame, the selected pixel spectrum, eligible and unknown pixel counts and frame flags.](man/figures/recorded-viewer.png)

Click a pixel for its linked spectrum. At slot 9, row 32 and column 40,
the synthetic value at 600 nm is 645. Turn off the quality overlay to see
unresolved stored values. Their eligibility stays unchanged. Outside input
controls, use the arrows to step and space to play or pause. Automatic
playback pauses at discontinuities. Inspect the original frame key and
timing under **Frame identity and acquisition details**.

## Follow the target

![A fixed square loses part of the target as it moves. A mask that follows the programmed motion recovers the full pulse.](man/figures/motion-and-regions-compare-1.png)

Use `hv_time_runs(x, max_gap = .25)` on an indexed recording to locate
continuous windows before reading a block. Check the original and
processed frame words, then verify pixel support in each selected window.
Use `hv_track()` on the independent 480 nm structure. Check the return
match and the separation from the runner-up. Review each proposed offset
before measuring the 600 nm response. `hv_proposal()` transfers a candidate
to [hyperannotatR](https://github.com/CTTIR/hyperannotatR) for review.
`hv_register()` and `hv_sync()` reserve independent anchors for checking
spatial and clock errors. Time outside the observed anchor range stays
unknown.

Compare the proposed trajectory with the field at fixed image coordinates.
This synthetic target moves through a pulse. A fixed pixel can change
simply because the target crossed it.

```r
x <- hv_example()
hv_time_runs(x, max_gap = .25)$runs
h <- hv_open(x)
b <- tryCatch(hv_read_block(h, bands = c(1, 7)), finally = hv_close(h))
track <- hv_track(b, 25:39, 25:39, 1, radius = 3, max_gap = .25)
w <- matrix(0, 64, 96)
w[28:36, 28:36] <- 1
proposal <- hv_track_series(b, track, w, band = 2, max_gap = .25)
hv_events(proposal, .25)$duration
m <- hv_response_map(b, 2, b$frames$time[c(1, 3)], max_gap = .25)
m$peak_time[32, 40]
```

![Mean change at fixed coordinates and the fraction of supported response time.](man/figures/motion-and-regions-fixed-grid-1.png)

The [worked example](https://cttir.github.io/hypervideoR/articles/motion-and-regions.html) checks the proposals
against the programmed trajectory. For recorded imagery, keep the motion
review, the temporal support and the original measurement units together.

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
  if (!cuvis.r::cuvis_is_initialized()) cuvis.r::cuvis_init()
  x <- hv_source(path)
  h <- hv_open(x, path)
  on.exit(hv_close(h))
  hv_read_block(h, slots = 1L, rows = 10:30, cols = 4:28)
}
```

Keep the SDK active between Cubert reads. Call `cuvis.r::cuvis_shutdown()`
only after closing the final reader. Restart R before using the SDK again.

Declare the actual row order for the file profile. A display photo requires its own registration. Use `mode = "raw"` or `mode = "reflectance"` only to request an explicit SDK reconstruction. A stored read will refuse a missing cube. Reference warnings, unresolved support and absent clocks remain visible.

### When a recording has warnings

Start with `hv_quality_report(block)`. A readable value may still have
unknown support. To measure only what the file contains, use current
**cuvis.r** or **tivis.r** with a stored spectral source. The example
compares support in the same fixed window. It requires full coverage
before reporting a mean. Initialise the SDK first for Cubert files.

```r
compare_window <- function(path, slots = 1L) {
  h <- hv_open(hv_source(path), path)
  on.exit(hv_close(h))
  read <- function(policy) {
    hv_read_block(h, slots, rows = 10:30, cols = 4:28, bands = 1,
                  policy = policy)
  }
  joint <- hv_quality_report(read("strict"))
  b <- read("native")
  s <- hv_roi_series(b, matrix(1, 21, 25), band = 1)
  data.frame(strict_included = joint$included,
             s[c("slot", "support_reason", "included", "coverage", "value")])
}
# compare_window("scan_SpecCube.dat")
# compare_window("recording.cu3s", slots = 1:3)
```

This opt-in calculation uses **uncalibrated native units**. A Cubert
reference warning stays visible and nonzero pixel words never contribute.
For TIVITA the report distinguishes missing pixel words from the finite
samples delivered by the reader. A log warning applies to the acquisition.
Consult the [native file guide](https://cttir.github.io/hypervideoR/articles/native-files.html) before comparing
regions or times. Keep the default strict read for quality-qualified work.

### Check references before interpreting a change

[Inspect the calibration evidence](https://cttir.github.io/hypervideoR/articles/native-files.html#check-the-calibration-evidence)
with `hv_calibration_audit()`. A processing context may accept a reference
and still report different values from the original recording. Verify the
detector geometry independently before aligning a Cubert quality plane.
For a TIVITA scan with an externally reviewed reference certificate,
`hv_reference_block()` keeps standard uncertainties beside the values.
An unverified scan retains its existing native and strict access rules.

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

## Licence

MIT © R. Heller
