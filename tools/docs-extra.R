chapters$storage <- c("hv_write_block","hv_load_block","hv_scan_series")
param <- c(param,block="A bounded hv_block produced by hv_read_block.",
  path="A local HDF5 filename. Choose a new generation for each write.",
  chunk="Four extents in row, column, band, slot order.",
  expected="Optional required product digest from the original block.",
  scans="List of single-observation sources in acquisition order.",
  group="Verified group identity.",registration="Evidence identifier for already registered native grids.",
  exposure="Documented exposure policy for scan timing.")
description["storage"] <- "Persist a bounded tile or assemble verified same-grid repeats. HDF5 datasets use slot, band, row, column order in Python. Reconstructed Cubert windows with an original plane also carry stored_quality. Joint support requires both original and reconstructed quality. A quality word of -1 indicates unavailable data. Logical masks use 0 for false, 1 for true and 2 for unknown. Use only trusted local files. Checksums guard against corruption. The JSON record carries precision-preserving tick strings and geometry. Exposure declarations never create a line clock."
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
description["playback"] <- "Seek by original frame key or one-based slot, suppress stale results and show diagnostic native bands, flag overlays, and a linked pixel spectrum. Only eligible pixel values are joined across adjacent bands. Magenta and grey points show excluded and unresolved values. Viewer controls use measured frame intervals and pause at discontinuities. Use the left and right arrow keys to step and space to play or pause outside input controls. Actual playback can be slower than acquisition. Keep the reader open for the life of the application."
value["registration"] <- "A fitted mapping with residuals, a slot table of proposed displacements or a pair of records and transforms for hyperannotatR."
value["trajectories"] <- "A per-frame table with weighted summaries and support or a list of duration, area, mean, crossing evidence and censoring status."
value["playback"] <- "A process-local cursor, selected hv_block, invisible request ticket or Shiny application."
chapters$cache <- "hv_cache_walk"
param <- c(param,directory="Existing trusted private directory for disposable data.",
  disk_bytes="Maximum bytes of committed blocks after a successful operation. Allow extra room for one staged block.")
description["cache"] <- "Read one slot at a time, retaining verified HDF5 chunks in the dedicated hypervideoR-v1 subdirectory. Evict older committed files first. The reader budget bounds the selection and HDF5 checks. The callback still receives every requested slot after resumption. Use idempotent outputs. Reconstructed sources with unresolved references refuse caching. A stale lock requires manual inspection after the writer exits. A failed operation can leave extra staged bytes. Use local storage and one writer per directory."
value["cache"] <- "A receipt with original slot, cache key, reuse flag and committed bytes up to cancellation."

param["slot"] <- "One original one-based slot. For hv_seek an exact original frame key is also supported."

examples <- list(
  index = c(
    "x <- hv_source(array(1:24, c(2, 3, 1, 4)), ticks = c(0, 71, 143, 214))",
    "hv_frame_index(x)[c('slot', 'time', 'state')]",
    "hv_segments(x)"
  ),
  access = c(
    "x <- hv_source(array(1:24, c(2, 3, 1, 4)))",
    "h <- hv_open(x)",
    "b <- hv_read_block(h, slots = c(4, 1), cols = 1)",
    "hv_close(h)",
    "b$frames$slot",
    "b$values"
  ),
  storage = c(
    "h <- hv_open(hv_source(array(1:24, c(2, 3, 1, 4))))",
    "b <- hv_read_block(h, slots = c(1, 3))",
    "hv_close(h)",
    "if (requireNamespace('rhdf5', quietly = TRUE)) {",
    "  path <- tempfile(fileext = '.h5')",
    "  hv_write_block(b, path)",
    "  copy <- hv_load_block(path, expected = b$provenance$product)",
    "  print(identical(copy$valid, b$valid))",
    "  unlink(path)",
    "}"
  ),
  registration = c(
    "points <- rbind(c(0, 0), c(5, 0), c(0, 6), c(2, 3))",
    "target <- sweep(points, 2, c(2, -1), '+')",
    "hv_register(points, target, holdout = 4, tolerance = .1)$matrix",
    "clock <- hv_sync(0:4, 0:4 + .05, holdout = 3, tolerance = .001,",
    "                 query = c(1, 2.5, 9))",
    "clock$mapped"
  ),
  trajectories = c(
    "h <- hv_open(hv_example(gap = TRUE))",
    "b <- hv_read_block(h, rows = 28:36, cols = 36:44, bands = 7)",
    "hv_close(h)",
    "s <- hv_roi_series(b, matrix(1, 9, 9), band = 1)",
    "event <- hv_events(s, max_gap = .25, threshold = 400)",
    "event[c('crossing', 'duration', 'excluded_duration')]"
  ),
  playback = c(
    "h <- hv_open(hv_example())",
    "p <- hv_playhead(h)",
    "ticket <- hv_seek(p, 9)",
    "hv_view(p, ticket, rows = 32, cols = 40, bands = 7)$values",
    "if (interactive() && hv_capabilities()$linked[5]) {",
    "  shiny::runApp(hv_viewer(h, c(0, 700), band = 7, max_gap = .25))",
    "}",
    "hv_close(h)"
  ),
  cache = c(
    "if (requireNamespace('rhdf5', quietly = TRUE)) {",
    "  path <- tempfile()",
    "  dir.create(path)",
    "  h <- hv_open(hv_source(array(1:24, c(2, 3, 1, 4))))",
    "  receipt <- hv_cache_walk(h, path, function(b) TRUE, slots = c(3, 1, 3))",
    "  hv_close(h)",
    "  print(receipt[c('slot', 'hit')])",
    "  unlink(path, recursive = TRUE)",
    "}"
  )
)
