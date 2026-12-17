# Installed readers may predate the slot or window contract.
.reader_api <- function(package, symbol) {
  .need(package, symbol)
  getExportedValue(package, symbol)
}
.reader_version <- function(package) {
  as.character(utils::packageVersion(package))
}
.timeline_reader <- function(session, mode) {
  factory <- tryCatch(
    .reader_api("cuvis.r", "cuvis_slot_reader"),
    hv_unavailable = function(e) NULL
  )
  if (is.function(factory)) {
    return(factory(session, mode = mode))
  }
  read <- .reader_api("cuvis.r", "cuvis_read_slot")
  function(slot, rows, cols) {
    read(session, slot, rows = rows, cols = cols, mode = mode)
  }
}

.instrument <- function(path, stream, profile, acquisition_id, sha, mode) {
  .guard(
    file.exists(path) && !dir.exists(path),
    "unavailable",
    "Supply a local file."
  )
  if (grepl("[.]dat$", path, ignore.case = TRUE)) {
    .need("tivis.r", "tivis_read_window")
    .guard(stream == "cube", "unavailable", "SpecCube has one spectral stream.")
    actual <- .file_hash(path)
    if (!is.null(sha)) {
      .guard(identical(sha, actual), "identity", "File digest mismatch.")
    }
    p <- if (inherits(profile, "tivis_profile")) {
      profile
    } else {
      .reader_api("tivis.r", "tivis_profile")(path, profile)
    }
    qc <- .reader_api("tivis.r", "tivis_read_window")(path, 1L, 1L, 1L, p)$qc
    q <- .quantity()
    if (identical(p$value_unit, "reflectance") && is.finite(p$scale)) {
      q <- list(
        domain = "reflectance",
        unit = "fraction",
        gain = p$scale,
        offset = 0,
        applied = FALSE
      )
    }
    return(.descriptor(
      "tivita",
      actual,
      stream,
      c(p$height, p$width, p$bands, 1L),
      p,
      quantity = q,
      wavelengths = p$wavelengths,
      acquisition_id = acquisition_id,
      topology = "single_scan",
      metadata = list(
        qc = qc,
        reader = .reader_version("tivis.r")
      )
    ))
  }
  .guard(
    grepl("[.]cu3s?$", path, ignore.case = TRUE),
    "profile",
    "Unsupported source format."
  )
  .need("cuvis.r", "cuvis_slot_index")
  .guard(
    .reader_api("cuvis.r", "cuvis_is_initialized")(),
    "unavailable",
    "Initialize cuvis.r in this process."
  )
  s <- .reader_api("cuvis.r", "cuvis_session")(path)
  i <- .reader_api("cuvis.r", "cuvis_slot_index")(s, sha)
  info <- .reader_api("cuvis.r", "cuvis_session_info")(s)
  processing <- vector("list", nrow(i))
  i$stored_mode <- i$processing_mode
  i$stored_flags <- i$frame_flags
  if (mode != "stored") {
    .guard(
      stream == "cube",
      "profile",
      "Explicit processing requires the cube stream."
    )
    read <- .timeline_reader(s, mode)
    present <- which(i$status == "ok")
    for (n in seq_along(present)) {
      j <- present[n]
      derived <- read(j, rows = 1L, cols = 1L)
      # SDK buffers live outside the R heap.
      if (n %% 8L == 0L) {
        invisible(gc())
      }
      .guard(
        derived$status == "ok",
        "unavailable",
        "Requested reconstruction unavailable."
      )
      i$channels[[j]] <- derived$channels
      i$processing_mode[j] <- derived$after$processing_mode
      i$frame_flags[j] <- derived$frame_flags
      i$wavelength_sha256[j] <- .hash(derived$wavelengths)
      processing[[j]] <- derived$provenance
    }
  }
  shape <- lapply(i$channels, function(ch) {
    if (is.null(ch)) {
      return(NULL)
    }
    idx <- which(ch$key == stream & ch$type == "image" & !is.na(ch$bands))
    if (length(idx) != 1L) {
      return(NULL)
    }
    as.integer(unlist(
      ch[idx, c("height", "width", "bands")],
      use.names = FALSE
    ))
  })
  usable <- which(lengths(shape) > 0L & i$status == "ok")
  .guard(length(usable) > 0, "unavailable", "No stored image for this stream.")
  k <- usable[1]
  .guard(
    length(unique(shape[usable])) == 1L &&
      length(unique(i$processing_mode[usable])) == 1L &&
      (stream != "cube" || length(unique(i$wavelength_sha256[usable])) == 1L),
    "profile",
    "Heterogeneous grid or processing modes. Split the acquisition."
  )
  wl <- if (mode != "stored") {
    derived$wavelengths
  } else if (stream == "cube") {
    .reader_api("cuvis.r", "cuvis_get_wavelengths")(
      .reader_api("cuvis.r", "cuvis_get_measurement")(s, k, "all_frames")
    )
  }
  states <- ifelse(i$status == "ok", "unavailable", i$status)
  states[usable] <- "present"
  q <- .quantity()
  if (length(profile)) {
    .guard(
      stream == "cube" &&
        isTRUE(i$processing_mode[k] == 2L) &&
        isTRUE(profile$gain == 1e-4) &&
        .text(profile$evidence),
      "scale",
      "Supply evidence and the stored reflectance gain for this session."
    )
    q <- list(
      domain = "reflectance",
      unit = "fraction",
      gain = profile$gain,
      offset = 0,
      applied = FALSE,
      evidence = profile$evidence
    )
  }
  x <- .descriptor(
    "cuvis",
    i$source_sha256[k],
    stream,
    c(shape[[k]], nrow(i)),
    profile,
    ticks = i$capture_time_ms,
    vendor_id = i$sdk_frame_id,
    frame_flags = i$frame_flags,
    quantity = q,
    wavelengths = wl,
    states = states,
    acquisition_id = acquisition_id,
    metadata = list(
      mode = mode,
      processing = processing,
      sdk = .reader_api("cuvis.r", "cuvis_version")(),
      reader = .reader_version("cuvis.r"),
      session = info,
      channels = i$channels
    )
  )
  x$frames <- cbind(
    x$frames,
    i[c(
      "stored_mode",
      "stored_flags",
      "sensor_frame_id",
      "source_sequence",
      "processing_mode",
      "readout_time_ms",
      "integration_time_ms",
      "temperature",
      "gain",
      "compressed_index",
      "error_class"
    )]
  )
  .seal(x)
}
hv_open <- function(x, resolver = NULL, budget_bytes = 256 * 1024^2) {
  hv_validate(x)
  h <- new.env(parent = emptyenv())
  class(h) <- "hv_reader"
  h$pid <- Sys.getpid()
  h$closed <- FALSE
  h$descriptor <- x
  h$budget <- .budget(budget_bytes)
  if (x$backend == "memory") {
    return(h)
  }
  if (x$backend == "series") {
    .guard(
      is.list(resolver) && length(resolver) == length(x$metadata$sources),
      "identity",
      "Provide a resolver per registered scan."
    )
    h$children <- list()
    tryCatch(
      {
        for (i in seq_along(resolver)) {
          h$children[[i]] <- hv_open(
            x$metadata$sources[[i]],
            resolver[[i]],
            h$budget
          )
        }
      },
      error = function(e) {
        hv_close(h)
        base::stop(e)
      }
    )
    return(h)
  }
  path <- if (is.function(resolver)) resolver(x$source_sha256) else resolver
  .guard(
    .text(path) &&
      file.exists(path) &&
      identical(.file_hash(path), x$source_sha256),
    "identity",
    "Missing or changed source file."
  )
  h$path <- normalizePath(path, mustWork = TRUE)
  h$stamp <- .stamp(h$path)
  if (x$backend == "cuvis") {
    .need("cuvis.r", "cuvis_read_slot")
    .guard(
      .reader_api("cuvis.r", "cuvis_is_initialized")() &&
        identical(.reader_api("cuvis.r", "cuvis_version")(), x$metadata$sdk) &&
        identical(
          .reader_version("cuvis.r"),
          x$metadata$reader
        ),
      "identity",
      "SDK or reader build changed. Re-index."
    )
    h$session <- .reader_api("cuvis.r", "cuvis_session")(h$path)
  } else {
    .need("tivis.r", "tivis_read_window")
    .guard(
      identical(
        .reader_version("tivis.r"),
        x$metadata$reader
      ),
      "identity",
      "Reader version changed. Re-index."
    )
    .check_qc(
      x,
      .reader_api("tivis.r", "tivis_read_window")(
        h$path,
        1L,
        1L,
        1L,
        x$profile
      )$qc
    )
  }
  h
}
.check_qc <- function(x, q) {
  .guard(identical(q, x$metadata$qc), "identity", "Sidecar changed. Re-index.")
}
.stamp <- function(path) {
  unlist(file.info(path)[c("size", "mtime", "ctime")], use.names = FALSE)
}
hv_close <- function(h) {
  .guard(
    inherits(h, "hv_reader") && h$pid == Sys.getpid(),
    "closed",
    "Invalid reader."
  )
  if (!h$closed) {
    for (child in h$children) {
      hv_close(child)
    }
    h$closed <- TRUE
    h$session <- NULL
    h$children <- NULL
    h$descriptor <- NULL
  }
  invisible(NULL)
}
.native <- function(h, s, r, c, b, space, native = FALSE) {
  x <- .src(h)
  if (x$backend == "memory") {
    q <- x$payload$quality
    r <- .geometry(x, r, c, space)$rows
    return(list(
      values = x$payload$values[r, c, b, s, drop = FALSE],
      quality = if (!is.null(q)) q[r, c, s, drop = FALSE]
    ))
  }
  if (x$backend == "series") {
    return(.native(h$children[[s]], 1L, r, c, b, space, native))
  }
  .guard(
    identical(.stamp(h$path), h$stamp),
    "identity",
    "Source changed while open."
  )
  if (x$backend == "tivita") {
    z <- .reader_api("tivis.r", "tivis_read_window")(
      h$path,
      r,
      c,
      b,
      x$profile,
      space
    )
    .check_qc(x, z$qc)
    return(list(
      support = if (native) .scan_support(z, x$metadata$qc),
      values = z$data,
      quality = NULL,
      provenance = list(flags = z$flags, qc = z$qc)
    ))
  }
  z <- .layout_slot(h, s, x$stream, r, c, b)
  if (x$metadata$mode != "stored") {
    .guard(
      identical(z$provenance, x$metadata$processing[[s]]),
      "identity",
      "Processing context changed."
    )
  }
  .guard(
    identical(z$status, "ok") &&
      identical(z$frame_flags, x$frames$frame_flags[s]),
    "identity",
    "Slot content or quality mismatch."
  )
  list(
    support = if (native) .cube_support(z, dim(z$values)),
    original = if (x$metadata$mode != "stored") {
      .original_plane(z, x$frames$stored_flags[s])
    },
    values = z$values, quality = z$quality, provenance = z$provenance
  )
}
hv_channel <- function(h, slot, key, rows = NULL, cols = NULL, bands = NULL) {
  x <- .src(h)
  .guard(
    x$backend == "cuvis" && .text(key) && length(slot) == 1L,
    "profile",
    "Requires a single Cubert slot and a channel key."
  )
  slot <- .sel(slot, x$shape[4])
  .guard(
    identical(.stamp(h$path), h$stamp),
    "identity",
    "Source changed while open."
  )
  ch <- x$metadata$channels[[slot]]
  row <- which(ch$key == key)
  .guard(length(row) == 1L, "unavailable", "Channel missing or ambiguous.")
  if (ch$type[row] == "image") {
    dims <- c(
      length(.sel(rows, ch$height[row])),
      length(.sel(cols, ch$width[row])),
      length(.sel(bands, ch$bands[row]))
    )
    .guard(
      prod(dims) * 32 <= h$budget,
      "resource",
      "Channel exceeds the reader budget."
    )
  }
  ans <- .layout_slot(h, slot, key, rows, cols, bands)
  if (x$metadata$mode != "stored") {
    # Support status is specific to the requested image, unlike the
    # processing context. Compare the latter for auxiliary channels.
    context <- function(p) {
      if (key == "cube") return(p)
      p$stored_quality_available <- p$stored_quality_status <- NULL
      p
    }
    .guard(
      identical(
        context(ans$provenance), context(x$metadata$processing[[slot]])
      ),
      "identity",
      "Processing context changed."
    )
  }
  ans
}
