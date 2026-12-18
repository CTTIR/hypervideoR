.monotone <- function(x) is.numeric(x) && all(is.finite(x)) && all(diff(x) > 0)
.controls <- function(n, holdout, tolerance, minimum, code) {
  check <- .sel(holdout, n)
  .guard(!anyDuplicated(check), code, "Repeated holdout index.")
  .guard(
    length(check) > 0 &&
      n - length(check) >= minimum &&
      is.numeric(tolerance) &&
      length(tolerance) == 1 &&
      is.finite(tolerance) &&
      tolerance >= 0,
    code,
    "Supply enough independent anchors, a holdout and a nonnegative tolerance."
  )
  check
}

hv_register <- function(from, to, holdout, tolerance) {
  .guard(
    is.matrix(from) &&
      is.numeric(from) &&
      is.matrix(to) &&
      is.numeric(to) &&
      ncol(from) == 2L &&
      !anyDuplicated(from, MARGIN = 1L) &&
      !anyDuplicated(to, MARGIN = 1L) &&
      identical(dim(from), dim(to)) &&
      all(is.finite(c(from, to))),
    "geometry",
    "Supply corresponding finite x,y control point matrices."
  )
  j <- .controls(nrow(from), holdout, tolerance, 3L, "geometry")
  design <- cbind(from, 1)
  .guard(
    qr(design[-j, , drop = FALSE])$rank == 3,
    "geometry",
    "Collinear landmarks."
  )
  fit <- qr.solve(design[-j, , drop = FALSE], to[-j, , drop = FALSE])
  transform <- unname(rbind(t(fit), c(0, 0, 1)))
  err <- sqrt(rowSums((design %*% fit - to)^2))
  .guard(
    rcond(transform) > 1e-10 && max(err[j]) <= tolerance,
    "geometry",
    "Ill-conditioned transform or excessive held-out error."
  )
  list(
    matrix = transform,
    inverse = solve(transform),
    residuals = err,
    holdout = j,
    tolerance = tolerance,
    support = from[-j, , drop = FALSE][
      grDevices::chull(from[-j, , drop = FALSE]),
      ,
      drop = FALSE
    ],
    revision = .hash(list(from, to, j, tolerance)),
    verified = TRUE
  )
}

hv_sync <- function(from, to, holdout, tolerance, query = from) {
  .guard(
    .monotone(from) &&
      .monotone(to) &&
      length(from) == length(to) &&
      is.numeric(query) &&
      all(is.finite(query)),
    "time",
    "Ordered clock anchors required."
  )
  j <- .controls(length(from), holdout, tolerance, 2L, "time")
  origin <- from[1]
  design <- cbind(1, from - origin)
  fit <- as.vector(qr.solve(design[-j, , drop = FALSE], to[-j]))
  residuals <- as.vector(design %*% fit) - to
  .guard(
    fit[2] > 0 && max(abs(residuals[j])) <= tolerance,
    "time",
    "Clock drift test failed."
  )
  mapped <- fit[1] + (query - origin) * fit[2]
  mapped[query < min(from) | query > max(from)] <- NA_real_
  list(
    origin = origin,
    offset = fit[1] - origin,
    rate = fit[2],
    residuals = residuals,
    holdout = j,
    range = range(from),
    mapped = mapped,
    revision = .hash(list(from, to, j, tolerance))
  )
}

