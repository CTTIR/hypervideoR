\name{hv_roi_series}
\alias{hv_roi_series}
\alias{hv_events}
\title{Spectral trajectories}
\description{
Weight signal values by visible area. The median describes included pixel values without fractional weighting. Event summaries require one sequence and clock when those identifiers are available. Strict summaries exclude unknown support. Explicit exploratory summaries retain finite unknowns with counts. A trapezoid contributes only within an ordered, contiguous and qualified interval. Report excluded duration, crossing brackets, unresolved endpoints and support alongside every estimate.
}
\usage{
hv_roi_series(block, weights, band, coverage = 1, policy = c("strict", "exploratory"))
hv_events(series, max_gap, threshold = NULL, baseline = NULL)
}
\arguments{
\item{block}{A bounded hv_block produced by hv_read_block.}
\item{weights}{Native fractional coverage matrix or one such matrix per slot in a 3D array.}
\item{band}{One measured band position. Use an endpoint-independent structural feature for tracking.}
\item{coverage}{Minimum admissible fraction of requested area.}
\item{policy}{Strict evidence or explicitly exploratory diagnostics.}
\item{series}{Chronological output of hv_roi_series.}
\item{max_gap}{Maximum interval in seconds for continuous integration or replay.}
\item{threshold}{Optional rising crossing level. No interpolation is assumed.}
\item{baseline}{Optional inclusive initial time interval in seconds. Use observed endpoints starting at the first observation with full support. Its sample mean is subtracted.}
}
\value{
A per-frame table with weighted summaries and support or a list of duration, area, mean, crossing evidence and censoring status.
}
\examples{
scene <- array(1:24, c(2, 3, 1, 4))
src <- hv_source(scene, ticks = c(0, 71, 143, 214))
hv_frame_index(src)
reader <- hv_open(src)
hv_read_block(reader, slots = c(4, 1), cols = 1)$values
hv_close(reader)
}
