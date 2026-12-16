# Records carry no live native pointers. A resolver is required on rebind.
.guard <- function(ok, code, message) {
  if (!isTRUE(ok)) {
    cli::cli_abort(
      "{message}",
      class = c(paste0("hv_", code), "hv_error"),
      call = NULL
    )
  }
}
.hash <- function(x) digest::digest(x, algo = "sha256", serializeVersion = 2L)
.file_hash <- function(path) digest::digest(path, algo = "sha256", file = TRUE)
.text <- function(x) {
  is.character(x) && length(x) == 1L && !is.na(x) && nzchar(x)
}
.sel <- function(x, n) {
  if (is.null(x)) {
    return(seq_len(n))
  }
  .guard(
    is.numeric(x) &&
      !is.object(x) &&
      !length(dim(x)) &&
      length(x) &&
      all(is.finite(x) & x >= 1 & x <= n & x == floor(x)),
    "bounds",
    "Expected one-based integer positions within the axis."
  )
  as.integer(x)
}
.budget <- function(limit) {
  .guard(
    is.numeric(limit) && length(limit) == 1 && is.finite(limit) && limit > 0,
    "resource",
    "A finite positive byte budget is required."
  )
  as.double(limit)
}
.need <- function(pkg, api) {
  .guard(
    requireNamespace(pkg, quietly = TRUE) && api %in% getNamespaceExports(pkg),
    "unavailable",
    paste("Install a compatible", pkg, "with", api)
  )
}
hv_capabilities <- function() {
  p <- c("tivis.r", "cuvis.r", "rhdf5", "shiny")
  api <- c("tivis_read_window", "cuvis_slot_index", "h5read", "shinyApp")
  ok <- vapply(p, requireNamespace, logical(1), quietly = TRUE)
  ready <- vapply(
    seq_along(p),
    function(i) ok[i] && api[i] %in% getNamespaceExports(p[i]),
    logical(1)
  )
  ready[4] <- ready[4] &&
    requireNamespace("later", quietly = TRUE) &&
    requireNamespace("bslib", quietly = TRUE) &&
    "input_dark_mode" %in% getNamespaceExports("bslib")
  if (ready[2]) {
    ready[2] <- isTRUE(cuvis.r::cuvis_available())
  }
  data.frame(
    feature = c("memory", "scan", "stored", "hdf5", "viewer"),
    package = c("hypervideoR", p),
    installed = c(TRUE, ok),
    linked = c(TRUE, ready),
    readable = c(TRUE, rep(NA, 4)),
    qualified = FALSE,
    reason = c(
      "in_memory",
      ifelse(ready, "requires_input_check", "missing_or_incompatible")
    ),
    row.names = NULL
  )
}
# Normalize non-negative decimal ticks. Split at six digits before differencing
# to protect sub-second intervals even at a nanosecond epoch.
.ticks <- function(x, n) {
  if (is.null(x)) {
    return(rep(NA_character_, n))
  }
  if (is.numeric(x)) {
    .guard(
      all(is.na(x) | (is.finite(x) & x == floor(x) & abs(x) < 2^53)),
      "time",
      "Pass integer ticks as decimal strings for large epochs."
    )
    x <- ifelse(is.na(x), NA_character_, sprintf("%.0f", x))
  }
  .guard(
    length(x) == n && all(is.na(x) | grepl("^[0-9]{1,20}$", x)),
    "time",
    "One decimal tick or missing value per slot is required."
  )
  as.character(x)
}
.clock <- function(x, scale, group, state) {
  .guard(
    is.numeric(scale) && length(scale) == 1 && is.finite(scale) && scale > 0,
    "time",
    "Supply seconds per tick."
  )
  n <- length(x)
  elapsed <- rep(NA_real_, n)
  flag <- rep("missing", n)
  for (ind in split(seq_len(n), group)) {
    k <- ind[!is.na(x[ind])]
    if (!length(k)) {
      next
    }
    digits <- paste0("0000000", x[k])
    high <- as.numeric(substr(digits, 1, nchar(digits) - 6L))
    low <- as.numeric(substring(digits, nchar(digits) - 5L))
    delta <- diff(high) * 1e6 + diff(low)
    ticks <- (high - high[1]) * 1e6 + (low - low[1])
    .guard(
      all(abs(ticks) < 2^53),
      "time",
      "Split long clock domains before conversion."
    )
    elapsed[k] <- ticks * scale
    flag[k] <- c(
      "start",
      ifelse(delta < 0, "reversed", ifelse(delta == 0, "duplicate", "ordered"))
    )
  }
  breaks <- flag != "ordered" |
    state != "present" |
    c(TRUE, head_na(x) | state[-n] != "present" | group[-1] != group[-n])
  data.frame(
    capture_tick = x,
    time = elapsed,
    clock_id = group,
    timing_quality = flag,
    break_before = breaks,
    segment = cumsum(breaks)
  )
}
head_na <- function(x) is.na(x[-length(x)])
.quantity <- function() {
  list(
    domain = "unknown",
    unit = "native",
    gain = NA_real_,
    offset = NA_real_,
    applied = FALSE
  )
}
.seal <- function(x) {
  x$interpretation <- NULL
  x$interpretation <- .hash(unclass(x)[setdiff(names(x), "payload")])
  structure(x, class = "hv_sequence")
}
hv_source <- function(
  manifest,
  stream = "cube",
  profile = list(),
  ticks = NULL,
  tick_seconds = 0.001,
  vendor_id = NULL,
  quality = NULL,
  frame_flags = NULL,
  quantity = NULL,
  wavelengths = NULL,
  band_valid = NULL,
  states = NULL,
  clock_id = NULL,
  acquisition_id = NULL,
  source_sha256 = NULL,
  mode = c("stored", "raw", "reflectance")
) {
  mode <- match.arg(mode)
  .guard(
    mode == "stored" ||
      (.text(manifest) && grepl("[.]cu3s?$", manifest, ignore.case = TRUE)),
    "profile",
    "Only Cubert acquisitions support explicit reconstruction."
  )
  .guard(
    .text(stream) && grepl("^[a-zA-Z0-9_-]+$", stream),
    "identity",
    "Invalid stream ID."
  )
  if (.text(manifest)) {
    return(.instrument(
      manifest,
      stream,
      profile,
      acquisition_id,
      source_sha256,
      mode
    ))
  }
  d <- dim(manifest)
  .guard(
    is.numeric(manifest) && length(d) %in% 3:4 && all(d > 0),
    "profile",
    "Supply a path or a numeric row, column, band, optional slot array."
  )
  if (length(d) == 3L) {
    d <- c(d, 1L)
  }
  dim(manifest) <- d
  if (!is.null(quality)) {
    .guard(
      identical(dim(quality), d[c(1, 2, 4)]) ||
        (d[4] == 1 && identical(dim(quality), d[1:2])),
      "quality",
      "Pixel plane shape mismatch."
    )
    .guard(
      is.numeric(quality) &&
        all(
          is.na(quality) |
            (is.finite(quality) &
               quality >= 0 &
               quality == floor(quality))
        ),
      "quality",
      "Invalid quality words."
    )
    dim(quality) <- d[c(1, 2, 4)]
  }
  payload <- list(values = manifest, quality = quality)
  .descriptor(
    "memory",
    .hash(payload),
    stream,
    d,
    profile,
    ticks,
    tick_seconds,
    vendor_id,
    frame_flags,
    quantity,
    wavelengths,
    band_valid,
    states,
    clock_id,
    acquisition_id,
    payload = payload
  )
}
.descriptor <- function(
  backend,
  sha,
  stream,
  d,
  profile,
  ticks = NULL,
  tick_seconds = 0.001,
  vendor_id = NULL,
  frame_flags = NULL,
  quantity = NULL,
  wavelengths = NULL,
  band_valid = NULL,
  states = NULL,
  clock_id = NULL,
  acquisition_id = NULL,
  payload = NULL,
  metadata = NULL,
  topology = NULL
) {
  n <- d[4]
  ids <- seq_len(n)
  if (is.null(topology)) {
    topology <- if (n == 1) "single_shot" else "snapshot_series"
  }
  if (is.null(acquisition_id)) {
    acquisition_id <- sha
  }
  if (is.null(vendor_id)) {
    vendor_id <- rep(NA_character_, n)
  }
  if (is.null(frame_flags)) {
    frame_flags <- rep(NA_integer_, n)
  }
  if (is.null(states)) {
    states <- rep("present", n)
  }
  if (is.null(clock_id)) {
    clock_id <- rep("source", n)
  }
  if (is.null(wavelengths)) {
    wavelengths <- rep(NA_real_, d[3])
  }
  if (is.null(quantity)) {
    quantity <- .quantity()
  }
  if (is.null(band_valid)) {
    band_valid <- matrix(TRUE, d[3], n)
  }
  .guard(
    .text(acquisition_id) &&
      all(lengths(list(states, frame_flags, clock_id, vendor_id)) == n) &&
      all(states %in% c("present", "missing", "error", "unavailable")) &&
      !anyNA(clock_id) &&
      is.numeric(frame_flags) &&
      all(
        is.na(frame_flags) |
          (is.finite(frame_flags) &
             frame_flags >= 0 &
             frame_flags == floor(frame_flags))
      ),
    "identity",
    "Invalid slot metadata."
  )
  .guard(
    length(wavelengths) == d[3] &&
      is.numeric(wavelengths) && is.null(dim(wavelengths)) &&
      is.logical(band_valid) &&
      identical(dim(band_valid), as.integer(d[3:4])),
    "profile",
    "Inconsistent spectral axis."
  )
  if (backend == "memory") {
    known <- wavelengths[!is.na(wavelengths)]
    .guard(
      !any(is.nan(wavelengths)) && all(is.finite(known) & known > 0),
      "profile", "Use positive finite band centres or NA."
    )
  }
  frames <- data.frame(
    frame_id = paste(sha, stream, ids, sep = "/"),
    slot = ids,
    state = states,
    acquisition_id = acquisition_id,
    sequence_id = paste(sha, stream, sep = "/"),
    vendor_id = as.character(vendor_id),
    frame_flags = frame_flags,
    .clock(.ticks(ticks, n), tick_seconds, as.character(clock_id), states)
  )
  bands <- data.frame(native_index = seq_len(d[3]), wavelength = wavelengths)
  bands$wavelength_evidence <- ifelse(
    is.na(wavelengths), "unavailable",
    if (backend == "cuvis") "device" else "caller_declared"
  )
  if (backend == "tivita") {
    evidence <- profile$evidence$wavelengths
    if (identical(evidence, "nominal") || identical(evidence, "unavailable")) {
      if (identical(evidence, "nominal")) bands$nominal_nm <- wavelengths
      bands$wavelength <- NA_real_
      bands$wavelength_evidence <- evidence
    }
  }
  .seal(list(
    schema = "hsi/v1",
    backend = backend,
    source_sha256 = sha,
    stream = stream,
    topology = topology,
    shape = as.integer(d),
    profile = profile,
    frames = frames,
    bands = bands,
    band_valid = band_valid,
    quantity = quantity,
    tick_seconds = tick_seconds,
    metadata = metadata,
    payload = payload
  ))
}
.src <- function(x) {
  if (inherits(x, "hv_reader")) {
    .guard(
      !x$closed && x$pid == Sys.getpid(),
      "closed",
      "Closed or inherited reader. Reopen locally."
    )
    x <- x$descriptor
  }
  .guard(
    inherits(x, "hv_sequence") && identical(x$schema, "hsi/v1"),
    "profile",
    "A current hv_sequence descriptor is required."
  )
  x
}
hv_validate <- function(
  x,
  purpose = c("inspect", "physical", "time"),
  policy = c("strict", "exploratory")
) {
  x <- .src(x)
  purpose <- match.arg(purpose)
  policy <- match.arg(policy)
  .guard(
    identical(.seal(x)$interpretation, x$interpretation) &&
      (x$backend != "memory" || identical(.hash(x$payload), x$source_sha256)),
    "identity",
    "Descriptor or payload has changed."
  )
  if (purpose == "time") {
    .guard(
      nrow(x$frames) > 1 &&
        !anyNA(x$frames$time) &&
        all(x$frames$timing_quality %in% c("start", "ordered")) &&
        length(unique(x$frames$segment)) == 1 &&
        x$topology != "independent_visits",
      "time",
      "No continuous ordered acquisition clock."
    )
  }
  if (purpose == "physical") {
    flags <- c(x$frames$frame_flags, x$frames$stored_flags)
    .physical(x$quantity, flags, policy)
  }
  invisible(TRUE)
}
.physical <- function(q, flags, policy) {
  .guard(
    is.list(q) &&
      .text(q$domain) &&
      q$domain != "unknown" &&
      .text(q$unit) &&
      q$unit != "native" &&
      isFALSE(q$applied) &&
      is.numeric(q$gain) &&
      length(q$gain) == 1 &&
      is.finite(q$gain) &&
      q$gain > 0 &&
      is.numeric(q$offset) &&
      length(q$offset) == 1 &&
      is.finite(q$offset),
    "scale",
    paste0(
      "Require a known native encoding, physical domain, scale and offset ",
      "applied exactly once."
    )
  )
  if (policy == "strict") {
    .guard(
      all(!is.na(flags) & flags == 0),
      "quality",
      "Frame quality is unresolved."
    )
  }
}
hv_frame_index <- function(x) .src(x)$frames
hv_time_axis <- function(x) hv_frame_index(x)$time
hv_segments <- function(x) {
  hv_frame_index(x)[c(
    "slot",
    "clock_id",
    "segment",
    "timing_quality",
    "break_before"
  )]
}

# A portable inspection manifest contains neither native handles nor pixels.
hv_manifest <- function(x) {
  x <- .src(x)
  hv_validate(x)
  rec <- x[setdiff(names(x), "payload")]
  if (x$backend == "series") {
    rec$metadata$sources <- lapply(rec$metadata$sources, function(y) {
      y[c("source_sha256", "interpretation")]
    })
  }
  jsonlite::toJSON(
    rec,
    auto_unbox = TRUE,
    na = "null",
    null = "null",
    digits = 17,
    dataframe = "rows",
    matrix = "rowmajor",
    force = TRUE
  )
}
