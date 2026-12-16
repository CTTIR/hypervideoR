# Contributing to hypervideoR

Follow the [CTTIR contribution policy](https://github.com/CTTIR/.github/blob/main/CONTRIBUTING.md).
Use the `hv_` prefix, character identifiers, classed conditions and explicit
clock, quantity and geometry metadata. Keep reader dependencies optional.
The shared interchange contract lives in [hyperloom](https://github.com/CTTIR/hyperloom).

Add a small independent fixture and an adverse case for each change. Run
`Rscript tools/build-help.R` after changing public signatures. Build and
check the package, render the recorded replay vignette and inspect the
coverage and lint reports. Keep private recordings, paths, SDK binaries
and device settings outside the repository. State which reader builds
and devices a qualification covers.
