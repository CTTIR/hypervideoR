# Account for roundoff in subtracting two elapsed times near a limit.
# Cap the allowance even if the source seconds have a very large offset.
.within_gap <- function(a, b, max_gap) {
  dt <- b - a
  tol <- pmin(
    4 * .Machine$double.eps * pmax(abs(a), abs(b)),
    max_gap * 1e-10
  )
  is.finite(dt) & dt > 0 & dt - max_gap <= tol
}

.gap_limit <- function(x, infinite = FALSE) {
  .guard(
    is.numeric(x) && is.null(dim(x)) && length(x) == 1L &&
      (infinite || is.finite(x)) && x > 0,
    "time", "Use a positive gap limit in seconds."
  )
}

# The sequence ledger is distinct from pixel, band and calibration support.
.frame_status <- function(f) {
  qualified <- f$frame_flags %in% 0
  flagged <- !is.na(f$frame_flags) & !qualified
  if (!is.null(f$stored_flags)) {
    qualified <- qualified & f$stored_flags %in% 0
    flagged <- flagged | (!is.na(f$stored_flags) & f$stored_flags != 0)
  }
  ifelse(qualified, "clear", ifelse(flagged, "flagged", "unknown"))
}

.run_starts <- function(f, keep, max_gap) {
  n <- nrow(f)
  delta <- diff(f$time)
  reason <- rep("continuous", n - 1L)
  reason[!.within_gap(f$time[-n], f$time[-1], max_gap)] <- "elapsed_gap"
  cut <- f$break_before[-1] | diff(f$segment) != 0
  reason[cut] <- "boundary"
  reason[which(delta < 0)] <- "reversed"
  reason[which(delta == 0)] <- "duplicate"
  reason[f$clock_id[-1] != f$clock_id[-n]] <- "clock_change"
  reason[diff(f$slot) != 1L] <- "slot_gap"
  reason[!keep[-n]] <- "restart"
  c("start", reason)
}

hv_time_runs <- function(
  x, max_gap, min_frames = 2L, flags = c("clear", "retain")
) {
  flags <- match.arg(flags)
  .gap_limit(max_gap)
  .guard(
    is.numeric(min_frames) && is.null(dim(min_frames)) &&
      length(min_frames) == 1L && is.finite(min_frames) &&
      min_frames >= 2 && min_frames == floor(min_frames),
    "time", "Require at least two observations per candidate run."
  )
  if (inherits(x, "hv_block")) {
    hv_validate_block(x)
    f <- x$frames
    source <- x$provenance$product
    backend <- x$provenance$backend
  } else {
    hv_validate(x)
    f <- hv_frame_index(x)
    source <- .src(x)$interpretation
    backend <- .src(x)$backend
  }
  keys <- c("slot", "frame_id", "state", "sequence_id", "clock_id", "time",
            "segment", "break_before", "frame_flags")
  .guard(
    all(keys %in% names(f)) && !anyDuplicated(names(f)) &&
      is.numeric(f$slot) && all(is.finite(f$slot) & f$slot >= 1) &&
      all(f$slot == floor(f$slot)) && all(diff(f$slot) > 0) &&
      is.numeric(f$time) && is.numeric(f$segment) &&
      all(is.finite(f$segment)) && all(diff(f$segment) >= 0) &&
      is.logical(f$break_before) && !anyNA(f$break_before) &&
      !anyNA(f$state) && !anyNA(f$frame_id) && !anyDuplicated(f$frame_id) &&
      .text(unique(f$sequence_id)) && is.character(f$clock_id) &&
      !anyNA(f$clock_id) && all(nzchar(trimws(f$clock_id))),
    "time", "Require one identified sequence with increasing physical slots."
  )
  word <- function(z) {
    if (!is.null(dim(z)) || length(z) != nrow(f)) return(FALSE)
    if (is.logical(z)) return(all(is.na(z)))
    is.numeric(z) && all(is.na(z) | (is.finite(z) & z >= 0 & z == floor(z)))
  }
  .guard(
    word(f$frame_flags) &&
      ((is.null(f$stored_flags) && !identical(backend, "cuvis")) ||
         word(f$stored_flags)),
    "quality", "Require one original and processed frame word where applicable."
  )
  status <- .frame_status(f)
  keep <- f$state == "present" & is.finite(f$time) &
    (flags == "retain" | status == "clear")
  reason <- .run_starts(f, keep, max_gap)
  reason[!keep] <- status[!keep]
  reason[!is.finite(f$time)] <- "untimed"
  absent <- f$state != "present"
  reason[absent] <- f$state[absent]
  begin <- keep & reason != "continuous"
  run <- cumsum(begin)
  run[!keep] <- NA_integer_
  first <- which(begin)
  last <- which(keep & c(reason[-1] != "continuous", TRUE))
  frames <- last - first + 1L
  counts <- function(key) tabulate(run[status == key], length(first))
  runs <- data.frame(
    run = run[first], clock_id = f$clock_id[first],
    first_slot = f$slot[first], last_slot = f$slot[last], frames = frames,
    start = f$time[first], end = f$time[last],
    duration = f$time[last] - f$time[first],
    flagged = counts("flagged"), unknown = counts("unknown"),
    candidate = frames >= min_frames
  )
  slots <- f
  slots$frame_status <- status
  slots$reason <- reason
  slots$run <- run
  list(
    runs = runs, slots = slots, source = source,
    max_gap = max_gap, min_frames = min_frames, flags = flags,
    revision = .hash(list(source, f, max_gap, min_frames, flags))
  )
}
