# Read native files and exchange bounded results

[Quickstart](hypervideoR.md) · [All guides](../README.md#guides) · [Executable source](../vignettes/native-files.Rmd)



**CTTIR · Hyperspectral imaging** · [hypervideoR](https://github.com/CTTIR/hypervideoR) · [Suite](https://github.com/CTTIR/hyperloom)

Choose the acquisition type before choosing a model. A single scan, an
auxiliary photograph, a measured sequence and registered repeat scans carry
different evidence about geometry and time. The executable examples below
use a small synthetic source. Two functions are provided for local files.

## Check the environment


``` r
library(hypervideoR)
hv_capabilities()[c("feature", "installed", "linked", "qualified")]
#>   feature installed linked qualified
#> 1  memory      TRUE   TRUE     FALSE
#> 2    scan      TRUE   TRUE     FALSE
#> 3  stored      TRUE   TRUE     FALSE
#> 4    hdf5      TRUE   TRUE     FALSE
#> 5  viewer      TRUE   TRUE     FALSE
```

An installed reader can still be missing its runtime. A linked runtime
cannot guarantee that a given stream is present or calibrated. Inspect the
source manifest locally. It may contain sensitive acquisition information.

## Read a TIVITA scan

Use **tivis.r** for the scan header and native windows. This example needs
the window and profile functions from the current reader. If an older
installation lacks them, install the current [tivis.r](https://github.com/CTTIR/tivis.r)
before working with native files. The function returns storage coordinates
unless you request display coordinates and supply a verified row order.


``` r
read_scan <- function(path, profile = list(), space = "storage") {
  x <- hv_source(path, profile = profile)
  h <- hv_open(x, path)
  on.exit(hv_close(h))
  hv_read_block(h, rows = 1:2, cols = 1:3, bands = 1:2, space = space)
}
required <- c("tivis_read_window", "tivis_profile", "tivis_example_file")
ready <- requireNamespace("tivis.r", quietly = TRUE) &&
  all(required %in% getNamespaceExports("tivis.r"))
if (ready) {
  scan <- read_scan(tivis.r::tivis_example_file())
  print(dim(scan$values))
  print(scan$frames[c("slot", "time", "timing_quality")])
} else {
  message("Install current tivis.r to run the optional scan example.")
}
#> [1] 2 3 2 1
#>   slot time timing_quality
#> 1    1   NA        missing
```

A scan has one slot and no inter-frame interval. Declare wavelengths and
a physical conversion only from verified source records. Preserve the
storage-to-display transform when transferring a region. A companion
photograph has its own grid. Verify registration before reusing a mask.

For repeated scans, `hv_scan_series()` requires distinct sources on an
already registered common grid, a group key, ticks, registration evidence
and an exposure policy. A scan timestamp cannot recover individual line
times.

## Open Cubert through cuvis.r

Use **cuvis.r** with its linked SDK. Initialise the SDK once in a fresh R
process and keep it active for every recording you intend to inspect.
Close each reader after use. An archive or text pointer must first resolve
to the original measurement file.


``` r
read_recording <- function(path, slots = 1L, mode = "stored") {
  if (!cuvis.r::cuvis_is_initialized()) cuvis.r::cuvis_init()
  x <- hv_source(path, mode = mode)
  h <- hv_open(x, path)
  on.exit(hv_close(h))
  f <- hv_frame_index(x)
  tile <- hv_read_block(h, slots = slots, rows = 1:8, cols = 1:12)
  list(index = f, block = tile)
}
```


``` r
rec <- read_recording(Sys.getenv("CUVIS_RECORDING"))
head(rec$index[c("slot", "time", "state", "frame_flags")])
table(rec$block$valid, useNA = "always")
```

You can call this function repeatedly in the same R process. Call
`cuvis.r::cuvis_shutdown()` **once, after the last reader closes**.
Restart R before initialising the SDK again after shutdown.

A stored single shot uses one slot. For a recording, choose original slots
after inspecting the index. Use `hv_channel(h, slot, key)` while the reader
is open for an available named channel. A photo, preview and spectral cube
are different products. Preserve their dimensions and channel identifiers.
Request `mode = "raw"` or `mode = "reflectance"` only when the intended
reconstruction and reference evidence are known. A warning can leave
strict support unresolved even when every stored sample is readable.

## What can a warned observation measure?

Use `hv_quality_report()` on the default read first. Each row represents
one request. The word counts use spatial positions as their denominator.
The support counts use row × column × band samples. An unknown sample
has insufficient evidence. An excluded sample failed a known condition.
Neither contributes to the default mean.

A narrower question is the mean of the recorded numbers in a declared
window. With current **tivis.r** or **cuvis.r**, request `policy = "native"`
when reading the **stored spectral cube**. This option is unavailable for
physical values, reconstructions, auxiliary imagery and memory arrays.
Keep the default filter in `hv_roi_series()`. It uses only samples marked
TRUE in that scope. The same choice in `hv_viewer()` labels the display
and shows the reason for each frame.


``` r
compare_support <- function(h, slots = 1L) {
  read <- function(policy) {
    hv_read_block(h, slots, rows = 1:2, cols = 1:3, bands = 1:2,
                  policy = policy)
  }
  joint <- read("strict")
  stored <- read("native")
  if (!identical(joint$values, stored$values) ||
        !identical(joint$quality, stored$quality)) {
    return("The source changed between reads. Reopen and verify the file.")
  }
  series <- hv_roi_series(stored, matrix(1, 2, 3), 1)
  list(
    strict = hv_quality_report(joint)[c("included", "excluded", "unknown")],
    native = hv_quality_report(stored)[c(
      "support_reason", "word_missing", "word_nonzero", "included"
    )],
    result = series[c("slot", "value", "coverage", "support_reason")]
  )
}

if (ready && "tivis_numeric_support" %in% getNamespaceExports("tivis.r")) {
  path <- tivis.r::tivis_example_file()
  h <- hv_open(hv_source(path), path)
  tryCatch(print(compare_support(h)), finally = hv_close(h))
}
#> $strict
#>   included excluded unknown
#> 1        0        0      12
#>
#> $native
#>                   support_reason word_missing word_nonzero included
#> 1 no_pixel_quality+ambient_clear            6            0       12
#>
#> $result
#>   slot     value coverage                 support_reason
#> 1    1 0.1147059        1 no_pixel_quality+ambient_clear
```

**Cubert.** The measurement word and the pixel plane have different scopes.
For example, word 80 records temperature mismatches for the dark (16) and
white (64) references. Word 2 reports poor reference quality. Neither
warning proves the size or direction of the error. The native rule permits
describing recorded numbers under reference warnings. It requires a zero
pixel word, usable frame evidence, a supported band and a finite sample.
A missing word or an unfamiliar bit cannot establish support. A warning
that disappears after SDK processing does not qualify a measurement.
Check `stored_flags` and `frame_flags` together. Where available, the
reconstructed block retains `stored_quality` alongside the new `quality`.

**TIVITA.** A delivered SpecCube position supplies no individual quality
word. In native scope, finite values are counted without clipping negative
values or values above one. The context distinguishes clear, warned,
missing and incomplete acquisition logs. Malformed or conflicting records
leave finite samples unresolved. A count of pixels affected by ambient
light cannot locate those pixels. Do not select or correct them by guesswork.

**Comparing frames.** First describe the entire requested region at the
default coverage of one. If its support changes, a second estimate on the
intersection of supported positions answers a different question. Report
the original area and retained fraction together. For a registered, fixed
grid, the following function keeps exactly the same coordinates across
all selected bands and slots. A moving target needs a reviewed track.


``` r
fixed_grid <- function(b, band) {
  keep <- apply(b$valid, c(1, 2), function(v) all(v %in% TRUE))
  list(
    original = length(keep), retained = sum(keep),
    fraction = mean(keep), series = hv_roi_series(b, keep, band)
  )
}
```

Keep the series attributes with the frame table when calling `hv_events()`.
An integral has native-value seconds as its unit. A single scan has no
elapsed-time integral. These descriptions do not establish calibration,
physiological validity or comparability between devices.

## Bound a recording read


``` r
x <- hv_example()
h <- hv_open(x, budget_bytes = 8 * 1024^2)
tile <- hv_read_block(h, slots = c(1, 9, 17), rows = 14:50,
                      cols = 16:73, bands = c(1, 7))
hv_plot(tile, limits = c(0, 700), band = 2)
```

<div class="figure">
<img src="../man/figures/native-files-tile-1.png" alt="Three small spatial windows retain their original slots and show the passing target at 600 nm."  />
<p class="caption">plot of chunk tile</p>
</div>

``` r
tile$provenance$estimated_bytes
#> [1] 827136
tile$geometry$transform
#>      [,1] [,2] [,3]
#> [1,]    1    0   15
#> [2,]    0    1   13
#> [3,]    0    0    1
```

Band position 2 is now source band 7. The affine matrix maps local
zero-based column and row centres to the native grid. A repeated or
irregular selection can have explicit coordinate maps instead. The reader's
allocation guard covers selected data structures. Allow additional memory
for the SDK, plotting device and any retained outputs.

## Stream one small region at a time


``` r
result <- new.env()
result$values <- rep(NA_real_, 17)
collect <- function(part) {
  s <- hv_roi_series(part, matrix(1, 9, 9), band = 1)
  result$values[s$slot] <- s$value
  TRUE
}
count <- hv_walk(h, collect, rows = 28:36, cols = 36:44, bands = 7)
hv_close(h)
values <- result$values
if (count != 17 || anyNA(values)) {
  cli::cli_abort("Inspect slot delivery and coverage.", class = "hv_example")
}
plot(x$frames$time, values, type = "p", col = "#00796b", pch = 16,
     xlab = "Elapsed time (s)", ylab = "600 nm mean (native)", las = 1,
     bty = "n")
```

<div class="figure">
<img src="../man/figures/native-files-stream-1.png" alt="The regional signal recovered one slot at a time peaks near the middle of the recording."  />
<p class="caption">plot of chunk stream</p>
</div>

The callback retains a scalar per slot. Return `FALSE` to stop early.
For repeat passes, `hv_cache_walk()` with a dedicated private directory
can reuse verified chunks. Inspect `hit` and keep the callback idempotent.
It runs even on a cache hit. Budget space for a staged block in addition
to the committed cache.

## Exchange a block without losing its mask


``` r
if (requireNamespace("rhdf5", quietly = TRUE)) {
  file <- tempfile(fileext = ".h5")
  hv_write_block(tile, file)
  copy <- hv_load_block(file, expected = tile$provenance$product)
  print(identical(copy$valid, tile$valid))
  print(identical(copy$frames, tile$frames))
  unlink(file)
}
#> [1] TRUE
#> [1] TRUE
```

Use trusted local files. R arrays follow row, column, band, slot order.
A Python HDF5 reader sees `signal[slot, band, row, column]` and
`quality[slot, row, column]`. In mask datasets 2 denotes unknown and in
quality datasets -1 denotes unavailable. Keep `record_json` with the data.

## Check the calibration evidence

An SDK can produce an image even when it cannot establish that the
references match the acquisition. With a recent **cuvis.r**, compare
original flags, integration time, sensor temperature, factory identity
and the actual decoded reference contents. The capability table reports
what the SDK accepts. Treat any reassignment as a separate experiment.


``` r
x <- hv_source(recording, source_sha256 = reviewed_sha)
h <- hv_open(x, recording)
audit <- hv_calibration_audit(h, slots = 1, verify_content = TRUE)
audit$references
audit$capabilities
hv_close(h)
```

On some stored recordings, the information layer follows a different
memory order from the cube. Compare the spatial pattern of a documented
flag with an independent check such as zero white-minus-dark spans.
Test multiple frames and a rectangular grid. Equal pixel counts cannot
verify coordinates. If the review confirms column-major order, use
`hv_quality_layout(x, reviewed_sha, review_id)` before opening a **new**
reader. The digest must identify the reviewed recording. The auxiliary
`cube_info_layer` remains available as delivered. Never transpose a tile
after cropping or transfer this decision to a reconstructed plane.

### A reviewed scale and its uncertainty

For a TIVITA export, a reflectance label alone supplies no multiplier.
The following arithmetic illustrates a simulated signal and an
independent reference multiplier. Both uncertainties are standard
uncertainties, each expressed in the units of its own input.


``` r
signal <- c(10, 30, 70)
u_signal <- rep(0.5, 3)
gain <- 0.01
u_gain <- 0.0002
data.frame(
  signal = signal,
  fraction = signal * gain,
  standard_uncertainty = sqrt((gain * u_signal)^2 + (signal * u_gain)^2)
)
#>   signal fraction standard_uncertainty
#> 1     10      0.1          0.005385165
#> 2     30      0.3          0.007810250
#> 3     70      0.7          0.014866069
```

For the real workflow, obtain the certificate digest independently.
The named materials include the original mask and a JSON protocol
with `id`, `evidence`, `uncertainty_evidence`, `independent` and a
predeclared `max_uncertainty` in fractions. The [certificate format](https://github.com/CTTIR/tivis.r/blob/main/man/tivis_reference.Rd)
identifies the exact source, log, conditions, wavelength grid and
uncertainty of the multiplier. An axis-only binding stays in native units.


``` r
paths <- c(protocol = protocol_file, qa = mask_file)
ref <- tivis.r::tivis_reference(scan, certificate, trusted_sha, paths)
h <- hv_open(hv_source(scan), scan)
b <- hv_reference_block(
  h, ref, certificate, paths, list(signal = u_window),
  rows = 1:8, cols = 1:8, bands = 1:3
)
hv_close(h)
hv_validate_calibration(b)
hv_quality_report(b)
b$uncertainty[1, 1, , 1]
```

Here `u_window` must have dimensions 8 by 8 by 3. The block keeps
unknown vendor quality words separate from external quality masks.
For a verified linear raw triplet, the protocol must additionally
supply effective gain, exact panel factors, panel uncertainties and
the rejection limits in `help("hv_reference_block")`. The **hyperspectR**
calculation uses the shared dark exposure once in the uncertainty model.
Never apply a raw correction to a processed export.

Save the product digest independently. Both HDF5 and the companion
adapters check the calibrated block before use. Uncertainty for a
regional mean requires an additional covariance model. A shared
multiplier error does not shrink with the number of pixels.

## Pin the requested block before handing it on

Save the product key alongside the selection. The example uses a second,
perfectly readable window with different bands. A correct reader must
still reject it as a substitute.


``` r
expected <- tile$provenance$product
hv_validate_block(tile, expected)
reader <- hv_open(hv_example())
other <- tryCatch(hv_read_block(reader, slots = 9, bands = 1),
                  finally = hv_close(reader))
tryCatch(hv_validate_block(other, expected),
         hv_identity = function(e) "Different selection detected")
#> [1] "Different selection detected"
other$bands
#>   native_index wavelength wavelength_evidence
#> 1            1        480     caller_declared
```

The key identifies a request. For `policy = "native"` the additional
observation digest covers the values, frame identifiers, support, band
axis and geometry. Re-read older native blocks from source before reuse.
Neither digest authenticates a certificate. An explicit TIVITA profile
with `evidence = list(wavelengths = "nominal")` keeps those centres in
`nominal_nm` and leaves the measured axis unavailable.

## Continue in the suite


``` r
image <- segmantR::sg_from_hsi_block(tile, 9)
scale <- hyperspectaculR::hsa_display_spec(c(0, 700))
panel <- hyperspectaculR::hsa_render_frame(tile, scale, 9)
model_input <- hypermodR::hm_from_hv_block(tile)
```

The first two calls identify original slot 9. Use **hyperannotatR** to
review registered masks. Preserve unresolved values and source identities
when passing data to **hypermodR**. For evaluation, keep all observations
from one independent unit in the same split. Three slots from one
recording cannot supply three independent participants.
