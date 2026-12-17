\name{hv_track_series}
\alias{hv_track_series}
\alias{hv_validate_series}
\alias{hv_response_map}
\alias{hv_validate_response}
\title{Spectral response}
\description{
Translate a nonempty seed mask inside a structural patch using proposed integer offsets. Choose an independent outcome band. A distinct native index alone cannot establish independence. The series inherits the tracking policy. A lost match or a clock gap stops propagation until a new seed is supplied. Offsets are hypotheses requiring independent review. No observations are automatically accepted. Maps instead measure fixed positions on the selected grid. Require one ordered clock and a complete initial baseline at each location. Starting at the final baseline sample, integrate change from the sample mean using only adjacent supported trapezoids with no segment, slot or time gap. The denominator for coverage is the full elapsed span from the last baseline sample to the final slot. Unknown samples count only with explicit exploratory policy. Conditional native support never allows that policy. No spatial registration, calibration, uncertainty propagation or physiological interpretation is implied. Integrity checks detect accidental changes but cannot authenticate a source.
}
\usage{
hv_track_series(block, track, weights, band, max_gap, coverage = 1)
hv_validate_series(series, expected = NULL)
hv_response_map(block, band, baseline, max_gap, coverage = 1, policy = c("strict",
    "exploratory"))
hv_validate_response(map, expected = NULL)
}
\arguments{
\item{block}{A bounded hv_block produced by hv_read_block.}
\item{track}{An unchanged tracking result. Recompute tracks made before seed binding.}
\item{weights}{Native fractional coverage matrix. hv_roi_series also accepts one such matrix per slot in a 3D array.}
\item{band}{One measured band position. Use an endpoint-independent structural feature for tracking.}
\item{max_gap}{Maximum interval in seconds for continuous integration or replay.}
\item{coverage}{Minimum requested area fraction for regions or elapsed response time fraction for maps.}
\item{series}{Chronological regional summary. hv_validate_series requires an intact hv_track_series result.}
\item{expected}{Optional required product digest from the original block.}
\item{baseline}{Inclusive initial time interval in seconds with observed endpoints. Its sample mean is subtracted. Required for maps and optional for hv_events.}
\item{policy}{Strict evidence by default. Where supported, explicitly request exploratory diagnostics or native-only descriptive support for stored instrument data.}
\item{map}{Intact hv_response_map result.}
}
\value{
A regional time series with proposed offsets, motion state, support and analysis metadata, invisible TRUE after successful validation, or a fixed-grid map of matrices. Map fields include baseline, signed area in input units times seconds, duration in seconds, time-weighted mean change, largest signed change and earliest observed peak_time in source seconds. Only endpoints of qualifying intervals can be peaks. With no supported interval or insufficient coverage, response estimates are missing. Duration, coverage, valid and unknown counts remain available. Analysis metadata, frames and geometry accompany the matrices.
}
\examples{
h <- hv_open(hv_example())
b <- tryCatch(hv_read_block(h, bands = c(1, 7)), finally = hv_close(h))
track <- hv_track(b, 25:39, 25:39, 1, radius = 3)
w <- matrix(0, 64, 96)
w[28:36, 28:36] <- 1
s <- hv_track_series(b, track, w, 2, max_gap = .25)
hv_validate_series(s, b$provenance$product)
hv_events(s, .25)$duration
m <- hv_response_map(b, 2, b$frames$time[c(1, 3)], max_gap = .25)
hv_validate_response(m, b$provenance$product)
m$peak_time[32, 40]
}
