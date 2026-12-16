# Run from the package root after installing the current build.
# The same chunks produce installed vignettes and illustrated GitHub guides.
make_guide <- function(path) {
  lines <- readLines(path, encoding = "UTF-8")
  id <- tools::file_path_sans_ext(basename(path))
  title <- sub('^title: "(.*)"$', "\\1", grep("^title:", lines, value = TRUE))
  start <- grep("^```\\{r setup,", lines)
  intro <- c(paste("#", title), "",
    paste0("[Quickstart](hypervideoR.md) · [All guides](../README.md#guides)",
           " · [Executable source](../", path, ")"), "")
  dir.create("guides", showWarnings = FALSE)
  input <- tempfile(fileext = ".Rmd")
  output <- tempfile(fileext = ".md")
  on.exit(unlink(c(input, output)))
  writeLines(c(intro, lines[start:length(lines)]), input, useBytes = TRUE)
  knitr::opts_knit$set(root.dir = getwd())
  knitr::opts_chunk$set(
    fig.path = paste0("man/figures/", id, "-"),
    fig.width = 8, fig.height = 3.5, dpi = 160, dev = "png",
    error = FALSE, warning = TRUE, message = FALSE
  )
  knitr::knit(input, output = output, quiet = TRUE, envir = new.env())
  md <- readLines(output, encoding = "UTF-8")
  md <- gsub("man/figures/", "../man/figures/", md, fixed = TRUE)
  md <- sub("[[:space:]]+$", "", md)
  while (length(md) && !nzchar(tail(md, 1))) md <- head(md, -1)
  writeLines(md, file.path("guides", paste0(id, ".md")), useBytes = TRUE)
}
for (article in list.files("vignettes", "[.]Rmd$", full.names = TRUE)) {
  make_guide(article)
}