# Search only complete patches. Keep the runner-up to diagnose ambiguities.
.match_patch <- function(a, b, rows, cols, radius) {
  source <- a[rows, cols, drop = FALSE]
  source <- source - mean(source)
  xx <- sum(source^2)
  if (!is.finite(xx) || xx <= .Machine$double.eps) {
    return(NULL)
  }
  d <- seq.int(-radius, radius)
  grid <- expand.grid(dx = d, dy = d)
  scores <- vapply(
    seq_len(nrow(grid)),
    function(i) {
      r <- rows + grid$dy[i]
      c <- cols + grid$dx[i]
      if (min(r) < 1 || max(r) > nrow(b) || min(c) < 1 || max(c) > ncol(b)) {
        return(-Inf)
      }
      w <- b[r, c, drop = FALSE]
      w <- w - mean(w)
      yy <- sum(w^2)
      if (!is.finite(yy) || yy <= .Machine$double.eps) {
        return(-Inf)
      }
      sum(source * w) / sqrt(xx * yy)
    },
    numeric(1)
  )
  if (sum(is.finite(scores)) < 2) {
    return(NULL)
  }
  i <- which.max(scores)
  list(
    dx = grid$dx[i],
    dy = grid$dy[i],
    score = scores[i],
    margin = scores[i] - max(scores[-i]),
    boundary = max(abs(unlist(grid[i, ]))) >= radius
  )
}
hv_track <- function(
  block,
  rows,
  cols,
  band,
  radius = 5L,
  min_score = .85,
  min_margin = .03,
  policy = c("strict", "exploratory"),
  max_gap = Inf
) {
  policy <- match.arg(policy)
  .gap_limit(max_gap, infinite = TRUE)
  .analysis_scope(block, policy)
  d <- .block_shape(block)
  f <- block$frames
  .guard(
    nrow(f) > 1L && all(diff(f$slot) == 1L) && .monotone(f$time),
    "time",
    "Tracking requires contiguous, ordered, timed slots."
  )
  .guard(
    !is.null(block$geometry$transform),
    "geometry",
    "An affine local grid is required."
  )
  r <- .sel(rows, d[1])
  cx <- .sel(cols, d[2])
  k <- .sel(band, d[3])
  .guard(
    length(k) == 1 &&
      min(length(r), length(cx)) >= 3 &&
      all(diff(r) == 1) &&
      all(diff(cx) == 1) &&
      length(radius) == 1 &&
      .sel(radius, 100L) > 1 &&
      length(min_score) == 1 &&
      min_score >= 0 &&
      min_score <= 1 &&
      length(min_margin) == 1 &&
      min_margin > 0 &&
      min_margin <= 2,
    "geometry",
    "Require a rectangular seed and bounded positive threshold settings."
  )
  seed <- list(rows = r, cols = cx, band = k)
  plane <- function(i) {
    a <- matrix(block$values[, , k, i], d[1], d[2])
    ok <- block$valid[, , k, i]
    if (policy == "exploratory") {
      ok[is.na(ok)] <- TRUE
    }
    a[!is.finite(a) | is.na(ok) | !ok] <- NA_real_
    a
  }
  out <- data.frame(
    slot = f$slot,
    frame_id = f$frame_id,
    time = f$time,
    dx = NA_real_,
    dy = NA_real_,
    score = NA_real_,
    margin = NA_real_,
    reverse_error = NA_real_,
    visibility = "unobserved",
    reason = "needs_reanchor",
    accepted = FALSE
  )
  .guard(f$state[1] == "present", "quality", "Start on a present frame.")
  out[1, c("dx", "dy")] <- 0
  out$visibility[1] <- "seed"
  out$reason[1] <- "manual"
  a <- plane(1L)
  for (i in 2:nrow(f)) {
    if (
      f$segment[i] != f$segment[i - 1] || f$state[i] != "present" ||
        !isFALSE(f$break_before[i]) ||
        !isTRUE(f$clock_id[i] == f$clock_id[i - 1L]) ||
        !isTRUE(f$sequence_id[i] == f$sequence_id[i - 1L])
    ) {
      out$reason[i] <- "gap"
      out$visibility[i] <- "lost"
      break
    }
    if (!.within_gap(f$time[i - 1L], f$time[i], max_gap)) {
      out$reason[i] <- "elapsed_gap"
      out$visibility[i] <- "lost"
      break
    }
    b <- plane(i)
    z <- .match_patch(a, b, r, cx, radius)
    why <- if (is.null(z)) {
      "no_support"
    } else if (z$boundary) {
      "boundary"
    } else if (z$score < min_score) {
      "weak"
    } else if (z$margin < min_margin) {
      "ambiguous"
    } else {
      ""
    }
    if (!is.null(z)) {
      out$score[i] <- z$score
      out$margin[i] <- z$margin
    }
    if (why == "") {
      back <- .match_patch(b, a, r + z$dy, cx + z$dx, radius)
      if (!is.null(back)) {
        out$reverse_error[i] <- sqrt((back$dx + z$dx)^2 + (back$dy + z$dy)^2)
      }
      if (
        is.null(back) ||
          back$boundary ||
          back$margin < min_margin ||
          back$score < min_score ||
          out$reverse_error[i] != 0
      ) {
        why <- "inconsistent"
      }
    }
    out$reason[i] <- why
    if (why != "") {
      out$visibility[i] <- "lost"
      break
    }
    out$visibility[i] <- "proposed"
    out$dx[i] <- out$dx[i - 1] + z$dx
    out$dy[i] <- out$dy[i - 1] + z$dy
    r <- r + z$dy
    cx <- cx + z$dx
    a <- b
  }
  attr(out, "revision") <- .hash(list(
    block$provenance$product,
    rows,
    cols,
    k,
    radius,
    min_score,
    min_margin,
    policy,
    max_gap
  ))
  attr(out, "policy") <- policy
  attr(out, "support") <- block$provenance$support
  attr(out, "support_reason") <- f$support_reason
  attr(out, "source_product") <- block$provenance$product
  attr(out, "source_digest") <- .hash(block)
  attr(out, "seed") <- seed
  attr(out, "motion_digest") <- .motion_hash(out)
  out
}

