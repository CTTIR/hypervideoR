.cache_dir <- function(directory) {
  .guard(
    .text(directory) && dir.exists(directory),
    "unavailable",
    "Supply a private cache directory."
  )
  root <- file.path(directory, "hypervideoR-v1")
  marker <- file.path(root, ".owner")
  if (dir.create(root, showWarnings = FALSE, mode = "0700")) {
    writeLines("hypervideoR disposable block cache v1", marker)
  }
  .guard(
    file.exists(marker) &&
      !nzchar(Sys.readlink(root)) &&
      identical(
        readLines(marker, warn = FALSE),
        "hypervideoR disposable block cache v1"
      ),
    "conflict",
    "Unrecognized cache directory."
  )
  root
}
.cache_source <- function(h, slot) {
  x <- .src(h)
  if (x$backend == "series") {
    return(.cache_source(h$children[[slot]], 1L))
  }
  if (x$backend == "memory") {
    return(invisible(TRUE))
  }
  .guard(
    identical(.stamp(h$path), h$stamp),
    "identity",
    "Source changed while open."
  )
  if (x$backend == "cuvis") {
    .guard(
      identical(x$metadata$mode, "stored"),
      "profile",
      "Do not reuse reconstructions with unresolved reference selection."
    )
    .guard(
      .reader_api("cuvis.r", "cuvis_is_initialized")(),
      "closed",
      "SDK was shut down."
    )
  } else {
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
  invisible(TRUE)
}
.trim_cache <- function(root, keep, limit) {
  files <- setdiff(
    list.files(root, pattern = "^[a-f0-9]{64}[.]h5$", full.names = TRUE),
    keep
  )
  info <- file.info(files)
  total <- sum(info$size) + file.size(keep)
  for (i in order(info$mtime, files)) {
    if (total <= limit) {
      break
    }
    .guard(
      !info$isdir[i] &&
        !nzchar(Sys.readlink(files[i])) &&
        file.remove(files[i]),
      "resource",
      "Could not evict an older cache entry."
    )
    total <- total - info$size[i]
  }
}
.cached_slot <- function(h, root, disk_bytes, slot, args) {
  lock <- file.path(root, ".lock")
  .guard(
    dir.create(lock, showWarnings = FALSE),
    "conflict",
    paste0(
      "Busy cache. After interruption verify the writer has stopped ",
      "before clearing its lock."
    )
  )
  on.exit(unlink(lock, recursive = TRUE))
  .cache_source(h, slot)
  x <- .src(h)
  # Resolve selectors and defaults before forming a content address.
  key <- .hash(list(
    schema = if (args$policy == "native") "cache/native-v2" else "cache/v1",
    interpretation = x$interpretation,
    slot = slot,
    args = args
  ))
  path <- file.path(root, paste0(key, ".h5"))
  hit <- file.exists(path)
  if (hit) {
    b <- hv_load_block(path, budget_bytes = h$budget)
    .guard(
      identical(b$provenance$cache_key, key) &&
        identical(b$provenance$interpretation, x$interpretation) &&
        identical(b$frames$slot, slot),
      "identity",
      "Wrong cache generation."
    )
    .guard(
      file.size(path) <= disk_bytes,
      "resource",
      "Chunk exceeds disk budget."
    )
  } else {
    b <- do.call(hv_read_block, c(list(h = h, slots = slot), args))
    b$provenance$cache_key <- key
    tmp <- tempfile(".stage-", tmpdir = root, fileext = ".h5")
    on.exit(unlink(tmp), add = TRUE)
    hv_write_block(b, tmp, budget_bytes = h$budget)
    .guard(
      file.size(tmp) <= disk_bytes,
      "resource",
      "Chunk exceeds disk budget."
    )
    .guard(
      !file.exists(path) && file.rename(tmp, path),
      "conflict",
      "Could not commit chunk."
    )
  }
  .trim_cache(root, path, disk_bytes)
  list(
    block = b,
    record = data.frame(
      slot = slot,
      key = key,
      hit = hit,
      bytes = file.size(path)
    )
  )
}

hv_cache_walk <- function(
  h,
  directory,
  # Match the named callback argument used by base R.
  FUN, # nolint: object_name_linter.
  slots = NULL,
  rows = NULL,
  cols = NULL,
  bands = NULL,
  space = c("storage", "display"),
  values = c("native", "physical"),
  policy = c("strict", "exploratory", "native"),
  disk_bytes = 1024^3
) {
  .need("rhdf5", "h5read")
  .guard(
    inherits(h, "hv_reader") && is.function(FUN),
    "profile",
    "Supply a reader and callback."
  )
  hv_validate(h)
  disk_bytes <- .budget(disk_bytes)
  x <- .src(h)
  args <- list(
    rows = .sel(rows, x$shape[1]),
    cols = .sel(cols, x$shape[2]),
    bands = .sel(bands, x$shape[3]),
    space = match.arg(space),
    values = match.arg(values),
    policy = match.arg(policy)
  )
  s <- .sel(slots, x$shape[4])
  root <- .cache_dir(directory)
  records <- vector("list", length(s))
  for (i in seq_along(s)) {
    item <- .cached_slot(h, root, disk_bytes, s[i], args)
    records[[i]] <- item$record
    if (identical(FUN(item$block), FALSE)) {
      break
    }
    rm(item)
  }
  do.call(rbind, records[seq_len(i)])
}
