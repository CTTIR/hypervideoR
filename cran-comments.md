## Submission

This is a new submission: hypervideoR 0.1.0.

## Test environment and result

Ubuntu 26.04.1 LTS (x86_64), R 4.6.2, 17 December 2026:
full `R CMD check --as-cran` on the built source archive, including
examples, tests, vignettes and PDF/HTML manuals, with `NOT_CRAN` unset.

0 errors | 0 warnings | 1 note

The test suite passes 377 assertions with no failures, warnings or skips.

* checking CRAN incoming feasibility ... NOTE

  New submission.

  Optional companion packages cuvis.r, tivis.r and hyperspectR are declared
  in Suggests and available through the declared Additional_repositories
  location <https://cttir.r-universe.dev>. All three were found by the
  incoming availability check. They are used conditionally.

## Documentation

Seven long usage signatures were reflowed without changing their parsed
arguments. The documentation generator now uses the same narrower width,
so rebuilding help retains the complete signatures in the PDF manual.
Rd width checks and both manual formats pass.

## Downstream dependencies

No reverse dependencies were found in the current CRAN index, including
Suggests and Enhances.
