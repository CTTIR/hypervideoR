# Run from the package root with the CTTIR hexmakR source checkout.
source(file.path(Sys.getenv("HEXMAKR", "../hexmakR"),"tools","branding","R","cttir_hex.R"))
cttir_motif <- function(name,s,small=FALSE) {
  list2env(cttir_primitives(s,small),envir=environment())
  B(.44,.67,.64,.40,s$light,.037,shadow=TRUE)
  B(.50,.60,.64,.40,s$mid,.037,shadow=TRUE)
  B(.56,.53,.64,.40,s$deep,.037,col=s$paper,lwd=3,shadow=TRUE)
  P(c(.49,.49,.69),c(.405,.655,.53),s$paper)
  if(!small) {
    L(c(.16,.84),c(.21,.21),s$deep,5)
    for (i in seq(.16,.84,length.out=7L)) C(i,.21,.019,s$mid)
    C(.50,.21,.045,s$paper)
    C(.50,.21,.028,s$deep)
  }
}
dst <- tempfile()
cttir_render("hypervideoR","spectral",dst,1024L)
out <- "man/figures"
dir.create(out,recursive=TRUE,showWarnings=FALSE)
for(mode in c("","-dark")) for(ext in c(".png",".svg")) {
  stopifnot(file.copy(file.path(dst,paste0("lockup",mode,ext)),
                      file.path(out,paste0("logo-with-name",mode,ext)),overwrite=TRUE))
}
file.copy(file.path(dst,"icon-128.png"),out,overwrite=TRUE)
stopifnot(file.copy(file.path(out,"logo-with-name.png"),file.path(out,"logo.png"),overwrite=TRUE))
unlink(dst,recursive=TRUE)
dir.create("inst/branding",recursive=TRUE,showWarnings=FALSE)
stopifnot(file.copy(file.path(out,"logo-with-name-dark.svg"),
                   "inst/branding/logo-dark.svg",overwrite=TRUE))
dir.create("vignettes/figures",recursive=TRUE,showWarnings=FALSE)
for(mode in c("","-dark")) {
  stopifnot(file.copy(file.path(out,paste0("logo-with-name",mode,".svg")),
                     file.path("vignettes/figures",paste0("logo",mode,".svg")),
                     overwrite=TRUE))
}
