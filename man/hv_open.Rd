\name{hv_open}
\alias{hv_open}
\alias{hv_close}
\alias{hv_read_block}
\alias{hv_walk}
\alias{hv_channel}
\alias{hv_quality_report}
\alias{hv_validate_block}
\title{Spectral access}
\description{
Open a descriptor in the current process. hv_validate_block returns invisible TRUE after checking structure, available evidence and the optional expected product key. Native reads bind values and coordinates to the support record. Re-read native blocks made before this check. A self-consistency check cannot authenticate an external source. The resolver is separate from the descriptor. Read windows with arbitrary selector order and repetitions. Pixel centres are zero-based in the returned transform. Nonuniform selections use explicit axis maps. FALSE denotes a known exclusion and NA denotes unverified support. The original acquisition and image words have separate meanings. For stored instrument cubes only, policy = 'native' permits descriptive statistics in native units using cuvis_quality or tivis_numeric_support. Cubert requires eligible frame flags and zero pixel words. TIVITA reports finite delivered samples and retains the log context. This opt-in rule never establishes calibration. Use the default strict filter on these blocks for tracking and regional summaries. Inspect support_reason and retain the original quality evidence.
}
\usage{
hv_open(x, resolver = NULL, budget_bytes = 256 * 1024^2)
hv_close(h)
hv_read_block(h, slots = NULL, rows = NULL, cols = NULL, bands = NULL,
    space = c("storage", "display"), values = c("native", "physical"),
    policy = c("strict", "exploratory", "native"), budget_bytes = NULL)
hv_walk(h, FUN, slots = NULL, ...)
hv_channel(h, slot, key, rows = NULL, cols = NULL, bands = NULL)
hv_quality_report(block)
hv_validate_block(block, expected = NULL)
}
\arguments{
\item{x}{A sequence descriptor or, for inspection, an open reader.}
\item{resolver}{Local path or function resolving a content digest to a path. Supply a list for a scan series.}
\item{budget_bytes}{Selection allocation guard in bytes. Native SDK working memory is additional.}
\item{h}{An open process-local reader.}
\item{slots}{Original one-based slot indices in request order.}
\item{rows}{One-based row indices.}
\item{cols}{One-based column indices.}
\item{bands}{One-based native band positions.}
\item{space}{Storage or declared display coordinates.}
\item{values}{Stored encoding or one documented physical conversion.}
\item{policy}{Strict evidence by default. Where supported, explicitly request exploratory diagnostics or native-only descriptive support for stored instrument data.}
\item{FUN}{A callback receiving one block. Return FALSE to cancel.}
\item{...}{Additional block selection arguments.}
\item{slot}{One original one-based slot. For hv_seek an exact original frame key is also supported.}
\item{key}{A typed auxiliary channel name.}
\item{block}{A bounded hv_block produced by hv_read_block.}
\item{expected}{Optional required product digest from the original block.}
}
\value{
An open handle, an invisible close result, a spectral block, iteration count or typed channel result. Block values and joint validity use row, column, band, slot order. Original slot rows are in selection order. The quality report counts pixel words separately from included, excluded and unresolved band samples per request.
}
\examples{
x <- hv_source(array(1:24, c(2, 3, 1, 4)))
h <- hv_open(x)
b <- hv_read_block(h, slots = c(4, 1), cols = 1)
hv_close(h)
b$frames$slot
b$values
}
