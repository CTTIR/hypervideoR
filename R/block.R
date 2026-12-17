.geometry <- function(x, r, c, space) {
  yy <- if (space == "display" && identical(x$profile$row_order, "bottom_up")) {
    x$shape[1] + 1L - r
  } else {
    r
  }
  regular <- function(i) {
    length(i) < 2 || (diff(i)[1] != 0 && length(unique(diff(i))) == 1)
  }
  stride <- function(i) if (length(i) == 1) 1 else diff(i)[1]
  tr <- if (regular(c) && regular(yy)) {
    rbind(c(stride(c), 0, c[1] - 1), c(0, stride(yy), yy[1] - 1), c(0, 0, 1))
  }
  list(
    origin = c(c[1] - 1, yy[1] - 1),
    transform = tr,
    rows = yy,
    cols = c,
    space = space,
    convention = "zero-based pixel centres",
    shape = x$shape[1:2]
  )
}
hv_read_block <- function(
  h,
  slots = NULL,
  rows = NULL,
  cols = NULL,
  bands = NULL,
  space = c("storage", "display"),
  values = c("native", "physical"),
  policy = c("strict", "exploratory", "native"),
  budget_bytes = NULL
) {
  .guard(inherits(h, "hv_reader"), "closed", "Open the source before reading.")
  x <- .src(h)
  d <- x$shape
  space <- match.arg(space)
  values <- match.arg(values)
  policy <- match.arg(policy)
  native <- policy == "native"
  if (native) {
    .guard(
      values == "native" && .stored_cube(x),
      "quality", "Native support requires stored, unscaled instrument cubes."
    )
  }
  if (space == "display") {
    .guard(
      x$backend == "tivita" || x$backend == "memory",
      "geometry",
      "No verified display transform."
    )
  }
  r <- .sel(rows, d[1])
  cx <- .sel(cols, d[2])
  b <- .sel(bands, d[3])
  s <- .sel(slots, d[4])
  size <- lengths(list(r, cx, b, s))
  limit <- if (is.null(budget_bytes)) {
    h$budget
  } else {
    min(h$budget, .budget(budget_bytes))
  }
  needed <- prod(size) * 48 + prod(size[c(1, 2, 4)]) * 32 + 1024 * length(s)
  .guard(
    needed <= limit,
    "resource",
    "Selection exceeds budget. Subset or walk smaller tiles."
  )
  f <- x$frames[s, , drop = FALSE]
  f$request <- seq_along(s)
  if (native) {
    f$support_scope <- "native"
    f$support_reason <- f$state
  }
  q <- x$quantity
  if (values == "physical") {
    .physical(q, c(f$frame_flags, f$stored_flags), policy)
  }
  signal <- array(NA_real_, size)
  words <- array(NA_integer_, size[c(1, 2, 4)])
  spatial <- array(NA, dim(words))
  original <- NULL
  details <- vector("list", length(s))
  valid <- array(FALSE, size)
  bv <- x$band_valid[b, s, drop = FALSE]
  for (slot in unique(s)) {
    jj <- which(s == slot)
    if (x$frames$state[slot] != "present") {
      spatial[, , jj] <- FALSE
      next
    }
    z <- .native(h, slot, r, cx, b, space, native)
    .guard(
      identical(as.integer(dim(z$values)[1:3]), size[1:3]),
      "profile",
      "Unexpected window shape."
    )
    for (j in jj) {
      signal[, , , j] <- z$values
      if (!is.null(z$quality)) {
        words[, , j] <- z$quality
        spatial[, , j] <- z$quality == 0
      }
      if (!is.null(z$original)) {
        if (is.null(original)) original <- array(NA_integer_, dim(words))
        original[, , j] <- z$original
        spatial[, , j] <- spatial[, , j] & z$original == 0
      }
      if (native) {
        f$support_reason[j] <- z$support$reason
        spatial[, , j] <- z$support$spatial
        valid[, , , j] <- z$support$valid
      }
      details[j] <- list(z$provenance)
    }
  }
  if (values == "physical") {
    signal <- signal * q$gain + q$offset
    q$applied <- TRUE
  } else if (native) {
    q <- .quantity()
  } else {
    q$physical_unit <- q$unit
    q$unit <- "native"
  }
  for (j in seq_along(s)) {
    flags <- c(f$frame_flags[j], f$stored_flags[j])
    frame_ok <- if (isTRUE(all(flags == 0))) TRUE else NA
    for (k in seq_along(b)) {
      valid[, , k, j] <- spatial[, , j] &
        is.finite(signal[, , k, j]) &
        bv[k, j] &
        (if (native) valid[, , k, j] else frame_ok)
    }
  }
  geometry <- .geometry(x, r, cx, space)
  product <- .hash(list(
    x$interpretation,
    s,
    r,
    cx,
    b,
    space,
    values,
    policy,
    details
  ))
  if (native) product <- .hash(list(product, .native_contract()))
  result <- structure(
    list(
      values = signal,
      valid = valid,
      spatial = spatial,
      band_valid = bv,
      quality = words,
      frames = f,
      bands = x$bands[b, , drop = FALSE],
      geometry = geometry,
      quantity = q,
      provenance = list(
        schema = x$schema,
        backend = x$backend,
        stream = x$stream,
        source_sha256 = x$source_sha256,
        interpretation = x$interpretation,
        product = product,
        policy = policy,
        estimated_bytes = needed,
        details = details
      )
    ),
    class = "hv_block"
  )
  if (!is.null(original)) result$stored_quality <- original
  if (native) {
    result$provenance$support <- .native_contract()
    result$provenance$support_digest <- .support_digest(result)
    result$provenance$observation_sha256 <- .observation_digest(result)
  }
  result
}
# Match the named callback argument used by base R.
hv_walk <- function(h, FUN, slots = NULL, ...) {  # nolint: object_name_linter.
  n <- .src(h)$shape[4]
  s <- .sel(slots, n)
  .guard(is.function(FUN), "profile", "Supply a callback.")
  i <- 0L
  for (j in s) {
    i <- i + 1L
    if (identical(FUN(hv_read_block(h, slots = j, ...)), FALSE)) break
  }
  invisible(i)
}
