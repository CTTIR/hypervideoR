# Separate capture time from replay latency

[Quickstart](hypervideoR.md) · [All guides](../README.md#guides) · [Executable source](../vignettes/clocks-and-queues.Rmd)



**CTTIR · Hyperspectral imaging** · [hypervideoR](https://github.com/CTTIR/hypervideoR) · [Suite](https://github.com/CTTIR/hyperloom)

Three clocks can answer three different questions. The capture clock tells
you when a sample was acquired. A reference clock can align it with another
measurement. A replay schedule tells you when software could deliver it
under assumed load. Mixing these axes changes the scientific question.

## Recover a small drift with independent checks

Suppose a reference instrument starts 40 milliseconds ahead and gains
0.2 milliseconds per second. Use seconds for both clocks. Reserve two
observations before fitting the map.


``` r
library(hypervideoR)
capture <- seq(0, 10, by = 2)
reference <- .04 + capture * 1.0002
fit <- hv_sync(capture, reference, holdout = c(2, 5), tolerance = .001,
               query = c(-1, 0, 5, 10, 11))
fit[c("offset", "rate", "mapped")]
#> $offset
#> [1] 0.04
#>
#> $rate
#> [1] 1.0002
#>
#> $mapped
#> [1]     NA  0.040  5.041 10.042     NA
plot(capture, 1000 * (reference - capture), pch = 16, col = "#1565c0",
     las = 1, xlab = "Capture time (s)", ylab = "Clock difference (ms)",
     bty = "n", ylim = c(39.5, 42.5))
abline(a = fit$offset * 1000, b = (fit$rate - 1) * 1000, col = "#00796b")
i <- fit$holdout
points(capture[i], 1000 * (reference - capture)[i], pch = 21,
       bg = "#ffcc66", cex = 1.5)
legend("topleft", c("Fit", "Held out"), pch = 21,
       pt.bg = c("#1565c0", "#ffcc66"), bty = "n")
```

<div class="figure">
<img src="../man/figures/clocks-and-queues-drift-1.png" alt="The reference clock gains two milliseconds over ten seconds. Two held-out controls follow the fitted drift."  />
<p class="caption">plot of chunk drift</p>
</div>

The inferred gain is 200 parts per million. Both endpoints outside the
anchor range map to `NA`. Inspect residuals on the reserved observations
and compare them with a tolerance justified by acquisition precision.
Start a new fit after a clock reset. An untimed image cannot provide
elapsed time, even if its file name sorts neatly.

## Replay the same arrivals four ways

The example has 17 slots spaced about 200 milliseconds apart. One consumer
takes 310 milliseconds per slot. There are two waiting places in addition
to the item currently being processed. No payload reads are required for
this scheduling experiment.


``` r
x <- hv_example()
arrival <- hv_frame_index(x)$time
policies <- c("reject_new", "drop_oldest", "latest", "block")
reports <- lapply(policies, function(policy) {
  hv_replay_queue(x, arrival = arrival, service = .31,
                  capacity = 2, policy = policy)
})
names(reports) <- policies
metrics <- t(vapply(reports, function(r) {
  c(r$counts, r$latency$delivery)
}, numeric(7)))
round(metrics, 3)
#>             delivered rejected pending unknown   p50   p95   p99
#> reject_new         13        4       0       0 0.790 0.920 0.920
#> drop_oldest        13        4       0       0 0.610 0.776 0.819
#> latest             12        5       0       0 0.435 0.520 0.520
#> block              17        0       0       0 1.190 1.998 2.056
if (!all(rowSums(metrics[, 1:4]) == 17) || metrics[4, 1] != 17) {
  cli::cli_abort("Inspect the delivery ledger.", class = "hv_example")
}
```

The two policies that reject four slots can discard different measurements.
Compare the original slot numbers before drawing a conclusion about peak
height. A low latency among delivered samples alone can hide a high loss rate.


``` r
par(mar = c(4, 7, 2, 1))
plot(1:17, rep(1, 17), type = "n", xlab = "Original slot", ylab = "",
     axes = FALSE, ylim = c(.6, 5))
axis(1, 1:17)
axis(2, 4:1, policies, tick = FALSE, las = 1)
for (j in seq_along(reports)) {
  s <- reports[[j]]$slots
  ok <- s$status == "delivered"
  points(s$slot, rep(5 - j, 17), pch = ifelse(ok, 16, 4),
         col = ifelse(ok, "#00796b", "#bb423c"), cex = 1.4, lwd = 2)
}
legend("top", c("Delivered", "Rejected"), horiz = TRUE, bty = "n",
       col = c("#00796b", "#bb423c"), pch = c(16, 4))
```

<div class="figure">
<img src="../man/figures/clocks-and-queues-ledger-1.png" alt="Rows of coloured symbols show which slots each of four replay policies rejected or delivered."  />
<p class="caption">plot of chunk ledger</p>
</div>

`reject_new` protects the waiting queue. `drop_oldest` admits the newer
sample. `latest` retains only the newest waiting item. `block` delays the
producer until there is room. None of these policies evicts the running
item during ordinary overload.

## Look at the cost of blocking


``` r
s <- reports$block$slots
plot(s$arrival, s$lag, type = "o", lwd = 2, pch = 16, col = "#1565c0",
     xlab = "Scheduled arrival (s)", ylab = "Time to completion (s)",
     bty = "n", las = 1)
```

<div class="figure">
<img src="../man/figures/clocks-and-queues-latency-1.png" alt="Blocking accumulates lag as the simulated consumer falls behind the incoming sequence."  />
<p class="caption">plot of chunk latency</p>
</div>

``` r
s[c(1, 9, 17), c("slot", "arrival", "start", "complete", "blocked", "lag")]
#>    slot arrival start complete blocked  lag
#> 1     1     0.0  0.00     0.31    0.00 0.31
#> 9     9     1.6  2.48     2.79    0.26 1.19
#> 17   17     3.2  4.96     5.27    1.14 2.07
```

Blocking retained every slot in the simulation. A physical instrument may
continue acquiring while its consumer waits. Confirm its buffering and
loss behaviour independently before selecting a policy.

## Interrupt a worker


``` r
faults <- rep("none", 17)
faults[c(7, 10)] <- c("disconnect", "reconnect")
r <- hv_replay_queue(x, arrival, service = .31, faults = faults)
r$slots[5:11, c("slot", "fault", "status", "reason")]
#>    slot      fault    status      reason
#> 5     5       none  rejected interrupted
#> 6     6       none  rejected interrupted
#> 7     7 disconnect   unknown     offline
#> 8     8       none   unknown     offline
#> 9     9       none   unknown     offline
#> 10   10  reconnect delivered      served
#> 11   11       none delivered      served
r$hardware$qualified
#> [1] FALSE
```

An interrupted or unknown item is absent from the delivery evidence.
Keep that status separate from a pixel exclusion and preserve the original
source record. These simulated lags do not measure SDK throughput, device
latency or clock synchronisation on hardware.

## Size a buffer against a latency budget

Compare four queue sizes with the same arrivals and service times.
For an inspection task, a completed frame can still arrive too late.
Count frames delivered within half a second and keep rejected frames
in the denominator.


``` r
capacity <- c(1L, 2L, 4L, 8L)
rates <- vapply(capacity, function(n) {
  slots <- hv_replay_queue(x, arrival, service = .31, capacity = n,
                           policy = "reject_new")$slots
  delivered <- slots$status == "delivered"
  c(delivered = mean(delivered),
    on_time = mean(delivered & slots$lag <= .5))
}, numeric(2))
data.frame(capacity, t(round(rates, 3)))
#>   capacity delivered on_time
#> 1        1     0.706   0.294
#> 2        2     0.765   0.118
#> 3        4     0.882   0.118
#> 4        8     1.000   0.118
```

A larger queue can improve completion while leaving the number of timely
updates unchanged. For quantitative replay, keep a separate record of
every original slot and its disposition.
