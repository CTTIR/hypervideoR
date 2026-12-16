\name{hv_calibration_audit}
\alias{hv_calibration_audit}
\alias{hv_quality_layout}
\alias{hv_reference_block}
\alias{hv_validate_calibration}
\title{Check recorded reference evidence and read a calibrated scan window}
\description{
Inspect a Cubert session or TIVITA acquisition. Align a stored Cubert
quality plane only after independent verification. Read fractional
reflectance with standard uncertainties under an external TIVITA protocol.
}
\usage{
hv_calibration_audit(h, slots = NULL, verify_content = FALSE)

hv_quality_layout(x, source_sha256, evidence)

hv_reference_block(h, reference, certificate, materials, uncertainty,
  rows = NULL, cols = NULL, bands = NULL,
  space = c("storage", "display"))

hv_validate_calibration(block, expected = NULL)
}
\arguments{
\item{h}{Open reader for one instrument source, cube stream only.}
\item{slots}{One-based stored slot numbers. Duplicates are inspected once.}
\item{verify_content}{Compare decoded Cubert reference content as well as
metadata. May require substantial time and memory.}
\item{x}{Stored Cubert cube descriptor before a layout declaration.}
\item{source_sha256}{Independent SHA-256 pin for the verified acquisition.}
\item{evidence}{Identifier for the independent review of the stored quality grid.}
\item{reference}{A scale or pair binding from \code{tivis.r::tivis_reference()}.}
\item{certificate}{Path to the externally reviewed CSV used for that binding.}
\item{materials}{Same named paths as for the binding. The file named
\code{protocol} must contain a UTF-8 JSON object of at most 1 MiB.}
\item{uncertainty}{Named list of positive standard uncertainties in native
units, one array per input matching the requested rows, columns and bands.
Use \code{signal} for scale and \code{signal}, \code{dark}, \code{white}
for pair. No recycling.}
\item{rows,cols,bands}{One-based positions. Use increasing unique bands.}
\item{space}{Choose storage coordinates or a matching declared orientation.}
\item{block}{An intact result of \code{hv_reference_block()}.}
\item{expected}{Optional independently retained product digest.}
}
\details{
Processing capability cannot establish quantitative suitability. Inspection
does not modify data. On independently confirmed column-major quality grids,
\code{hv_quality_layout()} changes the descriptor and cache identity.
For the full original SDK matrix q the corresponding plane is
\code{t(matrix(as.vector(q), ncol(q), nrow(q)))}.
Apply the mapping on the full grid before cropping. Spectral values and
the explicit auxiliary channel returned by \code{hv_channel()} stay in
original SDK order. Never generalise the mapping to a different file,
derived plane or camera from a single match.

Open the original TIVITA scan without a scale or axis. A reference window
requires matched clear acquisition logs, binary spatial evidence, valid
axis uncertainties and a reviewed protocol pinned by the certificate.
Require scalar strings \code{id}, \code{evidence}, \code{uncertainty_evidence},
\code{independent = true} and a positive \code{max_uncertainty} in fractions.
For multiplier g and delivered value X, the independent first-order
standard uncertainty is \eqn{\sqrt{(g u_X)^2 + (X u_g)^2}}.
Negative estimates are excluded. Values above one are counted without clipping.

A linear raw pair additionally requires the protocol fields of
\code{hyperspectR::hs_reference_calibrate()}, a verified positive effective
\code{gain} and \code{panel}, a JSON array with one record per native band.
Use numeric fields \code{wavelength}, \code{reflectance} and \code{std} in
that order. Supply response-weighted factors and their fractional standard
uncertainties. The reader checks the analog and digital settings separately.
No raw pair is inferred from reflectance exports. Use small windows.

Report shared scale, dark or panel errors separately when summarising
multiple observations. Band-centre uncertainty is stored in nm and requires
a separate spectral model for propagation. Neither file integrity nor an
ordinary quality code establishes the validity of the supplied protocol.
}
\value{
An audit list or a new descriptor. The reference reader returns an
\code{hv_block} with a four-dimensional \code{uncertainty} array matching
\code{values}, external spatial support, original missing quality words,
and a calibration record in provenance. Save the product digest separately.
The validator returns invisible TRUE or raises an error.
}
\examples{
\dontrun{
x <- hv_source("sample_SpecCube.dat")
h <- hv_open(x, "sample_SpecCube.dat")
hv_calibration_audit(h)
b <- hv_reference_block(h, ref, certificate, paths, errors,
  rows = 1:8, cols = 1:8, bands = 1:3)
hv_validate_calibration(b)
hv_close(h)
}
}
