#!/usr/bin/env python3
"""Select an available iPhone or iPad from the runner's installed simulators."""

import json
import re
import subprocess
import sys

if len(sys.argv) != 2 or sys.argv[1] not in ("iPhone", "iPad"):
    raise SystemExit("Usage: select_simulator.py iPhone|iPad")
kind = sys.argv[1]
result = subprocess.run(
    ["xcrun", "simctl", "list", "-j", "devices"],
    check=True,
    capture_output=True,
    text=True,
)
data = json.loads(result.stdout)
choices = []
for runtime, devices in data.get("devices", {}).items():
    version = tuple(int(part) for part in re.findall(r"\d+", runtime))
    for device in devices:
        if device.get("isAvailable") and kind in device.get("name", ""):
            choices.append((version, device["name"]))
if not choices:
    raise SystemExit(f"No available {kind} simulator is installed")
print(sorted(choices)[-1][1])