hv_roi_series <- function(
  block,
  weights,
  band,
  coverage = 1,
  policy = c("strict", "exploratory")
) {
  policy <- match.arg(policy)
  .analysis_scope(block, policy)
  d <- .block_shape(block)
  .roi_series(block, weights, band, coverage, policy, d)
}

.roi_series <- function(block, weights, band, coverage, policy, d) {
  k <- .sel(band, d[3])
  .guard(
    length(k) == 1 &&
      (is.numeric(weights) || is.logical(weights)) &&
      (identical(dim(weights), d[1:2]) ||
         identical(dim(weights), d[c(1, 2, 4)])) &&
      all(is.finite(weights) & weights >= 0 & weights <= 1) &&
      length(coverage) == 1 &&
      is.finite(coverage) &&
      coverage >= 0 &&
      coverage <= 1,
    "geometry",
    "Supply a single band, a coverage limit and native weights in [0,1]."
  )
  f <- block$frames
  stats <- lapply(seq_len(d[4]), function(j) {
    w <- if (length(dim(weights)) == 2L) weights else weights[, , j]
    ok <- block$valid[, , k, j]
    y <- block$values[, , k, j]
    unknown <- sum(is.na(ok) & w > 0)
    if (policy == "exploratory") {
      ok[is.na(ok)] <- TRUE
    }
    keep <- is.finite(y) & w > 0 & !is.na(ok) & ok
    num <- sum(w[keep] * y[keep])
    den <- sum(w[keep])
    frac <- if (sum(w) > 0) den / sum(w) else 0
    valid <- den > 0 && frac >= coverage && f$state[j] == "present"
    data.frame(
      value = if (valid) num / den else NA_real_,
      valid = valid,
      coverage = frac,
      attempted = sum(w > 0),
      included = sum(keep),
      unknown = unknown,
      excluded = sum(w > 0) - sum(keep),
      weight = den,
      weight2 = sum(w[keep]^2),
      weighted_sum = num,
      median = if (valid) stats::median(y[keep]) else NA_real_,
      reason = if (!valid) {
        "insufficient_support"
      } else if (unknown && policy == "exploratory") {
        "exploratory"
      } else if (frac < 1) {
        "partial"
      } else {
        "ok"
      }
    )
  })
  out <- cbind(f, do.call(rbind, stats))
  attr(out, "analysis") <- list(
    product = block$provenance$product,
    unit = block$quantity$unit,
    support = block$provenance$support,
    support_reason = f$support_reason,
    frame_flags = f$frame_flags,
    stored_flags = f$stored_flags,
    band = block$bands[k, , drop = FALSE],
    policy = policy,
    coverage = coverage,
    weight_digest = .hash(weights)
  )
  if (!is.null(block$provenance$calibration)) {
    attr(out, "analysis")$calibration <- block$provenance$calibration
  }
  out
}

