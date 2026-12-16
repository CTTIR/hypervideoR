chapters$storage <- c("hv_write_block","hv_load_block","hv_scan_series")
param <- c(param,block="A bounded hv_block produced by hv_read_block.",
  path="A local HDF5 filename. Choose a new generation for each write.",
  chunk="Four extents in row, column, band, slot order.",
  expected="Optional required product digest from the original block.",
  scans="List of single-observation sources in acquisition order.",
  group="Verified group identity.",registration="Evidence identifier for already registered native grids.",
  exposure="Documented exposure policy for scan timing.")
description["storage"] <- "Persist a bounded tile or assemble verified same-grid repeats. HDF5 datasets use slot, band, row, column order in Python. A quality word of -1 indicates unavailable data. Logical masks use 0 for false, 1 for true and 2 for unknown. Use only trusted local files. Checksums guard against corruption. The JSON record carries precision-preserving tick strings and geometry. Exposure declarations never create a line clock."
value["storage"] <- "An invisible path, a checked spectral block, or an indexed registered scan series."
