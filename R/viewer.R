hv_playhead <- function(h) {
  .guard(inherits(h, "hv_reader"), "closed", "Open a reader first.")
  p <- new.env(parent = emptyenv())
  class(p) <- "hv_playhead"
  p$reader <- h
  p$slot <- 1L
  p$revision <- 0L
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
  list(interpretation = p$id, revision = p$revision, slot = p$slot)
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
  max_gap = Inf
) {
  .need("shiny", "shinyApp")
  .need("later", "later")
  .guard(
    inherits(h, "hv_reader"),
    "closed",
    "Keep a reader open while using the viewer."
  )
  x <- .src(h)
  .guard(
    is.numeric(limits) &&
      length(limits) == 2 &&
      .monotone(limits) &&
      length(band) == 1 &&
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
  ui <- shiny::fluidPage(
    if (n > 1L) {
      shiny::tags$script(shiny::HTML("
        document.addEventListener('keydown', function(e) {
          if (e.altKey || e.ctrlKey || e.metaKey || e.shiftKey) return;
          const focus = 'input,textarea,select,button,[contenteditable]';
          if (e.target.closest(focus)) return;
          const keys = {ArrowLeft:'prev', ArrowRight:'nextSlot', ' ':'play'};
          const control = keys[e.key];
          if (control) {
            e.preventDefault();
            document.getElementById(control).click();
          }
        });"))
    },
    shiny::tags$head(shiny::tags$style(shiny::HTML(
      "
      body {background:#f2f6f7;color:#14374c;font-family:system-ui,sans-serif}
      .container-fluid {max-width:1450px;padding:24px 32px}
      .hvhead {padding:19px 24px;color:#fff;background:#123b51;
               border-radius:8px;
               margin-bottom:18px;border-left:7px solid #35bfa6}
      .hvhead h2 {margin:0 0 5px;font-size:23px;font-weight:650}
      .hvhead p {margin:0;color:#d4eef5} .btn {padding:9px 14px}
      #play {background:#006c61;color:white;border-color:#006c61}
      #state {font-size:12px;line-height:1.55;white-space:pre-wrap;
         overflow-wrap:anywhere;border:1px solid #c8dce2;background:#fff}
      .shiny-plot-output {background:#fff;border-radius:8px;overflow:hidden}
      .shiny-input-container {margin-top:12px} #spectrum {margin-top:14px}
      .well {background:white;border:1px solid #c8dce2;box-shadow:none}
    "
    ))),
    shiny::tags$div(
      class = "hvhead",
      shiny::h2("hypervideoR  /  Spectral recording"),
      shiny::p(
        paste0(
          "CTTIR     /     Recorded measurements     /     ",
          "Native signal and quality"
        )
      )
    ),
    shiny::p("Native diagnostic view. Select a pixel to inspect its spectrum."),
    shiny::fluidRow(
      shiny::column(
        4,
        if (n > 1L) {
          shiny::tagList(
            shiny::actionButton("prev", "Previous"),
            shiny::actionButton("play", "Play / pause"),
            shiny::actionButton("nextSlot", "Next"),
            shiny::sliderInput("position", "Original slot", 1, n, 1, step = 1)
          )
        },
        shiny::numericInput("band", "Native band", i, 1, x$shape[3], 1),
        shiny::checkboxInput("qc", "Show quality overlay", FALSE),
        shiny::verbatimTextOutput("state"),
        shiny::plotOutput("spectrum", height = 230)
      ),
      shiny::column(
        8,
        shiny::plotOutput("frame", click = "pixel", height = 560)
      )
    )
  )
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
      if (!is.finite(dt) || dt <= 0 || dt > max_gap || f$break_before[j + 1]) {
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
    block <- shiny::reactive({
      pos()
      shiny::req(
        input$band >= 1,
        input$band <= x$shape[3],
        input$band == floor(input$band)
      )
      hv_view(cursor, rows = rr, cols = cc, bands = input$band)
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
      v <- matrix(b$values, length(rr), length(cc))
      z <- 1L + round(255 * pmax(0, pmin(1, (v - limits[1]) / diff(limits))))
      colour <- grDevices::hcl.colors(256, "Viridis")[z]
      colour[!is.finite(v)] <- "#ce267b"
      if (isTRUE(input$qc)) {
        colour[b$valid %in% FALSE] <- "#ce267b"
        colour[is.na(b$valid)] <- "#969fa2"
      }
      graphics::par(mar = c(1, 1, 3, 1))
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
      graphics::title(main = paste("Slot", pos(), " / band", input$band))
    })
    output$spectrum <- shiny::renderPlot({
      pos()
      p <- pixel()
      b <- hv_view(cursor, rows = rr[p[1]], cols = cc[p[2]])
      nm <- all(is.finite(b$bands$wavelength))
      axis <- if (nm) b$bands$wavelength else b$bands$native_index
      graphics::par(mar = c(4, 4, 1, 1))
      graphics::plot(
        axis,
        as.numeric(b$values),
        type = "b",
        cex = .65,
        col = "#146780",
        lwd = 2,
        ylim = limits,
        xlab = if (nm) "Wavelength (nm)" else "Band",
        ylab = "Native value"
      )
      graphics::abline(v = axis[input$band], col = "#ce267b")
    })
  }
  shiny::shinyApp(ui, server)
}
