"""Sample readings for the sandboxed Systems window. Never read the host's counters."""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from engine.health import Health

# A video export runs up against its own memory limit.
health = Health()
load = [16, 12, 19, 13, 23, 35, 32, 46, 24, 14, 17, 22, 18, 27, 24, 38, 72, 94, 82, 88, 49, 55, 42, 64, 61, 68]
apps = [
    # App, process count, processor share, memory in MiB, disk activity in KB/s
    ("Kdenlive", 5, 52.4, 3980, 18400),
    ("Firefox", 14, 6.3, 1840, 1250),
    ("Zed", 4, 3.1, 768, 316),
    ("Ghostty", 3, 1.8, 172, 0),
    ("Systems", 2, 0.9, 94, 0),
    ("mpv", 1, 0.6, 128, 0),
    ("Files", 1, 0.2, 62, 0),
    ("Background tasks", 208, 2.7, 1360, 450),
]
rows = [dict(key=name, name=name, group=True, members=count, cpu=cpu, memory=memory << 20,
             io=rate * 1000, background=name == "Background tasks") for name, count, cpu, memory, rate in apps]
export = dict(name="Kdenlive", path="/app-kdenlive.scope", resource="memory", reason="max",
              events={"max": 3}, seconds=2, pressure=8.2, current=3980 << 20, limit=4 << 30)
busiest = {field: [dict(key=row["key"], name=row["name"], value=row[field]) for row in rows[:3]]
           for field in ("cpu", "memory", "io")}


def meter(kind, value, *facts, **extra):
    return dict(kind=kind, key=kind, value=value, facts=facts, **extra)


for i, line in enumerate(sys.stdin):
    request = json.loads(line)
    cpu = load[min(i, len(load) - 1)]
    available = max(6, 10 - i / 5) * (1 << 30)
    download = [2.6, 1.5, 0.8, 2.1, 4.3, 2.8, 0.7, 1.1][i % 8] * 1e6
    meters = [
        meter("cpu", cpu, ("Temperature", 61, "°C"), ("Physical cores", 8, ""),
              ("Pressure (10s)", 1, "%"), name="AMD Ryzen 7 7840U"),
        meter("memory", 100 * (1 - available / (16 << 30)), ("Available", available, "B"),
              ("Total", 16 << 30, "B"), ("Pressure (10s)", 8.2, "%")),
        meter("gpu", (cpu + 4) / 2, name="AMD Radeon 780M", displays=1),
        meter("disk", 20416000, ("Pressure (10s)", 0, "%"),
              volumes=[dict(home=True, root=True, available=186e9, total=500e9, percent=62.8)]),
        meter("network", download + 200000, ("Download", download, "B/s"), ("Upload", 200000, "B/s")),
        meter("battery", 84, ("Status", "Discharging", "")),
    ]
    data = dict(seq=request["seq"], at=i * 2, meters=meters, uptime=8340)
    if "query" in request:
        data["jobs"] = dict(rows=rows, count=len(rows), offset=0)
    if request.get("insights"):
        data["insights"] = dict(constraints=[export], observed=21, busiest=busiest,
                                count=sum(row["members"] for row in rows), profile=[["Distribution", "Arch Linux"]])
    data["health"] = health.sample(data["at"], meters, data.get("insights"))
    print(json.dumps(data), flush=True)
