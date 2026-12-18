\name{hv_register}
\alias{hv_register}
\alias{hv_sync}
\alias{hv_track}
\alias{hv_proposal}
\title{Spectral registration}
\description{
Fit an affine map or monotone clock calibration with independent holdout controls. The conservative integer translation tracker requires continuous observations. Give max_gap in seconds to stop before comparing patches across a long interval. The default Inf imposes no extra elapsed limit. Missing observations, clock resets and acquisition boundaries always break a track. Flat, ambiguous, unsupported, boundary or inconsistent matches stop propagation. Use a new seed after loss. Treat every match as a proposal. Proposal identifiers replace slash delimiters with colons for transport and retain the original source frame key. Review the transform before calling the annotation importer. Do not equate image matching with sensor calibration.
}
\usage{
hv_register(from, to, holdout, tolerance)
hv_sync(from, to, holdout, tolerance, query = from)
hv_track(block, rows, cols, band, radius = 5L, min_score = 0.85,
    min_margin = 0.03, policy = c("strict", "exploratory"), max_gap = Inf)
hv_proposal(block, track, slot, roi, layer, track_id, verified = FALSE)
}
\arguments{
\item{from}{Finite source landmarks (a two-column matrix) or ordered clock anchors.}
\item{to}{Corresponding spatial targets or observations of the second clock.}
\item{holdout}{Independent one-based anchor indices reserved for diagnostics.}
\item{tolerance}{Maximum allowed held-out error in target units.}
\item{query}{Source clock times to map. Values outside observed support return NA.}
\item{block}{A bounded hv_block produced by hv_read_block.}
\item{rows}{One-based row indices.}
\item{cols}{One-based column indices.}
\item{band}{One measured band position. Use an endpoint-independent structural feature for tracking.}
\item{radius}{Integer search radius in pixels. An optimum on its boundary is rejected.}
\item{min_score}{Minimum patch correlation.}
\item{min_margin}{Minimum separation from the runner-up.}
\item{policy}{Strict evidence by default. Where supported, explicitly request exploratory diagnostics or native-only descriptive support for stored instrument data.}
\item{max_gap}{Maximum interval in seconds for continuous integration or replay.}
\item{track}{An unchanged tracking result. Recompute tracks made before seed binding.}
\item{slot}{One original one-based slot. For hv_seek an exact original frame key is also supported.}
\item{roi}{An annotation ROI expressed in the block-local seed grid.}
\item{layer}{Annotation layer.}
\item{track_id}{Pseudonymous trajectory key.}
\item{verified}{TRUE only after independent verification of the coordinate mapping.}
}
\value{
A fitted mapping with residuals, a slot table of proposed displacements or a pair of records and transforms for hyperannotatR.
}
\examples{
points <- rbind(c(0, 0), c(5, 0), c(0, 6), c(2, 3))
target <- sweep(points, 2, c(2, -1), '+')
hv_register(points, target, holdout = 4, tolerance = .1)$matrix
clock <- hv_sync(0:4, 0:4 + .05, holdout = 3, tolerance = .001,
                 query = c(1, 2.5, 9))
clock$mapped
}
