# Reading `atop` Logs

Use this reference when the user provides a Linux `atop` raw log file, for example `atop_20260414`, and wants to know:

- what time range the file covers
- whether CPU, memory, swap, disk, or process load was abnormal
- which process was consuming the most resources

## What `atop` Files Usually Mean

- files named like `atop_YYYYMMDD` are usually daily raw logs
- they are binary raw logs, not plain text
- the hostname and kernel version may appear in the header, but most useful data is in binary records
- the file time range depends on the server timezone, not the analyst workstation timezone

## First Goal: Find The Covered Time Range

Always determine the covered time window before analyzing resource spikes.

### Preferred Method On Linux

Use `atop` itself:

```bash
atop -r /path/to/atop_20260414
```

Useful navigation:

- `t` for next sample
- `T` for previous sample
- `b` to jump to begin
- `e` to jump to end
- `g` to enter a specific time

If `atopsar` is available, it is often the fastest way to summarize:

```bash
atopsar -r /path/to/atop_20260414
```

For exact start and end:

1. open the file with `atop -r`
2. jump to the beginning with `b`
3. record the first sample time
4. jump to the end with `e`
5. record the last sample time

### Fallback Method When Only Windows Is Available

If `atop` is not installed and only a copied raw file is available on Windows:

- use the filename as a first clue, for example `atop_20260414` usually means the log belongs to `2026-04-14`
- inspect the binary header only as a rough hint
- do not overclaim the final end time from Windows file metadata alone
- clearly state whether your time is inferred from filename, file timestamp, or parsed sample records

If you can parse the first sample timestamp from the binary structure, present it as:

- workstation-local time
- likely server-local time if the site timezone is known

For overseas projects, explicitly convert the time if needed. Example:

- analyst machine in China shows `2026-04-13 23:00:02`
- Japan server local time is likely `2026-04-14 00:00:02 JST`

### Windows Parsing Method For Linux 64-bit `atop`

This case is common when:

- the raw file comes from a 64-bit Linux host
- a Python parser reports incompatible sizes such as `rawreclen=96` while its built-in `Record` struct is `88`
- the parser can read the header but misreads `scomplen`, `pcomplen`, or `interval`

Typical symptom:

- first parsed record looks wrong
- `scomplen` becomes `0`
- `interval` becomes a huge number
- later decompression fails

Root cause:

- the source Linux host stores `time_t` as 8 bytes
- some cross-platform parsers use a 4-byte `time_t` definition for `Record`
- this shifts every later field in the on-disk record

Practical reuse method:

1. read the header first and trust `rawheadlen`, `rawreclen`, `sstatlen`, and `tstatlen`
2. if `rawreclen` is `96` and parser `Record` size is `88`, treat the file as a 64-bit `time_t` layout
3. define a custom `Record64` with:
   - `curtime`: `c_longlong`
   - `flags`: `c_ushort`
   - `sfuture[3]`
   - the remaining fields unchanged
4. read each record with `Record64`
5. use `r.scomplen` and `r.pcomplen` to read the compressed blocks
6. keep using the parser's `SStat` and `TStat` structs if their lengths match the header

Minimal Python shape:

```python
class Record64(ctypes.Structure):
    _fields_ = [
        ("curtime", ctypes.c_longlong),
        ("flags", ctypes.c_ushort),
        ("sfuture", ctypes.c_ushort * 3),
        ("scomplen", ctypes.c_uint),
        ("pcomplen", ctypes.c_uint),
        ("interval", ctypes.c_uint),
        ("ndeviat", ctypes.c_uint),
        ("nactproc", ctypes.c_uint),
        ("ntask", ctypes.c_uint),
        ("totproc", ctypes.c_uint),
        ("totrun", ctypes.c_uint),
        ("totslpi", ctypes.c_uint),
        ("totslpu", ctypes.c_uint),
        ("totzomb", ctypes.c_uint),
        ("nexit", ctypes.c_uint),
        ("noverflow", ctypes.c_uint),
        ("ifuture", ctypes.c_uint * 6),
    ]
```

Then:

- seek to `rawheadlen`
- read one `Record64`
- convert `curtime` to the server timezone
- decompress the next `scomplen` bytes into `SStat`
- decompress the next `pcomplen` bytes into an array of `TStat`

### Sanity Checks After Parsing

Before trusting the result, verify:

- sample time increments look reasonable, often `60` seconds
- `scomplen` and `pcomplen` are positive and decompress successfully
- `ndeviat` roughly matches process or thread counts
- memory totals and CPU counts are plausible for the server

If the first sample looks malformed but later samples are normal:

- do not anchor the case on the malformed sample
- treat it as a possible file start irregularity or partial initial sample
- start the effective analysis from the first stable sample

## Second Goal: Find Resource Abnormality

After the time range is anchored, check the following in order:

1. CPU and load
2. memory and swap
3. disk busy and I/O wait
4. top processes
5. correlation to WMS symptom time

### CPU

Look for:

- sustained high `sys` or `user`
- very high `wait`
- load spikes that align with user-reported slowness

Typical interpretation:

- high `wait`: storage or blocked I/O is more suspicious than pure CPU saturation
- high `sys`: kernel or heavy system call pressure
- high `user`: process-level compute pressure, often Java, DB client, ETL, or batch jobs

### Memory

Look for:

- low free memory
- swap growth
- paging or swapping spikes
- OOM symptoms in nearby system logs

Typical interpretation:

- high memory with no swap may still be acceptable if cache is reclaimable
- swap growth during slowness is a strong signal of memory pressure
- if free memory stays very low for a long window, that supports sustained memory pressure even when there is no OOM
- low free memory alone does not prove a leak; check whether the main process RSS keeps climbing and whether swap or reclaim also worsens

### Disk

Look for:

- busy disks
- long queue depth
- high I/O wait
- spikes aligned with DB or log-heavy operations

Typical interpretation:

- if disk wait aligns with WMS slow response, DB, filesystem, or log flush pressure may be upstream of the business symptom

### Top Processes

Use process views in `atop` to identify:

- Java or application process CPU spikes
- DB client or middleware pressure
- compression, backup, ETL, or batch tasks
- unexpected background jobs during the incident window

When many entries with the same process name appear:

- first distinguish process-level records from thread-level records
- for Java, prefer the main process entries where `pid == tgid` and `isproc == 1`
- use those rows to compare RSS across samples instead of summing every Java thread row

## WMS-Specific Usage

Use `atop` to support WMS analysis when:

- users report the whole WMS is slow
- interface processing becomes delayed across many documents
- wave release or allocation is globally slow rather than one single document being wrong
- DB timeout or API timeout may be caused by host resource pressure

Do not use `atop` as the primary evidence when:

- the issue is a single business document mismatch with no system-wide slowness
- the break point is clearly a business rule or master data issue
- the problem is already narrowed to RMS robot execution

## Output Template

When summarizing `atop`, state:

1. file covered time range
2. timezone assumption
3. first abnormal resource signal
4. most suspicious process or subsystem
5. whether the resource issue plausibly explains the WMS symptom

Example phrasing:

`atop_20260414` covers approximately `2026-04-14 00:00` to `2026-04-14 17:57` in server local time. Around `15:40`, CPU was not saturated, but I/O wait and disk busy rose sharply, and the main Java process response likely slowed under storage pressure. This can explain global WMS slowness, but it does not by itself prove a business-rule defect.
