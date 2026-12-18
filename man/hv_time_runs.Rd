\name{hv_time_runs}
\alias{hv_time_runs}
\title{Spectral continuity}
\description{
Plan contiguous selections before reading spectral windows. Supply an indexed sequence, an open reader or an ordered block. Keep only present, timed slots. Require zero frame flags including the original word when stored separately. Set flags to 'retain' to inspect the capture clock regardless of frame warnings. Start a new run at a slot discontinuity, a clock change, a duplicate or reversed time, a segment boundary or an interval longer than max_gap. Equality counts as continuous. For subtraction roundoff the allowance is four machine epsilons times the larger absolute endpoint, capped at one ten-billionth of max_gap. Each candidate still requires independent checks of pixel and band support, quantity, spatial correspondence and study design. For recorded Cubert sessions, inspect the intended reconstruction before interpreting its flags.
}
\usage{
hv_time_runs(x, max_gap, min_frames = 2L, flags = c("clear", "retain"))
}
\arguments{
\item{x}{A sequence descriptor, open reader or ordered block.}
\item{max_gap}{Maximum interval in seconds for continuous integration or replay.}
\item{min_frames}{Minimum observations in a candidate run, at least two.}
\item{flags}{By default require clear frame words. Use 'retain' for timing diagnostics including warnings and unknown frame quality.}
}
\value{
A list with runs, slots, source, settings and a revision digest. The runs table includes short runs, even isolated observations. Use first_slot and last_slot as inclusive original slot bounds. Duration in seconds spans the first and last capture. Candidate means sufficient length under the requested screen. The slots ledger retains every frame key and records the frame_status, reason for starting or continuing a run or excluding a slot, and run number (missing for excluded slots). The source is the sequence interpretation or block product digest. No samples are read from disk, interpolated or calibrated.
}
\examples{
x <- hv_example(gap = TRUE)
screen <- hv_time_runs(x, max_gap = .25, min_frames = 4)
screen$runs
screen$slots[8:10, c('slot', 'time', 'reason', 'run')]
}
