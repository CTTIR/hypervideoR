\name{hv_source}
\alias{hv_source}
\alias{hv_validate}
\alias{hv_frame_index}
\alias{hv_manifest}
\alias{hv_time_axis}
\alias{hv_segments}
\alias{hv_capabilities}
\title{Spectral index}
\description{
Index measured slots with original identity, capture clock and validity. An isolated scan has no elapsed time. Supply explicit evidence for any physical conversion. A source descriptor is immutable. Different file interpretations have distinct digests. Native inspection stays available with incomplete metadata.
}
\usage{
hv_source(manifest, stream = "cube", profile = list(), ticks = NULL,
    tick_seconds = 0.001, vendor_id = NULL, quality = NULL, frame_flags = NULL,
    quantity = NULL, wavelengths = NULL, band_valid = NULL, states = NULL,
    clock_id = NULL, acquisition_id = NULL, source_sha256 = NULL,
    mode = c("stored", "raw", "reflectance"))
hv_validate(x, purpose = c("inspect", "physical", "time"), policy = c("strict",
    "exploratory"))
hv_frame_index(x)
hv_manifest(x)
hv_time_axis(x)
hv_segments(x)
hv_capabilities()
}
\arguments{
\item{manifest}{A numeric row, column, band, optional slot array or local SpecCube or Cubert file path.}
\item{stream}{One named image stream. Auxiliary channels can be requested separately.}
\item{profile}{A TIVITA declaration or tivis_profile. For Cubert an optional list with verified gain and evidence string.}
\item{ticks}{Non-negative integer tick values. Use decimal strings for large epochs.}
\item{tick_seconds}{Duration of one source clock tick in seconds.}
\item{vendor_id}{Original ID strings, which may repeat.}
\item{quality}{Optional native integer quality codes by row, column and slot.}
\item{frame_flags}{One measurement word per slot. Missing quality remains unknown.}
\item{quantity}{Encoding list with domain, physical unit, scalar gain, offset and applied state.}
\item{wavelengths}{Positive finite band centres in nm or NA for unknown centres. An explicit TIVITA evidence label of nominal stores centres in nominal_nm, while unavailable withholds the axis.}
\item{band_valid}{Logical band by slot matrix.}
\item{states}{One state per slot, present, missing, error or unavailable.}
\item{clock_id}{Declared continuity group per slot.}
\item{acquisition_id}{Acquisition identifier. Defaults to the content digest.}
\item{source_sha256}{Optional expected file digest.}
\item{mode}{Read stored channels or explicitly request raw or reflectance reconstruction.}
\item{x}{A sequence descriptor or, for inspection, an open reader.}
\item{purpose}{Validation objective.}
\item{policy}{Strict evidence by default. Where supported, explicitly request exploratory diagnostics or native-only descriptive support for stored instrument data.}
}
\value{
A source descriptor, JSON inspection manifest without pixels or handles, a validation result, a slot table, elapsed seconds, a segment table or runtime availability by feature. Loading a namespace never qualifies a device.
}
\examples{
x <- hv_source(array(1:24, c(2, 3, 1, 4)), ticks = c(0, 71, 143, 214))
hv_frame_index(x)[c('slot', 'time', 'state')]
hv_segments(x)
}
