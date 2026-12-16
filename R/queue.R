# Discrete-event replay. Only slot numbers are queued. Payloads are read
# synchronously when one simulated service completes and discarded immediately.
.queue_delivery <- function(x, slot, fault, callback, ...) {
  if (fault %in% c("read_error", "write_error", "callback_error")) {
    return(list(reason = fault, bytes = 0))
  }
  if (is.null(callback)) {
    return(list(reason = "served", bytes = 0))
  }
  .src(x)
  block <- tryCatch(
    hv_read_block(x, slots = slot, ...),
    hv_closed = function(e) base::stop(e),
    error = function(e) NULL
  )
  if (is.null(block)) {
    return(list(reason = "read_error", bytes = 0))
  }
  bytes <- as.numeric(utils::object.size(block))
  result <- tryCatch(
    if (identical(callback(block), FALSE)) "declined" else "served",
    error = function(e) "callback_error"
  )
  list(reason = result, bytes = bytes)
}

.queue_quantiles <- function(x) {
  finite <- x[is.finite(x)]
  value <- if (length(finite)) {
    as.numeric(stats::quantile(
      finite,
      c(.5, .95, .99),
      names = FALSE,
      type = 7
    ))
  } else {
    rep(NA_real_, 3)
  }
  names(value) <- c("p50", "p95", "p99")
  value
}

