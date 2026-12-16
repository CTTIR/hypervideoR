\name{hv_open}
\alias{hv_open}
\alias{hv_close}
\alias{hv_read_block}
\alias{hv_walk}
\alias{hv_channel}
\title{Spectral access}
\description{
Open a descriptor in the current process. The resolver is separate from the descriptor. Read windows with arbitrary selector order and repetitions. Pixel centres are zero-based in the returned transform. Nonuniform selections use explicit axis maps. FALSE denotes a known exclusion and NA denotes unverified support. The original acquisition and image words have separate meanings.
}
\usage{
hv_open(x, resolver = NULL, budget_bytes = 256 * 1024^2)
hv_close(h)
hv_read_block(h, slots = NULL, rows = NULL, cols = NULL, bands = NULL, space = c("storage",
    "display"), values = c("native", "physical"), policy = c("strict", "exploratory"),
    budget_bytes = NULL)
hv_walk(h, FUN, slots = NULL, ...)
hv_channel(h, slot, key, rows = NULL, cols = NULL, bands = NULL)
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
\item{policy}{Strict evidence or explicitly exploratory diagnostics.}
\item{FUN}{A callback receiving one block. Return FALSE to cancel.}
\item{...}{Additional block selection arguments.}
\item{slot}{One original one-based slot. For hv_seek an exact original frame key is also supported.}
\item{key}{A typed auxiliary channel name.}
}
\value{
An open handle, an invisible close result, a spectral block, iteration count or typed channel result. Block values and joint validity use row, column, band, slot order. Original slot rows are in selection order.
}
\examples{
scene <- array(1:24, c(2, 3, 1, 4))
src <- hv_source(scene, ticks = c(0, 71, 143, 214))
hv_frame_index(src)
reader <- hv_open(src)
hv_read_block(reader, slots = c(4, 1), cols = 1)$values
hv_close(reader)
}
