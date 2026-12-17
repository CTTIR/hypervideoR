\name{hv_cache_walk}
\alias{hv_cache_walk}
\title{Spectral cache}
\description{
Read one slot at a time, retaining verified HDF5 chunks in the dedicated hypervideoR-v1 subdirectory. Evict older committed files first. The reader budget bounds the selection and HDF5 checks. The callback still receives every requested slot after resumption. Use idempotent outputs. Reconstructed sources with unresolved references refuse caching. A stale lock requires manual inspection after the writer exits. A failed operation can leave extra staged bytes. Use local storage and one writer per directory.
}
\usage{
hv_cache_walk(h, directory, FUN, slots = NULL, rows = NULL, cols = NULL,
    bands = NULL, space = c("storage", "display"), values = c("native",
        "physical"), policy = c("strict", "exploratory", "native"),
    disk_bytes = 1024^3)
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
\item{policy}{Strict evidence by default. Where supported, explicitly request exploratory diagnostics or native-only descriptive support for stored instrument data.}
\item{disk_bytes}{Maximum bytes of committed blocks after a successful operation. Allow extra room for one staged block.}
}
\value{
A receipt with original slot, cache key, reuse flag and committed bytes up to cancellation.
}
\examples{
if (requireNamespace('rhdf5', quietly = TRUE)) {
  path <- tempfile()
  dir.create(path)
  h <- hv_open(hv_source(array(1:24, c(2, 3, 1, 4))))
  receipt <- hv_cache_walk(h, path, function(b) TRUE, slots = c(3, 1, 3))
  hv_close(h)
  print(receipt[c('slot', 'hit')])
  unlink(path, recursive = TRUE)
}
}
