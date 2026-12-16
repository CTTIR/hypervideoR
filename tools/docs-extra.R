chapters$storage <- c("hv_write_block","hv_load_block","hv_scan_series")
param <- c(param,block="A bounded hv_block produced by hv_read_block.",
  path="A local HDF5 filename. Choose a new generation for each write.",
  chunk="Four extents in row, column, band, slot order.",
  expected="Optional required product digest from the original block.",
  scans="List of single-observation sources in acquisition order.",
  group="Verified group identity.",registration="Evidence identifier for already registered native grids.",
  exposure="Documented exposure policy for scan timing.")
description["storage"] <- "Persist a bounded tile or assemble verified same-grid repeats. HDF5 datasets use slot, band, row, column order in Python. A quality word of -1 indicates unavailable data. Logical masks use 0 for false, 1 for true and 2 for unknown. Use only trusted local files. Checksums guard against corruption. The JSON record carries precision-preserving tick strings and geometry. Exposure declarations never create a line clock."
value["storage"] <- "An invisible path, a checked spectral block, or an indexed registered scan series."
chapters$registration <- c("hv_register","hv_sync","hv_track","hv_proposal")
chapters$trajectories <- c("hv_roi_series","hv_events")
chapters$playback <- c("hv_playhead","hv_view","hv_seek","hv_viewer")
param <- c(param, from="Finite source landmarks (a two-column matrix) or ordered clock anchors.",
  to="Corresponding spatial targets or observations of the second clock.",
  holdout="Independent one-based anchor indices reserved for diagnostics.",
  tolerance="Maximum allowed held-out error in target units.",
  query="Source clock times to map. Values outside observed support return NA.",
  band="One measured band position. Use an endpoint-independent structural feature for tracking.",
  radius="Integer search radius in pixels. An optimum on its boundary is rejected.",
  min_score="Minimum patch correlation.",min_margin="Minimum separation from the runner-up.",
  track="An unchanged tracking result.",roi="An annotation ROI expressed in the block-local seed grid.",
  layer="Annotation layer.",track_id="Pseudonymous trajectory key.",
  verified="TRUE only after independent verification of the coordinate mapping.",
  weights="Native fractional coverage matrix or one such matrix per slot in a 3D array.",
  coverage="Minimum admissible fraction of requested area.",series="Chronological output of hv_roi_series.",
  max_gap="Maximum interval in seconds for continuous integration or replay.",
  threshold="Optional rising crossing level. No interpolation is assumed.",
  baseline="Optional inclusive initial time interval in seconds. Use observed endpoints starting at the first observation with full support. Its sample mean is subtracted.",
  p="A playhead tied to an open reader.",ticket="Revision returned by hv_seek, or NULL for current.",
  limits="Two fixed native display limits. Values outside are clipped only for presentation.")
description["registration"] <- "Fit an affine map or monotone clock calibration with independent holdout controls. The conservative integer translation tracker requires continuous observations. Flat, ambiguous, unsupported, boundary or inconsistent matches stop propagation. Use a new seed after loss. Treat every match as a proposal. Proposal identifiers replace slash delimiters with colons for transport and retain the original source frame key. Review the transform before calling the annotation importer. Do not equate image matching with sensor calibration."
description["trajectories"] <- "Weight signal values by visible area. The median describes included pixel values without fractional weighting. Event summaries require one sequence and clock when those identifiers are available. Strict summaries exclude unknown support. Explicit exploratory summaries retain finite unknowns with counts. A trapezoid contributes only within an ordered, contiguous and qualified interval. Report excluded duration, crossing brackets, unresolved endpoints and support alongside every estimate."
description["playback"] <- "Seek by original frame key or one-based slot, suppress stale results and show diagnostic native bands, flag overlays, and a linked pixel spectrum. Viewer controls use measured frame intervals and pause at discontinuities. Use the left and right arrow keys to step and space to play or pause outside input controls. Actual playback can be slower than acquisition. Keep the reader open for the life of the application."
value["registration"] <- "A fitted mapping with residuals, a slot table of proposed displacements or a pair of records and transforms for hyperannotatR."
value["trajectories"] <- "A per-frame table with weighted summaries and support or a list of duration, area, mean, crossing evidence and censoring status."
value["playback"] <- "A process-local cursor, selected hv_block, invisible request ticket or Shiny application."
chapters$cache <- "hv_cache_walk"
param <- c(param,directory="Existing trusted private directory for disposable data.",
  disk_bytes="Maximum bytes of committed blocks after a successful operation. Allow extra room for one staged block.")
description["cache"] <- "Read one slot at a time, retaining verified HDF5 chunks in the dedicated hypervideoR-v1 subdirectory. Evict older committed files first. The reader budget bounds the selection and HDF5 checks. The callback still receives every requested slot after resumption. Use idempotent outputs. Reconstructed sources with unresolved references refuse caching. A stale lock requires manual inspection after the writer exits. A failed operation can leave extra staged bytes. Use local storage and one writer per directory."
value["cache"] <- "A receipt with original slot, cache key, reuse flag and committed bytes up to cancellation."

param["slot"] <- "One original one-based slot. For hv_seek an exact original frame key is also supported."
