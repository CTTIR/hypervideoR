\name{hv_playhead}
\alias{hv_playhead}
\alias{hv_view}
\alias{hv_seek}
\alias{hv_viewer}
\title{Spectral playback}
\description{
Seek by original frame key or one-based slot, suppress stale results and show diagnostic native bands, flag overlays, and a linked pixel spectrum. Only eligible pixel values are joined across adjacent bands. Magenta and grey points show excluded and unresolved values. Viewer controls use measured frame intervals and pause at discontinuities. Use the left and right arrow keys to step and space to play or pause outside input controls. Actual playback can be slower than acquisition. Keep the reader open for the life of the application.
}
\usage{
hv_playhead(h)
hv_view(p, ticket = NULL, ...)
hv_seek(p, slot)
hv_viewer(h, limits, rows = NULL, cols = NULL, band = 1L, max_gap = Inf,
    policy = c("strict", "native"))
}
\arguments{
\item{h}{An open process-local reader.}
\item{p}{A playhead tied to an open reader.}
\item{ticket}{Revision returned by hv_seek, or NULL for current.}
\item{...}{Additional block selection arguments.}
\item{slot}{One original one-based slot. For hv_seek an exact original frame key is also supported.}
\item{limits}{Two fixed native display limits. Values outside are clipped only for presentation.}
\item{rows}{One-based row indices.}
\item{cols}{One-based column indices.}
\item{band}{One measured band position. Use an endpoint-independent structural feature for tracking.}
\item{max_gap}{Maximum interval in seconds for continuous integration or replay.}
\item{policy}{Strict evidence by default. Where supported, explicitly request exploratory diagnostics or native-only descriptive support for stored instrument data.}
}
\value{
A process-local cursor, selected hv_block, invisible request ticket or Shiny application.
}
\examples{
h <- hv_open(hv_example())
p <- hv_playhead(h)
ticket <- hv_seek(p, 9)
hv_view(p, ticket, rows = 32, cols = 40, bands = 7)$values
if (interactive() && hv_capabilities()$linked[5]) {
  shiny::runApp(hv_viewer(h, c(0, 700), band = 7, max_gap = .25))
}
hv_close(h)
}
