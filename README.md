# hypervideoR <picture class="cttir-readme-logo"><source class="cttir-logo-dark-source" media="(prefers-color-scheme: dark)" srcset="man/figures/logo-with-name-dark.png" /><img src="man/figures/logo-with-name.png" align="right" alt="hypervideoR logo" width="120" height="139" /></picture>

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

## Interchange

The signal and joint validity arrays follow row, column, band, slot order. All selectors are one-based. Spatial transforms map zero-based pixel centres to the native grid. A repeated or irregular axis retains its exact lookup. A physical conversion requires identified units, gain and offset. Exclude unknown support for quantitative summaries and keep it available for inspection.

Use [hyperspectaculR](https://github.com/CTTIR/hyperspectaculR) for fixed-scale rendering and [segmantR](https://github.com/CTTIR/segmantR) for per-frame image proposals. [hypermodR](https://github.com/CTTIR/hypermodR) owns training, model evaluation and independent-unit splits. Keep subject and acquisition linkage alongside the data.

Research software. The examples establish array and clock semantics. They provide no validation of clinical endpoints, live hardware timing or cross-instrument equivalence.

## Licence

MIT © R. Heller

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
