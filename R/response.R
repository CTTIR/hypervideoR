# Use the exact same clock, boundary and slot checks as a regional analysis.
.clock_pairs <- function(f, max_gap, baseline = NULL) {
  .guard(
    .monotone(f$time), "time", "Use a finite, strictly increasing clock."
  )
  s <- f[c(
    "slot", "segment", "state", "time", "clock_id", "sequence_id",
    "break_before"
  )]
  s$value <- 0
  s$valid <- TRUE
  hv_events(s, max_gap, baseline = baseline)$supported
}

.tracked <- function(s) {
  !is.null(attr(s, "series_digest")) ||
    !is.null(attr(s, "analysis")$motion) ||
    "motion_state" %in% names(s)
}

hv_validate_series <- function(series, expected = NULL) {
  key <- attr(series, "series_digest")
  attr(series, "series_digest") <- NULL
  a <- attr(series, "analysis")
  .guard(
    is.data.frame(series) && .text(key) && is.list(a$motion) &&
      identical(key, .hash(series)) &&
      (is.null(expected) || identical(a$product, expected)),
    "identity", "Use the intact tracked series for the requested product."
  )
  invisible(TRUE)
}

hv_track_series <- function(
  block, track, weights, band, max_gap, coverage = 1
) {
  d <- .block_shape(block)
  seed <- attr(track, "seed")
  .guard(
    is.data.frame(track) && is.list(seed) &&
      identical(attr(track, "source_digest"), .hash(block)) &&
      identical(attr(track, "motion_digest"), .motion_hash(track)),
    "identity", "Use an intact track from this block."
  )
  policy <- attr(track, "policy")
  .analysis_scope(block, policy)
  k <- .sel(band, d[3])
  idx <- block$bands$native_index
  .guard(
    length(k) == 1 && idx[k] != idx[seed$band] &&
      identical(dim(weights), d[1:2]) &&
      (is.logical(weights) || is.numeric(weights)) &&
      all(is.finite(weights) & weights >= 0 & weights <= 1) &&
      any(weights > 0),
    "geometry", "Use a different native band and a nonempty seed mask."
  )
  cells <- which(weights > 0, arr.ind = TRUE)
  .guard(
    all(cells[, 1] %in% seed$rows) && all(cells[, 2] %in% seed$cols),
    "geometry", "Keep all nonzero weights inside the tracked patch."
  )
  support <- block$valid[seed$rows, seed$cols, seed$band, 1]
  support[is.na(support)] <- policy == "exploratory"
  .guard(
    all(support) &&
      all(is.finite(block$values[seed$rows, seed$cols, seed$band, 1])),
    "quality", "Start on a fully supported structural patch."
  )
  connected <- c(TRUE, .clock_pairs(block$frames, max_gap))
  continuous <- cumprod(connected) == 1L
  use <- continuous & track$visibility %in% c("seed", "proposed")
  w <- array(0, d[c(1, 2, 4)])
  for (j in which(use)) {
    address <- cbind(cells[, 1] + track$dy[j], cells[, 2] + track$dx[j], j)
    w[address] <- weights[cells]
  }
  s <- .roi_series(block, w, k, coverage, policy, d)
  s$motion_state <- track$visibility
  s$motion_state[!continuous] <- "disconnected"
  s$accepted <- FALSE
  s$dx <- ifelse(use, track$dx, NA_real_)
  s$dy <- ifelse(use, track$dy, NA_real_)
  s$reason[!use] <- s$motion_state[!use]
  attr(s, "analysis")$motion <- list(
    status = "proposal", structural_band = block$bands[seed$band, ],
    revision = attr(track, "revision"), digest = attr(track, "motion_digest"),
    max_gap = max_gap, seed = seed
  )
  attr(s, "series_digest") <- .hash(s)
  s
}

hv_response_map <- function(
  block,
  band,
  baseline,
  max_gap,
  coverage = 1,
  policy = c("strict", "exploratory")
) {
  policy <- match.arg(policy)
  .analysis_scope(block, policy)
  d <- .block_shape(block)
  f <- block$frames
  k <- .sel(band, d[3])
  .guard(
    length(k) == 1L && length(coverage) == 1L && is.numeric(coverage) &&
      is.finite(coverage) && coverage >= 0 && coverage <= 1,
    "geometry", "Select one band and a time coverage in [0,1]."
  )
  .guard(
    length(baseline) == 2L && .monotone(baseline) &&
      baseline[2] < f$time[d[4]],
    "time", "Reserve an initial baseline followed by a response window."
  )
  pairs <- .clock_pairs(f, max_gap, baseline)
  last <- max(which(f$time <= baseline[2]))
  dt <- diff(f$time)
  span <- f$time[d[4]] - f$time[last]
  .guard(is.finite(span) && span > 0, "time", "Invalid response duration.")
  # Retain two observations at a time. No spatial or temporal interpolation.
  reference <- area <- duration <- unknown <- matrix(0, d[1], d[2])
  peak <- peak_time <- matrix(NA_real_, d[1], d[2])
  for (i in seq_len(d[4])) {
    valid <- matrix(block$valid[, , k, i], d[1], d[2])
    unknown <- unknown + is.na(valid)
    valid[is.na(valid)] <- policy == "exploratory"
    y <- matrix(block$values[, , k, i], d[1], d[2])
    y[!valid | !is.finite(y) | f$state[i] != "present"] <- NA_real_
    if (i <= last) reference <- reference + y / last
    if (i >= last) {
      y <- y - reference
      if (i > last && pairs[i - 1L]) {
        take <- is.finite(previous) & is.finite(y)
        delta <- dt[i - 1L]
        duration[take] <- duration[take] + delta
        area[take] <- area[take] + (previous[take] / 2 + y[take] / 2) * delta
        # Both endpoints of qualifying intervals count, earliest tie wins.
        hit <- take & (is.na(peak) | previous > peak)
        peak[hit] <- previous[hit]
        peak_time[hit] <- f$time[i - 1L]
        hit <- take & (is.na(peak) | y > peak)
        peak[hit] <- y[hit]
        peak_time[hit] <- f$time[i]
      }
      previous <- y
    }
  }
  fraction <- duration / span
  tolerance <- d[4] * .Machine$double.eps
  fraction[abs(1 - fraction) <= tolerance] <- 1
  ok <- duration > 0 & fraction >= coverage & is.finite(area) &
    is.finite(area / duration)
  area[!ok] <- peak[!ok] <- peak_time[!ok] <- NA_real_
  out <- list(
    baseline = reference, area = area, duration = duration,
    mean = area / duration, coverage = fraction, valid = ok, unknown = unknown,
    peak = peak, peak_time = peak_time, frames = f, geometry = block$geometry,
    analysis = list(
      product = block$provenance$product, band = block$bands[k, , drop = FALSE],
      unit = block$quantity$unit, quantity = block$quantity,
      support = block$provenance$support,
      calibration = block$provenance$calibration,
      policy = policy, coverage = coverage, max_gap = max_gap,
      baseline = baseline, span = span, grid = "fixed"
    )
  )
  class(out) <- "hv_response_map"
  out$digest <- .hash(out)
  out
}

hv_validate_response <- function(map, expected = NULL) {
  .guard(
    inherits(map, "hv_response_map") && is.list(map),
    "identity", "Expected an hv_response_map."
  )
  key <- map$digest
  map$digest <- NULL
  .guard(
    identical(key, .hash(map)) &&
      (is.null(expected) || identical(map$analysis$product, expected)),
    "identity", "Changed response map or unexpected source product."
  )
  invisible(TRUE)
}
