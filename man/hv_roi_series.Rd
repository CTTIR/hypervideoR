\name{hv_roi_series}
\alias{hv_roi_series}
\alias{hv_events}
\title{Spectral trajectories}
\description{
Weight signal values by visible area. The median describes included pixel values without fractional weighting. Event summaries require one sequence and clock when those identifiers are available. Strict summaries exclude unknown support. Explicit exploratory summaries retain finite unknowns with counts. A trapezoid contributes only within an ordered, contiguous and qualified interval. Report excluded duration, crossing brackets, unresolved endpoints and support alongside every estimate.
}
\usage{
hv_roi_series(block, weights, band, coverage = 1, policy = c("strict",
    "exploratory"))
hv_events(series, max_gap, threshold = NULL, baseline = NULL)
}
\arguments{
\item{block}{A bounded hv_block produced by hv_read_block.}
\item{weights}{Native fractional coverage matrix. hv_roi_series also accepts one such matrix per slot in a 3D array.}
\item{band}{One measured band position. Use an endpoint-independent structural feature for tracking.}
\item{coverage}{Minimum requested area fraction for regions or elapsed response time fraction for maps.}
\item{policy}{Strict evidence by default. Where supported, explicitly request exploratory diagnostics or native-only descriptive support for stored instrument data.}
\item{series}{Chronological regional summary. hv_validate_series requires an intact hv_track_series result.}
\item{max_gap}{Maximum interval in seconds for continuous integration or replay.}
\item{threshold}{Optional rising crossing level. No interpolation is assumed.}
\item{baseline}{Inclusive initial time interval in seconds with observed endpoints. Its sample mean is subtracted. Required for maps and optional for hv_events.}
}
\value{
A per-frame table with weighted summaries and support or a list of duration, area, mean, crossing evidence and censoring status.
}
\examples{
h <- hv_open(hv_example(gap = TRUE))
b <- hv_read_block(h, rows = 28:36, cols = 36:44, bands = 7)
hv_close(h)
s <- hv_roi_series(b, matrix(1, 9, 9), band = 1)
event <- hv_events(s, max_gap = .25, threshold = 400)
event[c('crossing', 'duration', 'excluded_duration')]
}
