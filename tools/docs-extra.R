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
chapters$continuity <- "hv_time_runs"
param["min_frames"] <- "Minimum observations in a candidate run, at least two."
param["flags"] <- "By default require clear frame words. Use 'retain' for timing diagnostics including warnings and unknown frame quality."
description["continuity"] <- paste(
  "Plan contiguous selections before reading spectral windows. Supply an indexed",
  "sequence, an open reader or an ordered block. Keep only present, timed slots.",
  "Require zero frame flags including the original word when stored separately.",
  "Set flags to 'retain' to inspect the capture clock regardless of frame warnings.",
  "Start a new run at a slot discontinuity, a clock change, a duplicate or reversed",
  "time, a segment boundary or an interval longer than max_gap. Equality counts",
  "as continuous. For subtraction roundoff the allowance is four machine epsilons",
  "times the larger absolute endpoint, capped at one ten-billionth of max_gap.",
  "Each candidate still requires independent checks of pixel and band support,",
  "quantity, spatial correspondence and study design. For recorded Cubert",
  "sessions, inspect the intended reconstruction before interpreting its flags."
)
value["continuity"] <- paste(
  "A list with runs, slots, source, settings and a revision digest. The runs table",
  "includes short runs, even isolated observations. Use first_slot and last_slot",
  "as inclusive original slot bounds. Duration in seconds spans the first and last",
  "capture. Candidate means sufficient length under the requested screen.",
  "The slots ledger retains every frame key and records the frame_status,",
  "reason for starting or continuing a run or excluding a slot, and run number",
  "(missing for excluded slots). The source is the sequence interpretation or",
  "block product digest. No samples are read from disk, interpolated or calibrated."
)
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
description["registration"] <- "Fit an affine map or monotone clock calibration with independent holdout controls. The conservative integer translation tracker requires continuous observations. Give max_gap in seconds to stop before comparing patches across a long interval. The default Inf imposes no extra elapsed limit. Missing observations, clock resets and acquisition boundaries always break a track. Flat, ambiguous, unsupported, boundary or inconsistent matches stop propagation. Use a new seed after loss. Treat every match as a proposal. Proposal identifiers replace slash delimiters with colons for transport and retain the original source frame key. Review the transform before calling the annotation importer. Do not equate image matching with sensor calibration."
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
  continuity = c(
    "x <- hv_example(gap = TRUE)",
    "screen <- hv_time_runs(x, max_gap = .25, min_frames = 4)",
    "screen$runs",
    "screen$slots[8:10, c('slot', 'time', 'reason', 'run')]"
  ),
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
chapters$response <- c("hv_track_series", "hv_validate_series",
                       "hv_response_map", "hv_validate_response")
param["coverage"] <- "Minimum requested area fraction for regions or elapsed response time fraction for maps."
param["series"] <- "Chronological regional summary. hv_validate_series requires an intact hv_track_series result."
param["baseline"] <- "Inclusive initial time interval in seconds with observed endpoints. Its sample mean is subtracted. Required for maps and optional for hv_events."
param["weights"] <- "Native fractional coverage matrix. hv_roi_series also accepts one such matrix per slot in a 3D array."
param["track"] <- "An unchanged tracking result. Recompute tracks made before seed binding."
param["map"] <- "Intact hv_response_map result."
description["response"] <- paste(
  "Translate a nonempty seed mask inside a structural patch using proposed integer offsets.",
  "Choose an independent outcome band. A distinct native index alone cannot establish independence.",
  "The series inherits the tracking policy. A lost match or a clock gap stops propagation until a new seed is supplied.",
  "Offsets are hypotheses requiring independent review. No observations are automatically accepted.",
  "Maps instead measure fixed positions on the selected grid. Require one ordered clock and a complete initial",
  "baseline at each location. Starting at the final baseline sample, integrate change from the sample mean",
  "using only adjacent supported trapezoids with no segment, slot or time gap. The denominator for coverage",
  "is the full elapsed span from the last baseline sample to the final slot.",
  "Unknown samples count only with explicit exploratory policy. Conditional native support never allows that policy.",
  "No spatial registration, calibration, uncertainty propagation or physiological interpretation is implied.",
  "Integrity checks detect accidental changes but cannot authenticate a source."
)
value["response"] <- paste(
  "A regional time series with proposed offsets, motion state, support and analysis metadata,",
  "invisible TRUE after successful validation, or a fixed-grid map of matrices.",
  "Map fields include baseline, signed area in input units times seconds, duration in seconds,",
  "time-weighted mean change, largest signed change and earliest observed peak_time in source seconds.",
  "Only endpoints of qualifying intervals can be peaks. With no supported interval or insufficient coverage,",
  "response estimates are missing. Duration, coverage, valid and unknown counts remain available.",
  "Analysis metadata, frames and geometry accompany the matrices."
)
examples$response <- c(
  "h <- hv_open(hv_example())",
  "b <- tryCatch(hv_read_block(h, bands = c(1, 7)), finally = hv_close(h))",
  "track <- hv_track(b, 25:39, 25:39, 1, radius = 3)",
  "w <- matrix(0, 64, 96)",
  "w[28:36, 28:36] <- 1",
  "s <- hv_track_series(b, track, w, 2, max_gap = .25)",
  "hv_validate_series(s, b$provenance$product)",
  "hv_events(s, .25)$duration",
  "m <- hv_response_map(b, 2, b$frames$time[c(1, 3)], max_gap = .25)",
  "hv_validate_response(m, b$provenance$product)",
  "m$peak_time[32, 40]"
)
