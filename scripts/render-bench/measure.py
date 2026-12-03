"""Runs render-bench in each mode and samples system-wide cost.

usage: python3 -I measure.py <render-bench> <video> <out.json> [mode ...]
For each mode: start the bench, wait for warm-up, then for SAMPLE seconds read
  - top (1 s samples): %CPU and energy impact of render-bench, VTDecoderXPCService, WindowServer
  - ioreg IOAccelerator PerformanceStatistics: GPU "Device Utilization %"
and the bench's own fps / GPU ms lines.
"""
import json, re, subprocess, sys, threading, time, statistics

bench, video, out = sys.argv[1:4]
modes = sys.argv[4:] or ["idle", "layer", "layer-filters", "ci-off", "ci", "metal"]
WARMUP, SAMPLE = 8, 25
WATCH = {"render-bench": "bench", "VTDecoderXPCSe": "decoder", "WindowServer": "windowserver"}


def gpu_samples(stop, into):
    while not stop.is_set():
        text = subprocess.run(["ioreg", "-r", "-d", "1", "-w", "0", "-c", "IOAccelerator"],
                              capture_output=True, text=True).stdout
        match = re.search(r'"Device Utilization %"=(\d+)', text)
        if match:
            into.append(int(match.group(1)))
        time.sleep(1)


def top_samples(seconds):
    # The first top sample has no CPU deltas, so take one extra and drop it.
    text = subprocess.run(["top", "-l", str(seconds + 1), "-s", "1", "-stats", "pid,command,cpu,power"],
                          capture_output=True, text=True).stdout
    blocks = text.split("Processes:")[2:]
    rows = []
    for block in blocks:
        sample = {name: {"cpu": 0.0, "power": 0.0} for name in WATCH.values()}
        for line in block.splitlines():
            parts = line.split()
            if len(parts) < 4:
                continue
            command = " ".join(parts[1:-2])
            for prefix, name in WATCH.items():
                if command.startswith(prefix):
                    try:
                        sample[name]["cpu"] += float(parts[-2])
                        sample[name]["power"] += float(parts[-1])
                    except ValueError:
                        pass
        rows.append(sample)
    return rows


results = {}
for mode in modes:
    process = None
    if mode != "idle":
        name, _, fps = mode.partition("@")   # "metal-yuv@30" caps the frame rate
        extra = ["--fps", fps] if fps else []
        process = subprocess.Popen([bench, video, name, str(WARMUP + SAMPLE + 4)] + extra,
                                   stdout=subprocess.PIPE, text=True)
    time.sleep(WARMUP)
    stop, gpu = threading.Event(), []
    thread = threading.Thread(target=gpu_samples, args=(stop, gpu))
    thread.start()
    rows = top_samples(SAMPLE)
    stop.set(); thread.join()
    lines = []
    if process:
        lines = [json.loads(l) for l in process.communicate()[0].splitlines() if l.startswith("{")]
    summary = {name: {key: round(statistics.mean(r[name][key] for r in rows), 1) for key in ("cpu", "power")}
               for name in WATCH.values()}
    summary["total"] = {key: round(sum(summary[n][key] for n in WATCH.values()), 1) for key in ("cpu", "power")}
    summary["gpu_util_pct"] = round(statistics.mean(gpu), 1) if gpu else None
    drawn = [l for l in lines[1:] if "fps" in l]  # skip the warm-up report
    if drawn:
        summary["fps"] = round(statistics.mean(l["fps"] for l in drawn), 1)
        summary["gpu_ms_per_frame"] = round(statistics.mean(l["gpuMsPerFrame"] for l in drawn), 2)
    results[mode] = summary
    print(mode, json.dumps(summary), flush=True)
    time.sleep(3)

json.dump(results, open(out, "w"), indent=2)
