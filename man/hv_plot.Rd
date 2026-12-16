\name{hv_plot}
\alias{hv_plot}
\title{Inspect a spectral recording with fixed limits}
\description{
Compare native frames, inspect an ordered band by slot map or trace the
eligible regional mean over measured time. The frame strip preserves cell
aspect on the selected array grid. The map uses equal spacing between
selections even for irregular slots or bands. Magenta indicates excluded
support. Grey denotes unknown validity or a failed coverage test involving
unknown pixels. Shading in a trajectory marks unsupported intervals.
}
\usage{
hv_plot(block, view = c("frames", "time_band", "trajectory"), limits,
        band = 1L, slots = NULL, weights = NULL, coverage = 1,
        max_gap = NULL)
}
\arguments{
\item{block}{An in-memory spectral block from \code{hv_read_block()}.}
\item{view}{A filmstrip, a band by slot map, or an elapsed-time series.}
\item{limits}{Two increasing finite values in the units of the block. Values
outside the display range are clipped only in the figure.}
\item{band}{One one-based block position for the strip or trajectory.}
\item{slots}{One to four block positions for the filmstrip. The default
shows first, middle and last positions. Captions show original slots.}
\item{weights}{For analysis views, a fractional coverage matrix or one
matrix per slot, as in \code{hv_roi_series()}. Defaults to the entire grid.}
\item{coverage}{Minimum eligible fraction of requested area. Only strict
support is used.}
\item{max_gap}{Required for trajectories. Largest permitted time interval
in seconds. Use a positive finite number.}
}
\value{
Invisibly, the displayed frame rows, a list containing band by slot
matrices \code{value} and \code{valid} with \code{bands} and \code{frames},
or a list containing the regional \code{series} and \code{event} summary.
}
\examples{
h <- hv_open(hv_example())
b <- hv_read_block(h, rows = 28:36, cols = 36:44)
hv_close(h)
hv_plot(b, "time_band", c(0, 700))
z <- hv_plot(b, "trajectory", c(0, 700), band = 7, max_gap = .25)
z$event$duration
}
