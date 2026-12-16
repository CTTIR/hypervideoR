env <- new.env()
for (f in list.files("R",full.names=TRUE)) sys.source(f,env)
f <- ls(env,pattern="^hv_")
writeLines(paste0("export(",f,")"),"NAMESPACE")
param <- c(manifest="A numeric row, column, band, optional slot array or local SpecCube or Cubert file path.",
stream="One named image stream. Auxiliary channels can be requested separately.",
profile="A TIVITA declaration or tivis_profile. For Cubert an optional list with verified gain and evidence string.",
ticks="Non-negative integer tick values. Use decimal strings for large epochs.",
tick_seconds="Duration of one source clock tick in seconds.",
vendor_id="Original ID strings, which may repeat.", quality="Optional native integer quality codes by row, column and slot.",
frame_flags="One measurement word per slot. Missing quality remains unknown.",
quantity="Encoding list with domain, physical unit, scalar gain, offset and applied state.",
wavelengths="Native band centres in nm, when established.",band_valid="Logical band by slot matrix.",
states="One state per slot, present, missing, error or unavailable.",clock_id="Declared continuity group per slot.",
acquisition_id="Acquisition identifier. Defaults to the content digest.",source_sha256="Optional expected file digest.",
mode="Read stored channels or explicitly request raw or reflectance reconstruction.",
x="A sequence descriptor or, for inspection, an open reader.",h="An open process-local reader.",
resolver="Local path or function resolving a content digest to a path. Supply a list for a scan series.",
budget_bytes="Selection allocation guard in bytes. Native SDK working memory is additional.",
purpose="Validation objective.", policy="Strict evidence or explicitly exploratory diagnostics.",
slot="One original one-based slot.",key="A typed auxiliary channel name.",slots="Original one-based slot indices in request order.",
rows="One-based row indices.",cols="One-based column indices.",bands="One-based native band positions.",
space="Storage or declared display coordinates.",values="Stored encoding or one documented physical conversion.",
FUN="A callback receiving one block. Return FALSE to cancel.",...="Additional block selection arguments.")
chapters <- list(index=c("hv_source","hv_validate","hv_frame_index","hv_manifest","hv_time_axis","hv_segments","hv_capabilities"),
                 access=c("hv_open","hv_close","hv_read_block","hv_walk","hv_channel"))
description <- c(index="Index measured slots with original identity, capture clock and validity. An isolated scan has no elapsed time. Supply explicit evidence for any physical conversion. A source descriptor is immutable. Different file interpretations have distinct digests. Native inspection stays available with incomplete metadata.",
access="Open a descriptor in the current process. The resolver is separate from the descriptor. Read windows with arbitrary selector order and repetitions. Pixel centres are zero-based in the returned transform. Nonuniform selections use explicit axis maps. FALSE denotes a known exclusion and NA denotes unverified support. The original acquisition and image words have separate meanings.")
value <- c(index="A source descriptor, JSON inspection manifest without pixels or handles, a validation result, a slot table, elapsed seconds, a segment table or runtime availability by feature. Loading a namespace never qualifies a device.",
access="An open handle, an invisible close result, a spectral block, iteration count or typed channel result. Block values and joint validity use row, column, band, slot order. Original slot rows are in selection order.")
if(file.exists("tools/docs-extra.R"))source("tools/docs-extra.R")
stopifnot(setequal(unlist(chapters),setdiff(f,c("hv_replay_queue","hv_example","hv_plot"))))
for(i in names(chapters)){
 fn <- chapters[[i]]
 docs <- paste0("\\alias{",fn,"}")
 usage <- vapply(fn,function(j) {
  txt <- deparse(args(env[[j]]),width.cutoff=78)
  txt <- sub("^function ",j,txt)
  paste(trimws(txt[-length(txt)],which="right"),collapse="\n")
 },character(1))
 params <- unique(unlist(lapply(fn,function(j)names(formals(env[[j]])))))
 if(!all(params %in% names(param)))stop(paste(setdiff(params,names(param)),collapse=" "))
 writeLines(c(paste0("\\name{",fn[1],"}"),docs,paste0("\\title{Spectral ",i,"}"),
   "\\description{",description[i],"}","\\usage{",usage,"}","\\arguments{",
   paste0("\\item{",params,"}{",param[params],"}"),"}","\\value{",value[i],"}",
   "\\examples{","scene <- array(1:24, c(2, 3, 1, 4))",
   "src <- hv_source(scene, ticks = c(0, 71, 143, 214))",
   "hv_frame_index(src)","reader <- hv_open(src)",
   "hv_read_block(reader, slots = c(4, 1), cols = 1)$values","hv_close(reader)","}"),
   paste0("man/",fn[1],".Rd"))
}
