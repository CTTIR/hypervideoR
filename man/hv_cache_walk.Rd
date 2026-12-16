\name{hv_cache_walk}
\alias{hv_cache_walk}
\title{Spectral cache}
\description{
Read one slot at a time, retaining verified HDF5 chunks in the dedicated hypervideoR-v1 subdirectory. Evict older committed files first. The reader budget bounds the selection and HDF5 checks. The callback still receives every requested slot after resumption. Use idempotent outputs. Reconstructed sources with unresolved references refuse caching. A stale lock requires manual inspection after the writer exits. A failed operation can leave extra staged bytes. Use local storage and one writer per directory.
}
\usage{
hv_cache_walk(h, directory, FUN, slots = NULL, rows = NULL, cols = NULL, bands = NULL,
    space = c("storage", "display"), values = c("native", "physical"), policy = c("strict",
        "exploratory"), disk_bytes = 1024^3)
}
\arguments{
\item{h}{An open process-local reader.}
\item{directory}{Existing trusted private directory for disposable data.}
\item{FUN}{A callback receiving one block. Return FALSE to cancel.}
\item{slots}{Original one-based slot indices in request order.}
\item{rows}{One-based row indices.}
\item{cols}{One-based column indices.}
\item{bands}{One-based native band positions.}
\item{space}{Storage or declared display coordinates.}
\item{values}{Stored encoding or one documented physical conversion.}
\item{policy}{Strict evidence or explicitly exploratory diagnostics.}
\item{disk_bytes}{Maximum bytes of committed blocks after a successful operation. Allow extra room for one staged block.}
}
\value{
A receipt with original slot, cache key, reuse flag and committed bytes up to cancellation.
}
\examples{
scene <- array(1:24, c(2, 3, 1, 4))
src <- hv_source(scene, ticks = c(0, 71, 143, 214))
hv_frame_index(src)
reader <- hv_open(src)
hv_read_block(reader, slots = c(4, 1), cols = 1)$values
hv_close(reader)
}
