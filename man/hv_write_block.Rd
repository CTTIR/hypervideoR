\name{hv_write_block}
\alias{hv_write_block}
\alias{hv_load_block}
\alias{hv_scan_series}
\title{Spectral storage}
\description{
Persist a bounded tile or assemble verified same-grid repeats. HDF5 datasets use slot, band, row, column order in Python. Reconstructed Cubert windows with an original plane also carry stored_quality. Joint support requires both original and reconstructed quality. A quality word of -1 indicates unavailable data. Logical masks use 0 for false, 1 for true and 2 for unknown. Use only trusted local files. Checksums guard against corruption. The JSON record carries precision-preserving tick strings and geometry. Exposure declarations never create a line clock.
}
\usage{
hv_write_block(block, path, chunk = c(32L, 32L, 16L, 1L), budget_bytes = 512 *
    1024^2)
hv_load_block(path, expected = NULL, budget_bytes = 512 * 1024^2)
hv_scan_series(scans, group, ticks, registration = NULL, exposure = NULL,
    tick_seconds = 0.001)
}
\arguments{
\item{block}{A bounded hv_block produced by hv_read_block.}
\item{path}{A local HDF5 filename. Choose a new generation for each write.}
\item{chunk}{Four extents in row, column, band, slot order.}
\item{budget_bytes}{Selection allocation guard in bytes. Native SDK working memory is additional.}
\item{expected}{Optional required product digest from the original block.}
\item{scans}{List of single-observation sources in acquisition order.}
\item{group}{Verified group identity.}
\item{ticks}{Non-negative integer tick values. Use decimal strings for large epochs.}
\item{registration}{Evidence identifier for already registered native grids.}
\item{exposure}{Documented exposure policy for scan timing.}
\item{tick_seconds}{Duration of one source clock tick in seconds.}
}
\value{
An invisible path, a checked spectral block, or an indexed registered scan series.
}
\examples{
h <- hv_open(hv_source(array(1:24, c(2, 3, 1, 4))))
b <- hv_read_block(h, slots = c(1, 3))
hv_close(h)
if (requireNamespace('rhdf5', quietly = TRUE)) {
  path <- tempfile(fileext = '.h5')
  hv_write_block(b, path)
  copy <- hv_load_block(path, expected = b$provenance$product)
  print(identical(copy$valid, b$valid))
  unlink(path)
}
}
