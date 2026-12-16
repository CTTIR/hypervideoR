# Read spectral changes with incomplete support

[Quickstart](hypervideoR.md) · [All guides](../README.md#guides) · [Executable source](../vignettes/signal-and-quality.Rmd)



**CTTIR · Hyperspectral imaging** · [hypervideoR](https://github.com/CTTIR/hypervideoR) · [Suite](https://github.com/CTTIR/hyperloom)

A bright pixel can be unusable. A missing quality code and a known
exclusion both remove a value from a strict mean, but they describe different
evidence. Here we trace their effects from the image to the event summary.

## Start with a signal you can inspect


``` r
library(hypervideoR)
h <- hv_open(hv_example())
b <- tryCatch(hv_read_block(h), finally = hv_close(h))
hv_plot(b, limits = c(0, 700), band = 7)
```

<div class="figure">
<img src="../man/figures/signal-and-quality-overview-1.png" alt="Three 600 nm frames show an excluded magenta corner and an unknown grey corner."  />
<p class="caption">plot of chunk overview</p>
</div>

``` r
table(b$valid[, , 7, 9], useNA = "always")
#>
#> FALSE  TRUE  <NA>
#>    35  6074    35
```

At 600 nm, 6,074 pixels have support. The lower right patch contains 35
known exclusions and the upper left contains 35 unknowns. Read raw words
in `b$quality`, wavelength eligibility in `b$band_valid` and acquisition
flags in `b$frames$frame_flags`. A single zero pixel word cannot settle a
warning that affects a whole frame. The joint mask `b$valid` combines
these checks with finite values.

## State what fraction of the area must be observed


``` r
field <- matrix(1, 64, 96)
full <- hv_roi_series(b, field, band = 7)
partial <- hv_roi_series(b, field, band = 7, coverage = .98)
diagnostic <- hv_roi_series(
  b, field, band = 7, coverage = .98, policy = "exploratory"
)
fields <- c("included", "unknown", "excluded", "coverage", "value", "reason")
rbind(full = full[9, fields], partial = partial[9, fields],
      diagnostic = diagnostic[9, fields])
#>            included unknown excluded  coverage    value               reason
#> full           6074      35       70 0.9886068       NA insufficient_support
#> partial        6074      35       70 0.9886068 137.4580              partial
#> diagnostic     6109      35       35 0.9943034 137.2894          exploratory
if (full$valid[9] || partial$included[9] != 6074 ||
      diagnostic$included[9] != 6109) {
  cli::cli_abort("Inspect native support counts.", class = "hv_example")
}
```

Full coverage fails, as it should. A predeclared 98% minimum makes the
strict estimate conditional on the eligible area. The exploratory estimate
also includes the 35 unresolved pixels with finite values. Its `unknown`
count overlaps `included`. Neither policy restores the excluded pixels.
Changing the coverage threshold after seeing a signal can bias a comparison.

## Compare a regional spectrum against its own reference

A large field dilutes this small pulse. Select the same central square used
in the Quickstart. Give the boundary cells half weight to illustrate a
fractional mask. Use the same weights throughout this comparison.


``` r
w <- field * 0
w[28:36, 36:44] <- 1
w[c(28, 36), 36:44] <- .5
w[28:36, c(36, 44)] <- .5
m <- vapply(1:17, function(k) {
  hv_roi_series(b, w, band = k)$value
}, numeric(17))
nm <- b$bands$wavelength
cols <- c("#1565c0", "#00796b")
matplot(nm, t(m[c(1, 9), ]), type = "n", ylim = c(0, 700), las = 1,
        xlab = "Wavelength (nm)", ylab = "Regional mean (native)", bty = "n")
abline(h = seq(0, 700, 100), col = "#dce6ee")
matlines(nm, t(m[c(1, 9), ]), type = "o", lty = 1:2, col = cols,
         pch = c(1, 16), lwd = 2)
legend("bottom", c("Slot 1", "Slot 9"), col = cols, pch = c(1, 16),
       lty = 1:2, lwd = 2, horiz = TRUE, bty = "n")
```

<div class="figure">
<img src="../man/figures/signal-and-quality-spectrum-1.png" alt="The regional spectrum at slot nine has a pronounced peak near 600 nm compared with the start."  />
<p class="caption">plot of chunk spectrum</p>
</div>

Rows of `m` are observations. Its columns are native bands. The mean is
the sum of eligible values multiplied by their weights, divided by the sum
of those weights. Coverage uses the **requested** area as its denominator.
The reported median is an unweighted description of included pixels.
Neither the number of pixels nor the sum of weights counts independent
subjects.

## Check the time and wavelength axes together


``` r
map <- hv_plot(b, "time_band", c(0, 700), weights = w)
```

<div class="figure">
<img src="../man/figures/signal-and-quality-response-1.png" alt="Across the 17 slots the narrow-band response is concentrated around slot nine."  />
<p class="caption">plot of chunk response</p>
</div>

``` r
if (!isTRUE(all.equal(map$value, t(m)))) {
  cli::cli_abort("Check band and slot order.", class = "hv_example")
}
```

The plotted matrix has bands down its rows and slots across its columns.
The check above detects a transposition error even though this matrix is
square. The display is ordinal on both axes. If the source band grid is
irregular, use its actual wavelengths for a spectrum.

## Vary the coverage requirement

Hold the signal, mask and region fixed. Sweep the minimum fraction of
visible area and count the captures with a reportable mean. This gives
a sensitivity analysis for a rule chosen before inspecting the result.


``` r
minimum <- c(.95, .98, .99, 1)
observed <- vapply(minimum, function(level) {
  result <- hv_roi_series(b, field, band = 7, coverage = level)
  sum(is.finite(result$value))
}, integer(1))
data.frame(minimum, observed, absent = nrow(b$frames) - observed)
#>   minimum observed absent
#> 1    0.95       17      0
#> 2    0.98       17      0
#> 3    0.99        0     17
#> 4    1.00        0     17
```

A constant mask can make the entire trace disappear at one threshold.
Record the requested area and the accepted fraction together. Lowering a
threshold after seeing the estimate would change the analysis rule.

## Report what remains uncertain

Alongside a figure, record the product identifier, source band, requested
region, minimum coverage, unresolved count and units. If all frame flags
are unresolved, the strict map may have no numerical entries. Inspect
the stored signal and acquisition log before choosing any alternative
analysis. Preserve the strict result with any diagnostic view.

The synthetic bands have no measured spectral response functions.
Agreement in a nominal wavelength alone cannot establish equivalence between
a TIVITA scan and a Cubert recording.