# One producer, one non-preemptible consumer, and a bounded waiting room.
# Only explicit worker shutdown events interrupt work already in progress.
hv_replay_queue <- function(
  x,
  arrival = NULL,
  service = 0,
  capacity = 2L,
  policy = c("reject_new", "drop_oldest", "block", "latest"),
  faults = NULL,
  telemetry = NULL,
  # Match the named callback argument used by base R.
  FUN = NULL,  # nolint: object_name_linter.
  drain = TRUE,
  ...
) {
  hv_validate(x)
  source <- .src(x)
  frames <- source$frames
  n <- nrow(frames)
  policy <- match.arg(policy)
  .guard(
    is.numeric(capacity) &&
      length(capacity) == 1L &&
      is.finite(capacity) &&
      capacity >= 1 &&
      capacity <= .Machine$integer.max &&
      capacity == floor(capacity),
    "queue",
    "Capacity must be a positive whole number."
  )
  .guard(
    is.logical(drain) && length(drain) == 1 && !is.na(drain),
    "queue",
    "Supply one logical drain flag."
  )
  .guard(
    is.null(FUN) || (is.function(FUN) && inherits(x, "hv_reader")),
    "queue",
    "Block callbacks require an open reader and a function."
  )
  if (is.null(arrival)) {
    arrival <- seq_len(n) - 1
  }
  .guard(
    is.numeric(arrival) &&
      length(arrival) == n &&
      all(is.finite(arrival) & arrival >= 0) &&
      all(diff(arrival) >= 0),
    "queue",
    "Use nondecreasing nonnegative simulated arrival seconds."
  )
  .guard(
    is.numeric(service) &&
      length(service) %in% c(1L, n) &&
      all(is.finite(service) & service >= 0) &&
      is.finite(max(arrival) + n * max(service)),
    "queue",
    "Supply finite nonnegative service seconds per slot or one scalar."
  )
  service <- rep_len(service, n)
  if (is.null(faults)) {
    faults <- rep("none", n)
  }
  allowed <- c(
    "none",
    "cancel",
    "restart",
    "disconnect",
    "reconnect",
    "heartbeat_lost",
    "device_reset",
    "host_reset",
    "read_error",
    "write_error",
    "callback_error",
    "unpublished",
    "transport_loss"
  )
  .guard(
    is.character(faults) && length(faults) == n && all(faults %in% allowed),
    "queue",
    "Supply one supported fault marker per physical slot."
  )
  fields <- c("readout", "sync_residual", "temperature")
  .guard(
    is.null(telemetry) ||
      (is.data.frame(telemetry) &&
         nrow(telemetry) == n &&
         !anyDuplicated(names(telemetry)) &&
         all(names(telemetry) %in% fields)),
    "queue",
    "Telemetry must have one row per slot and supported columns."
  )
  sensors <- list()
  for (field in fields) {
    v <- telemetry[[field]]
    if (is.null(v)) {
      v <- rep(NA_real_, n)
    }
    .guard(
      is.numeric(v) &&
        all(is.na(v) | is.finite(v)) &&
        (field != "readout" || all(is.na(v) | v >= 0)),
      "queue",
      "Invalid telemetry value."
    )
    sensors[[field]] <- v
  }

  status <- rep("pending", n)
  reason <- rep("queued", n)
  start <- complete <- rep(NA_real_, n)
  wait_depth <- segment <- integer(n)
  blocked <- numeric(n)
  heartbeat <- logical(n)
  running <- 0L
  waiting <- integer()
  worker <- "online"
  now <- 0
  peak <- 0
  epoch <- 0L

  for (i in seq_len(n + 1L)) {
    final <- i > n
    if (!final) {
      now <- max(now, arrival[i])
    }
    if (final && drain) {
      now <- Inf
    }
    # Complete ties before admitting a new arrival. Blocking back-pressure
    # advances virtual time to the next completion, never the source clock.
    while (running != 0L) {
      end <- start[running] + service[running]
      if (end > now) {
        if (
          final ||
            policy != "block" ||
            length(waiting) < capacity ||
            worker != "online" ||
            frames$state[i] != "present" ||
            !faults[i] %in%
              c("none", "read_error", "write_error", "callback_error")
        ) {
          break
        }
        now <- end
      }
      result <- .queue_delivery(x, running, faults[running], FUN, ...)
      peak <- max(peak, result$bytes)
      complete[running] <- end
      reason[running] <- result$reason
      status[running] <- if (result$reason == "served") {
        "delivered"
      } else {
        "rejected"
      }
      running <- 0L
      if (length(waiting)) {
        running <- waiting[1L]
        waiting <- waiting[-1L]
        start[running] <- end
        reason[running] <- "running"
      }
    }
    if (final) {
      break
    }
    fault <- faults[i]
    if (
      i == 1L ||
        frames$break_before[i] ||
        fault %in%
          c(
            "host_reset",
            "device_reset",
            "restart",
            "reconnect",
            "disconnect",
            "cancel",
            "heartbeat_lost"
          )
    ) {
      epoch <- epoch + 1L
    }
    segment[i] <- epoch
    blocked[i] <- now - arrival[i]
    if (
      fault %in%
        c("disconnect", "cancel", "heartbeat_lost", "restart", "reconnect")
    ) {
      interrupted <- c(if (running != 0L) running, waiting)
      status[interrupted] <- "rejected"
      reason[interrupted] <- "interrupted"
      running <- 0L
      waiting <- integer()
      worker <- switch(
        fault,
        cancel = "cancelled",
        restart = "online",
        reconnect = if (worker == "cancelled") "cancelled" else "online",
        if (worker == "cancelled") "cancelled" else "offline"
      )
    }
    heartbeat[i] <- worker == "online"
    wait_depth[i] <- length(waiting)
    if (worker != "online") {
      status[i] <- if (worker == "cancelled") "rejected" else "unknown"
      reason[i] <- worker
      next
    }
    if (fault == "unpublished") {
      reason[i] <- "unpublished"
      next
    }
    if (frames$state[i] != "present" || fault == "transport_loss") {
      status[i] <- "unknown"
      reason[i] <- if (fault == "transport_loss") fault else frames$state[i]
      next
    }
    if (running == 0L) {
      running <- i
      start[i] <- now
      reason[i] <- "running"
    } else {
      if (policy == "latest" && length(waiting)) {
        status[waiting] <- "rejected"
        reason[waiting] <- "superseded"
        waiting <- integer()
      }
      if (length(waiting) >= capacity) {
        if (policy == "drop_oldest") {
          status[waiting[1]] <- "rejected"
          reason[waiting[1]] <- "evicted"
          waiting <- waiting[-1L]
        } else {
          status[i] <- "rejected"
          reason[i] <- "overload"
          next
        }
      }
      waiting <- c(waiting, i)
    }
    wait_depth[i] <- length(waiting)
  }

  delivered <- status == "delivered"
  lag <- complete - arrival
  lag[!delivered] <- NA_real_
  jitter <- abs(diff(lag))
  jitter[diff(segment) != 0L] <- NA_real_
  temp <- sensors$temperature
  drift <- rep(NA_real_, n)
  for (ind in split(seq_len(n), segment)) {
    measured <- ind[!is.na(temp[ind])]
    if (length(measured) > 1) {
      drift[measured] <- temp[measured] - temp[measured[1]]
    }
  }
  levels <- c("delivered", "rejected", "pending", "unknown")
  counts <- tabulate(match(status, levels), nbins = length(levels))
  names(counts) <- levels
  .guard(
    sum(counts) == n && max(wait_depth) <= capacity,
    "queue",
    "Queue accounting failed."
  )
  slots <- data.frame(
    slot = frames$slot,
    frame_id = frames$frame_id,
    source_state = frames$state,
    segment = segment,
    arrival = arrival,
    service = service,
    start = start,
    complete = complete,
    blocked = blocked,
    waiting = wait_depth,
    heartbeat = heartbeat,
    fault = faults,
    status = status,
    reason = reason,
    lag = lag,
    readout = sensors$readout,
    sync_residual = sensors$sync_residual,
    temperature = temp,
    temperature_delta = drift
  )
  list(
    mode = "simulation",
    interpretation = source$interpretation,
    settings = list(
      policy = policy,
      capacity = as.integer(capacity),
      drain = drain,
      payload = if (is.null(FUN)) "schedule_only" else "reader_callback"
    ),
    slots = slots,
    counts = counts,
    peak_waiting = max(wait_depth),
    peak_block_bytes = peak,
    latency = list(
      delivery = .queue_quantiles(lag),
      jitter = .queue_quantiles(jitter),
      readout = .queue_quantiles(sensors$readout),
      absolute_sync_residual = .queue_quantiles(abs(sensors$sync_residual))
    ),
    hardware = list(
      status = "BLOCKED",
      qualified = FALSE,
      missing = c(
        "authorized_device",
        "isolated_producer",
        "independent_clock",
        "measured_delivery",
        "extended_thermal_run",
        "host_sleep_test",
        "measured_peak_rss",
        "hardware_reconnect"
      )
    )
  )
}
