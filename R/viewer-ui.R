.viewer_ui <- function(x, limits, i, n, rr, cc) {
  asset <- function(name) {
    system.file("branding", name, package = "hypervideoR", mustWork = TRUE)
  }
  logo <- readLines(asset("logo-dark.svg"), warn = FALSE)
  ramp <- paste(grDevices::hcl.colors(32, "Viridis"), collapse = ",")
  layout <- paste(length(rr), "rows  / ", length(cc), "columns  / ",
                  x$shape[3], "bands")
  tag <- shiny::tags
  shiny::fluidPage(
    title = "hypervideoR | Spectral replay",
    theme = bslib::bs_theme(
      version = 5, bootswatch = "flatly", primary = "#1565c0",
      secondary = "#49647a", base_font = "system-ui",
      `web-font-path` = FALSE
    ),
    shiny::includeCSS(asset("hsi-app.css")),
    shiny::includeCSS(asset("viewer.css")),
    if (n > 1L) {
      tag$script(shiny::HTML("
        document.addEventListener('keydown', function(e) {
          if (e.altKey || e.ctrlKey || e.metaKey || e.shiftKey) return;
          const focus = 'input,textarea,select,button,summary,' +
            '[contenteditable]';
          if (e.target.closest(focus)) return;
          const keys = {ArrowLeft:'prev', ArrowRight:'nextSlot', ' ':'play'};
          const control = keys[e.key];
          if (control) {
            e.preventDefault();
            document.getElementById(control).click();
          }
        });"))
    },
    tag$header(
      class = "cttir-hsi-bar",
      shiny::HTML(paste(logo[-1], collapse = "\n")),
      tag$div(
        class = "cttir-hsi-title", "hypervideoR", tag$small("Spectral replay")
      ),
      tag$span(class = "hv-source", layout)
    ),
    tag$main(
      class = "hv-main",
      tag$div(
        class = "hv-context",
        tag$div(role = "status", shiny::textOutput("summary")),
        bslib::input_dark_mode(id = "dark")
      ),
      tag$section(
        class = "card hv-control",
        if (n > 1L) {
          tag$div(
            class = "hv-buttons",
            shiny::actionButton("prev", "Previous"),
            shiny::actionButton("play", "Play", class = "btn-primary"),
            shiny::actionButton("nextSlot", "Next")
          )
        } else {
          tag$strong("Single observation")
        },
        if (n > 1L) {
          shiny::sliderInput("position", "Original slot", 1, n, 1, step = 1)
        } else {
          tag$span(layout)
        },
        shiny::numericInput("band", "Native band", i, 1, x$shape[3], 1),
        shiny::checkboxInput(
          "qc", "Quality overlay", any(x$frames$frame_flags %in% 0)
        )
      ),
      tag$div(
        class = "hv-grid",
        tag$section(
          class = "card hv-panel",
          tag$div(
            class = "card-header", "Native frame", shiny::textOutput("wave")
          ),
          shiny::plotOutput(
            "frame", click = "pixel", height = "396px"
          ),
          tag$div(
            class = "hv-key", limits[1],
            tag$span(
              class = "hv-ramp",
              style = paste0("background:linear-gradient(90deg,", ramp, ")")
            ),
            limits[2], "native",
            tag$span(tag$i(style = "background:#ce267b"), "Excluded"),
            tag$span(tag$i(style = "background:#969fa2"), "Unknown")
          )
        ),
        tag$section(
          class = "card hv-panel hv-aside",
          tag$div(
            class = "card-header", "Pixel spectrum", shiny::textOutput("where")
          ),
          shiny::plotOutput("spectrum", height = "248px"),
          shiny::uiOutput("support")
        )
      ),
      tag$p(
        class = "hv-hint", "Click the frame to inspect a pixel.",
        "The spectrum connects eligible bands only.",
        if (n > 1L) {
          "Use left and right arrows to step or space to play and pause."
        }
      ),
      tag$details(
        tag$summary("Frame identity and acquisition details"),
        shiny::verbatimTextOutput("state")
      )
    )
  )
}
