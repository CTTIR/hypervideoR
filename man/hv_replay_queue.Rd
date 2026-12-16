\name{hv_replay_queue}
\alias{hv_replay_queue}
\title{Simulate a bounded queue and audit delivery of a recorded sequence}
\description{
Replay one deterministic producer and one consumer with a bounded queue
of slot indices. Only an explicit callback reads a block. Scheduling uses
simulated seconds and never sleeps, starts a camera or qualifies a live device.
}
\usage{
hv_replay_queue(x, arrival = NULL, service = 0, capacity = 2L,
  policy = c("reject_new", "drop_oldest", "block", "latest"),
  faults = NULL, telemetry = NULL, FUN = NULL, drain = TRUE, ...)
}
\arguments{
\item{x}{A sequence descriptor or a process-local open reader.}
\item{arrival}{Nondecreasing simulated arrival times in nonnegative seconds,
one per physical slot. The default assigns unit intervals starting at zero.
This default does not establish a capture rate.}
\item{service}{Nonnegative simulated processing seconds per slot or one
common duration. Callback runtime does not alter the virtual schedule.}
\item{capacity}{Maximum number of waiting slot indices, excluding the one
currently being processed. A positive integer.}
\item{policy}{On overflow, \code{reject_new} refuses the new arrival,
\code{drop_oldest} evicts the oldest waiting slot, and \code{block}
delays production until a vacancy. \code{latest} replaces every waiting
slot on each admission. Overload never evicts the active item.}
\item{faults}{Optional character vector with one marker per physical
slot. See Details.}
\item{telemetry}{Optional data frame with one row per slot and any of
\code{readout} (capture-to-readout duration in seconds),
\code{sync_residual} (signed seconds), and \code{temperature} (degrees
Celsius). Missing values remain unknown.}
\item{FUN}{Optional callback receiving one \code{hv_block} at completion.
Requires an open reader. An explicit FALSE declines a block. Errors become
rejections, with no error text in the report. Keep callbacks bounded.}
\item{drain}{Finish queued work after the final arrival. FALSE leaves
unfinished work pending. Unpublished inputs are always pending.}
\item{...}{Window selectors and other arguments passed to
\code{\link{hv_read_block}} for callbacks. The queue controls slots.}
}
\details{
The normal marker is \code{none}. \code{read_error}, \code{write_error}
and \code{callback_error} simulate failed operations without performing
them. \code{transport_loss} indicates an unknown input and
\code{unpublished} represents an incomplete scan. \code{disconnect}
and \code{heartbeat_lost} interrupt active and queued work and mark
subsequent inputs unknown until \code{reconnect} or \code{restart}.
\code{cancel} rejects later inputs until \code{restart}.
A reconnect or restart discards any outstanding work from the previous
worker. \code{device_reset} and \code{host_reset} start clock segments.
The virtual schedule remains nondecreasing across resets.
All completions at an arrival time are processed first.

The report scales with the number of input slots. Payload processing
holds one selected block at a time plus backend working memory.
No device clock, host sleep, process isolation, disk persistence or
hardware reconnection capability follows from replay.
}
\value{
A list including \code{slots} with per-slot timing, heartbeat, reason,
queue depth and outcome, and \code{counts} reconciling delivered,
rejected, pending and unknown slots. The \code{latency} list reports
p50, p95 and p99 for simulated arrival-to-completion lag, absolute changes
in lag between adjacent delivered slots of the same segment, and supplied
readout durations and absolute clock residuals. Temperature changes are
relative to the first measured value in a segment.
\code{peak_block_bytes} estimates the largest returned R block and
excludes process and SDK memory. \code{hardware} always reports
\code{BLOCKED}, with the missing evidence listed separately.
}
\examples{
x <- hv_source(array(1:24, c(2, 2, 1, 6)), ticks = 1:6)
report <- hv_replay_queue(x, arrival = (0:5) / 10, service = 0.3,
                          capacity = 1, policy = "drop_oldest")
report$counts
stopifnot(sum(report$counts) == 6L, !report$hardware$qualified)
}
