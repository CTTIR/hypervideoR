hv_playhead <- function(h) {
  .guard(inherits(h, "hv_reader"), "closed", "Open a reader first.")
  p <- new.env(parent = emptyenv())
  class(p) <- "hv_playhead"
  p$reader <- h
  p$slot <- 1L
  p$revision <- 0L
  p$token <- new.env(parent = emptyenv())
  p$id <- .src(h)$interpretation
  p
}
.ticket <- function(p) {
  .guard(
    inherits(p, "hv_playhead") &&
      identical(.src(p$reader)$interpretation, p$id),
    "identity",
    "Wrong playback source."
  )
  list(interpretation = p$id, revision = p$revision, slot = p$slot,
       token = p$token)
}
hv_seek <- function(p, slot) {
  .ticket(p)
  .guard(length(slot) == 1, "bounds", "Select one original slot.")
  if (is.character(slot)) {
    slot <- match(slot, .src(p$reader)$frames$frame_id)
    .guard(!is.na(slot), "identity", "Unknown original frame key.")
  }
  p$slot <- .sel(slot, .src(p$reader)$shape[4])
  p$revision <- p$revision + 1L
  invisible(.ticket(p))
}
hv_view <- function(p, ticket = NULL, ...) {
  if (is.null(ticket)) {
    ticket <- .ticket(p)
  }
  .guard(identical(ticket, .ticket(p)), "identity", "Stale view request.")
  b <- hv_read_block(p$reader, slots = ticket$slot, ...)
  .guard(identical(ticket, .ticket(p)), "identity", "Superseded view response.")
  b
}
hv_viewer <- function(
  h,
  limits,
  rows = NULL,
  cols = NULL,
  band = 1L,
  max_gap = Inf,
  policy = c("strict", "native")
) {
  policy <- match.arg(policy)
  .need("shiny", "shinyApp")
  .need("later", "later")
  .need("bslib", "input_dark_mode")
  .guard(
    inherits(h, "hv_reader"),
    "closed",
    "Keep a reader open while using the viewer."
  )
  x <- .src(h)
  .guard(
    policy == "strict" || .stored_cube(x),
    "quality", "Native support requires stored instrument cubes."
  )
  .guard(
    is.numeric(limits) &&
      length(limits) == 2 &&
      .monotone(limits) &&
      length(band) == 1 &&
      is.numeric(max_gap) &&
      length(max_gap) == 1 &&
      max_gap > 0,
    "profile",
    "Supply a fixed increasing native scale and a positive gap limit."
  )
  rr <- .sel(rows, x$shape[1])
  cc <- .sel(cols, x$shape[2])
  i <- .sel(band, x$shape[3])
  f <- x$frames
  n <- nrow(f)
  ui <- .viewer_ui(x, limits, i, n, rr, cc)
  server <- function(input, output, session) {
    cursor <- hv_playhead(h)
    playing <- shiny::reactiveVal(FALSE)
    pos <- shiny::reactiveVal(1L)
    pixel <- shiny::reactiveVal(c(
      ceiling(length(rr) / 2),
      ceiling(length(cc) / 2)
    ))
    seek <- function(s) {
      if (s > n || s < 1L) {
        playing(FALSE)
        return()
      }
      hv_seek(cursor, s)
      pos(s)
      if (n > 1L) shiny::updateSliderInput(session, "position", value = s)
    }
    shiny::observeEvent(
      input$position,
      {
        if (input$position != pos()) {
          playing(FALSE)
          seek(input$position)
        }
      },
      ignoreInit = TRUE
    )
    shiny::observeEvent(input$prev, {
      playing(FALSE)
      seek(pos() - 1L)
    })
    shiny::observeEvent(input$nextSlot, {
      playing(FALSE)
      seek(pos() + 1L)
    })
    shiny::observeEvent(input$play, {
      playing(!playing())
    })
    cancel <- NULL
    session$onSessionEnded(function() if (is.function(cancel)) cancel())
    shiny::observe({
      if (is.function(cancel)) {
        cancel()
      }
      if (!playing()) {
        return()
      }
      j <- pos()
      if (j >= n) {
        playing(FALSE)
        return()
      }
      dt <- f$time[j + 1] - f$time[j]
      if (f$break_before[j + 1L] ||
            !.within_gap(f$time[j], f$time[j + 1L], max_gap)) {
        playing(FALSE)
        return()
      }
      token <- .ticket(cursor)
      cancel <<- later::later(
        function() {
          if (
            !session$isClosed() &&
              shiny::isolate(playing()) &&
              identical(token, .ticket(cursor))
          ) {
            seek(j + 1L)
          }
        },
        delay = dt
      )
    })
    chosen <- shiny::reactive({
      k <- input$band
      ok <- length(k) == 1 && is.numeric(k) && is.finite(k) &&
        k >= 1 && k <= x$shape[3] && k == floor(k)
      shiny::req(ok)
      as.integer(k)
    })
    block <- shiny::reactive({
      pos()
      hv_view(cursor, rows = rr, cols = cc, bands = chosen(), policy = policy)
    })
    shiny::observe({
      if (n > 1L) {
        label <- if (playing()) "Pause" else "Play"
        shiny::updateActionButton(session, "play", label = label)
      }
    })
    output$summary <- shiny::renderText({
      j <- pos()
      t <- f$time[j]
      time <- if (is.finite(t)) paste(format(t), "s") else "Untimed"
      note <- if (j < n && (f$break_before[j + 1L] ||
                              !.within_gap(t, f$time[j + 1L], max_gap))) {
        "Playback stops here"
      } else if (playing()) {
        "Playing"
      } else {
        "Paused"
      }
      paste(
        paste("Slot", j, "of", n), time, f$state[j],
        if (n > 1) note else "Single observation", sep = "   /   "
      )
    })
    output$wave <- shiny::renderText(.band_label(block(), 1))
    output$where <- shiny::renderText({
      paste("Row", rr[pixel()[1]], " /  Col", cc[pixel()[2]])
    })
    output$support <- shiny::renderUI({
      b <- block()
      p <- pixel()
      ok <- b$valid[p[1], p[2], 1, 1]
      label <- if (is.na(ok)) "Unknown" else if (ok) "Eligible" else "Excluded"
      value <- b$values[p[1], p[2], 1, 1]
      number <- if (is.finite(value)) format(signif(value, 6)) else "Missing"
      row <- function(name, value) {
        shiny::div(
          class = "hv-info", shiny::span(name), shiny::tags$b(value)
        )
      }
      shiny::tagList(
        row("Native value", paste(number, label, sep = " / ")),
        row("Eligible pixels", paste(sum(b$valid %in% TRUE), "/",
                                     length(b$valid))),
        row("Unknown pixels", sum(is.na(b$valid))),
        row("Frame flags", f$frame_flags[pos()]),
        if (!is.null(f$stored_flags)) {
          row("Stored flags", f$stored_flags[pos()])
        },
        if (policy == "native") {
          row("Uncalibrated native only", b$frames$support_reason)
        }
      )
    })
    shiny::observeEvent(input$pixel, {
      y <- round(input$pixel$y)
      xx <- round(input$pixel$x)
      if (y >= 1 && y <= length(rr) && xx >= 1 && xx <= length(cc)) {
        pixel(c(y, xx))
      }
    })
    output$state <- shiny::renderText({
      b <- block()
      j <- pos()
      paste(
        "Slot",
        j,
        "of",
        n,
        " / ",
        f$state[j],
        " / ",
        f$timing_quality[j],
        "\nTime (s)",
        f$time[j],
        " / segment",
        f$segment[j],
        "\nFrame flags",
        f$frame_flags[j],
        " / native band",
        input$band,
        "\nWavelength (nm)",
        b$bands$wavelength,
        "\nFixed native limits",
        paste(limits, collapse = " to "),
        "\nEligible",
        sum(b$valid %in% TRUE),
        " / unknown",
        sum(is.na(b$valid)),
        "\nMagenta = invalid, grey = unknown",
        "\nRow",
        rr[pixel()[1]],
        "column",
        cc[pixel()[2]],
        "\n",
        f$frame_id[j]
      )
    })
    output$frame <- shiny::renderPlot({
      b <- block()
      colour <- .colours(b$values, b$valid, limits, isTRUE(input$qc))
      graphics::par(mar = rep(0, 4), bg = "transparent")
      graphics::plot.new()
      graphics::plot.window(
        xlim = c(.5, length(cc) + .5),
        ylim = c(length(rr) + .5, .5),
        asp = 1,
        xaxs = "i",
        yaxs = "i"
      )
      graphics::rasterImage(
        matrix(colour, length(rr), length(cc)),
        .5,
        length(rr) + .5,
        length(cc) + .5,
        .5,
        interpolate = FALSE
      )
      graphics::points(
        pixel()[2],
        pixel()[1],
        col = "white",
        pch = 3,
        cex = 1.5
      )
      graphics::points(pixel()[2], pixel()[1], col = "#173451", pch = 1,
                       cex = 1.8, lwd = 1.5)
    }, bg = "transparent")
    output$spectrum <- shiny::renderPlot({
      k <- chosen()
      pos()
      p <- pixel()
      b <- hv_view(cursor, rows = rr[p[1]], cols = cc[p[2]], policy = policy)
      nm <- all(is.finite(b$bands$wavelength))
      axis <- if (nm) b$bands$wavelength else b$bands$native_index
      values <- as.numeric(b$values)
      valid <- as.vector(b$valid)
      ink <- if (identical(input$dark, "dark")) "#e7f2fc" else "#173451"
      teal <- if (identical(input$dark, "dark")) "#42d5be" else "#00796b"
      graphics::par(
        mar = c(3.7, 4.5, .8, 1), col.axis = ink, col.lab = ink,
        mgp = c(2.4, .55, 0), tcl = -.2, bg = "transparent"
      )
      graphics::plot(
        axis, values, type = "n", las = 1, bty = "n",
        ylim = limits,
        xlab = if (nm) "Wavelength (nm)" else "Band",
        ylab = "Native value"
      )
      graphics::abline(h = graphics::axTicks(2), col = "#9bb6cb66")
      graphics::abline(v = axis[k], col = "#d67a11", lty = 2, lwd = 2)
      graphics::lines(
        axis, ifelse(valid %in% TRUE, values, NA_real_),
        col = teal, lwd = 2.4
      )
      col <- ifelse(is.na(valid), "#969fa2", ifelse(valid, teal, "#ce267b"))
      graphics::points(axis, values, col = col, pch = 16, cex = .85)
      graphics::points(axis[k], values[k], col = ink, pch = 1, cex = 1.6)
    }, bg = "transparent")
  }
  shiny::shinyApp(ui, server)
}