hv_events <- function(series, max_gap, threshold = NULL, baseline = NULL) {
  s <- series
  if (.tracked(s)) hv_validate_series(s)
  n <- nrow(s)
  .guard(
    is.data.frame(s) &&
      n >= 2 &&
      is.logical(s$valid) &&
      length(s$valid) == n &&
      length(s$value) == n &&
      length(s$time) == n &&
      is.numeric(s$value) &&
      is.numeric(s$time) &&
      is.numeric(s$slot) &&
      length(s$slot) == n &&
      all(is.finite(s$slot) & s$slot >= 1 & s$slot == floor(s$slot)) &&
      all(diff(s$slot) > 0) &&
      is.numeric(s$segment) &&
      length(s$segment) == n &&
      all(is.finite(s$segment)) &&
      all(diff(s$segment) >= 0) &&
      .monotone(s$time[is.finite(s$time)]) &&
      is.numeric(max_gap) &&
      length(max_gap) == 1 &&
      is.finite(max_gap) &&
      max_gap > 0,
    "time",
    "Order the timed observations and specify a positive gap limit."
  )
  ok <- s$valid %in% TRUE & is.finite(s$value) & is.finite(s$time)
  a <- attr(s, "analysis")
  if (!is.null(s$support_scope) || !is.null(a$support)) {
    .guard(
      identical(a$support, .native_contract()) &&
        identical(s$support_scope, rep("native", n)) &&
        identical(a$unit, "native") &&
        identical(a$support_reason, s$support_reason) &&
        identical(a$frame_flags, s$frame_flags),
      "quality", "Use a single intact native series."
    )
  }
  for (field in c("sequence_id", "clock_id")) {
    if (field %in% names(s)) {
      id <- unique(s[[field]])
      .guard(
        length(id) == 1L && !anyNA(id) && nzchar(trimws(as.character(id))),
        "time",
        "Use one identified sequence and clock per event analysis."
      )
    }
  }
  if ("state" %in% names(s)) ok <- ok & s$state %in% "present"
  y <- s$value
  if (!is.null(baseline)) {
    .guard(
      length(baseline) == 2 && .monotone(baseline),
      "time",
      "Supply baseline interval."
    )
    k <- which(ok & s$time >= baseline[1] & s$time <= baseline[2])
    .guard(length(k) > 0, "quality", "No supported baseline.")
    .guard(
      k[1] == 1L &&
        all(abs(range(s$time[k]) - baseline) <= 1e-10) &&
        all(ok[seq_len(max(k))]) &&
        length(unique(s$segment[k])) == 1L &&
        (!"break_before" %in% names(s) ||
           all(s$break_before[k[-1]] %in% FALSE)) &&
        all(diff(s$slot[k]) == 1) &&
        all(.within_gap(s$time[k[-length(k)]], s$time[k[-1]], max_gap)),
      "time",
      "Baseline must start at the first observation and remain continuous."
    )
    y <- y - mean(y[k])
  }
  dt <- diff(s$time)
  take <- ok[-1] &
    ok[-n] &
    .within_gap(s$time[-n], s$time[-1], max_gap) &
    diff(s$segment) == 0 &
    diff(s$slot) == 1
  take[is.na(take)] <- FALSE
  if ("break_before" %in% names(s)) {
    take <- take & s$break_before[-1] %in% FALSE
  }
  duration <- sum(dt[take])
  area <- if (any(take)) sum((y[-1] + y[-n])[take] * dt[take] / 2) else NA_real_
  status <- "not_requested"
  interval <- c(NA_real_, NA_real_)
  if (!is.null(threshold)) {
    .guard(
      length(threshold) == 1 && is.finite(threshold),
      "profile",
      "Specify one level."
    )
    above <- which(ok & y >= threshold)
    status <- if (!any(ok)) "unsupported" else "right_censored"
    if (length(above)) {
      j <- above[1]
      prev <- which(ok & seq_len(n) < j)
      if (!length(prev)) {
        status <- "left_censored"
        interval[2] <- s$time[j]
      } else {
        k <- max(prev)
        status <- if (j == k + 1 && take[k]) {
          "bracketed"
        } else {
          "interval_censored"
        }
        interval <- s$time[c(k, j)]
      }
    }
  }
  list(
    area = area,
    duration = duration,
    mean = if (duration > 0) area / duration else NA_real_,
    excluded_duration = if (all(is.finite(s$time[c(1, n)]))) {
      s$time[n] - s$time[1] - duration
    } else {
      NA_real_
    },
    supported = take,
    status = status,
    crossing = interval,
    threshold = threshold,
    baseline = baseline,
    analysis = attr(s, "analysis")
  )
}

