\name{hv_example}
\alias{hv_example}
\title{A deterministic moving spectral target}
\description{
Simulate a textured target with a separate wavelength-selective pulse.
The centre moves one column to the right per observation from row 32,
column 32. The 480 nm image contains no pulse. The pulse peaks at 600 nm
in slot 9. Native values have no physical calibration. The top left and
bottom right corners contain small patches of unknown and excluded pixels.
}
\usage{
hv_example(gap = FALSE)
}
\arguments{
\item{gap}{Mark the central slot missing while retaining its clock tick.}
}
\value{
An in-memory source with 64 rows, 96 columns, 17 bands and 17 slots.
The intervals alternate between 180 and 220 milliseconds.
}
\examples{
x <- hv_example(gap = TRUE)
hv_segments(x)
h <- hv_open(x)
b <- hv_read_block(h, bands = 1)
hv_close(h)
hv_track(b, 25:39, 25:39, 1, radius = 3)[c("slot", "dx", "visibility")]
}
