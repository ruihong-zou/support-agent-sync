# JP_DHL 2026-04-14 `atop` Memory Pressure Case

Use this case when:

- the project is `JP_DHL`
- the date is `2026-04-14`
- users report WMS slowness and provide `atop_20260414`
- the question is whether the `11:30` to `11:36 JST` window itself shows an `atop` abnormality

## Issue Summary

- Site: `JP_DHL`
- Date: `2026-04-14`
- Timezone used for analysis: `JST` (`UTC+09:00`)
- Evidence source for this note: `atop_20260414` only
- User claim: memory usage rose from about `88.1%` to `99.3%` between about `11:30` and `11:35`

## Parsing Notes

- the file came from a Linux 64-bit host
- a Windows-side parser needed a custom `Record64` because the on-disk `rawreclen` was `96`, not the parser's default `88`
- after correcting the record layout, samples could be read minute by minute in `JST`

## Findings From `atop` Only

### 1. The host was under high memory pressure

During `11:30:02` to `11:36:02 JST`:

- free memory stayed very low, around `56k` to `61k`
- cache remained present, but overall free memory headroom was clearly tight
- this supports a conclusion of persistent high memory usage

### 2. The pressure did not clearly begin at `11:30`

Earlier samples already showed similar high pressure:

- `10:00:02 JST`: free memory `91038`
- `11:20:02 JST`: free memory `59142`
- `11:30:02 JST`: free memory `57221`

Conclusion:

- `11:30` is not a proven start point of the memory problem
- it is better described as a time window where the machine was already operating under long-running high memory pressure

### 3. No strong `atop` evidence of sudden memory collapse in that exact window

From `11:30` to `11:36 JST`:

- no OOM evidence was visible in `atop`
- `allocstall` stayed `0`
- swap still had large remaining headroom
- only small `swout` activity appeared around `11:35`

Conclusion:

- `atop` supports high memory pressure
- `atop` does not by itself prove a sudden crash, massive swap storm, or immediate memory exhaustion event starting at `11:30`

### 4. CPU load was not the main bottleneck signal

- `11:30:02 JST` load average rose to about `4.7`
- the host had `20` CPUs
- later load returned to about `1.x`

Conclusion:

- CPU was not saturated
- the more stable signal is memory pressure, not CPU exhaustion

### 5. Main Java processes did not show a dramatic RSS jump inside the inspected few-minute window

Representative Java process RSS stayed broadly stable in the sampled window, for example:

- PID `11340`: about `23609328` to `23619148`
- PID `11331`: about `21351680`
- PID `454379`: about `20803436`

Conclusion:

- from `atop` alone, the short window does not prove one Java process suddenly ballooned in RSS during those exact minutes
- the machine may have already been memory-tight before the reported window

## Reusable Conclusion

When answering only from this `atop` file, use wording close to:

`atop_20260414` shows that the server was already in a long-running high-memory state by the time it reached `2026-04-14 11:30 JST`. The `11:30` to `11:36` window does show abnormal memory tightness, but it does not by itself prove that memory pressure suddenly started there. No strong `atop` evidence of OOM, sustained allocation stall, or a sudden memory collapse was found in that exact window.`

## Boundary Of This Evidence

This note is intentionally limited to `atop`.

To decide whether WMS slowness was actually caused by host resource pressure, correlate next with:

- MySQL slow log
- WMS application logs
- API or middleware timeout logs
- any GC log if Java heap growth is suspected