# Transfer a seed from the block-local grid to native image centres.
# Registration is an explicit human assertion and never follows from score.
hv_proposal <- function(
  block,
  track,
  slot,
  roi,
  layer,
  track_id,
  verified = FALSE
) {
  .block_shape(block)
  j <- match(slot, track$slot)
  .guard(
    length(slot) == 1L &&
      !is.na(j) &&
      track$visibility[j] == "proposed" &&
      identical(attr(track, "source_product"), block$provenance$product) &&
      identical(attr(track, "source_digest"), .hash(block)) &&
      identical(track$frame_id, block$frames$frame_id) &&
      .text(attr(track, "revision")) &&
      .text(track_id) &&
      .text(layer) &&
      !is.null(block$geometry$transform) &&
      identical(attr(track, "motion_digest"), .motion_hash(track)),
    "identity",
    "Supply an intact reviewed track and its originating block."
  )
  frame <- block$frames[j, ]
  transform <- block$geometry$transform %*%
    rbind(c(1, 0, track$dx[j]), c(0, 1, track$dy[j]), c(0, 0, 1))
  id <- .hash(list(frame$frame_id, transform, attr(track, "revision")))
  tx <- list(
    recording_id = chartr("/", ":", frame$sequence_id),
    slot = frame$slot,
    frame_id = chartr("/", ":", frame$frame_id),
    revision = attr(track, "revision"),
    verified = isTRUE(verified),
    matrix = transform
  )
  record <- c(
    tx[c("recording_id", "slot", "frame_id")],
    list(
      id = .hash(list(id, roi, track_id)),
      track_id = track_id,
      parent_id = NA_character_,
      transform_id = id,
      model_id = "integer_translation_v1",
      visibility = "visible",
      roi = roi,
      layer = layer,
      source_frame_key = frame$frame_id,
      source_seed = track$frame_id[1],
      policy = attr(track, "policy"),
      support = block$provenance$support,
      support_reason = frame$support_reason,
      frame_flags = frame$frame_flags,
      stored_flags = frame$stored_flags
    )
  )
  list(records = list(record), transforms = stats::setNames(list(tx), id))
}
.motion_hash <- function(track) {
  .hash(list(
    lapply(track, identity),
    attr(track, "revision"),
    attr(track, "source_product"),
    attr(track, "source_digest"),
    attr(track, "seed"),
    attr(track, "policy")
  ))
}
