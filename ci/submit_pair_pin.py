#!/usr/bin/env python3
"""Submit an app-generated PIN to an explicitly configured Sunshine API."""

import json
import os
from pathlib import Path
import ssl
import time
import urllib.request

pin_path = Path(os.environ["SECONDDESK_E2E_PIN_FILE"])
api_url = os.environ["SECONDDESK_E2E_PAIR_URL"]
username = os.environ.get("SECONDDESK_E2E_ADMIN_USER", "")
password = os.environ.get("SECONDDESK_E2E_ADMIN_PASSWORD", "")
pin = None
for _ in range(180):
    if pin_path.exists():
        candidate = pin_path.read_text().strip()
        if candidate.isdigit() and len(candidate) == 4:
            pin = candidate
            break
    time.sleep(0.5)
if pin is None:
    raise SystemExit("The app did not produce a pairing PIN within 90 seconds")

manager = urllib.request.HTTPPasswordMgrWithDefaultRealm()
manager.add_password(None, api_url, username, password)
handlers = [urllib.request.HTTPDigestAuthHandler(manager)]
# Pinning is checked by common-c. This is only a disposable localhost admin
# endpoint supplied by CI. No CA override is allowed for a non-local host.
if api_url.startswith("https://"):
    host = urllib.request.urlparse(api_url).hostname
    if host not in ("localhost", "127.0.0.1", "::1"):
        raise SystemExit("TLS verification bypass is limited to localhost")
    context = ssl._create_unverified_context()
    handlers.append(urllib.request.HTTPSHandler(context=context))
opener = urllib.request.build_opener(*handlers)
body = json.dumps({"pin": pin, "name": "SecondDesk-CI"}).encode()
request = urllib.request.Request(api_url, data=body, headers={"Content-Type": "application/json"}, method="POST")
try:
    with opener.open(request, timeout=15) as response:
        decoded = json.load(response)
except Exception as exc:
    raise SystemExit(f"Sunshine PIN submission failed: {exc}") from exc
if isinstance(decoded, dict) and decoded.get("status") is False:
    raise SystemExit(f"Sunshine rejected the PIN: {decoded.get('error', 'unknown error')}")
print("Submitted the app-generated PIN to localhost Sunshine")
