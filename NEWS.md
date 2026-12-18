# hypervideoR 0.1.0

* Plan contiguous windows with `hv_time_runs()`, preserving physical slots,
  clock discontinuities and original frame warnings. Limit patch matching
  with `max_gap` and use the same inclusive time limit for maps, events
  and playback, including decimal intervals at the threshold.

* Follow seed masks with checked translation proposals. Recompute older
  tracks before use to bind their original patch to the displacements.
* Add fixed-grid baseline response maps with elapsed duration, coverage,
  signed area, mean change, observed peak and peak timing.

* Wrap long function signatures so the PDF manual shows every argument.

* Bind native samples, band evidence and geometry to the quality record.
  Verify selections with `hv_validate_block()` and rebuild earlier native caches.
* Keep explicitly nominal TIVITA centres separate from the measured axis.
* Add paired motion, duration, coverage, handoff and latency examples.

* Inspect acquisition-bound references with `hv_calibration_audit()`.
  Use `hv_quality_layout()` only for independently verified Cubert grids.
* Carry reviewed TIVITA scale and raw panel results with their standard
  uncertainties through HDF5, region summaries and companion packages.

* Audit support per requested slot with `hv_quality_report()`. Opt into
  descriptive native values for stored instrument cubes, with scope,
  reasons and unknowns retained during analysis and exchange.
* Preserve original measurement warnings and pixel exclusions when an
  SDK reconstruction changes reported quality.

* Index stored Cubert streams, explicit reconstructions and TIVITA scans.
* Select bounded native blocks while preserving original slots, row order,
  clock validity, wavelength IDs, sensor flags and calibration provenance.
* Provide a synthetic workflow without a camera runtime.
* Reopen checked HDF5 blocks, group registered scans and replay slot queues.
* Inspect a linked spectrum, register spatial landmarks, map clocks and
  propose integer translations for human review.
* Estimate supported ROI trajectories and report censored crossings.
* Reuse checked native slots within a disk budget, reject inconsistent
  metadata and bind motion proposals to the original signal and grid.
* Reproduce a moving synthetic target with an independent spectral pulse.
  Compare fixed-scale frames, band maps and gap-aware regional trajectories.
* Reject mixed sequence and clock identities in event summaries and require
  measured, continuous baseline endpoints.
* Link playback, wavelength, pixel quality and the spectrum in a responsive
  Shiny viewer with day and night themes. Bind seek tickets to their cursor.
* Add a Quickstart and five worked guides with reproducible figures and a
  synchronised replay.
