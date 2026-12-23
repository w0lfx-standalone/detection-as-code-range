import json
import os
import subprocess
import time

SSH_KEY = os.path.expanduser("~/.ssh/lab_ed25519")
HOSTS = {
    "edge-gw-ids": "10.50.0.10",
    "dmz-web": "10.50.0.11",
    "internal-db": "10.50.0.12",
    "red-attacker": "10.50.0.13",
}


def ssh_run(host: str, cmd: str, timeout: int = 30) -> subprocess.CompletedProcess:
    ip = HOSTS[host]
    return subprocess.run(
        [
            "ssh",
            "-i",
            SSH_KEY,
            "-o",
            "StrictHostKeyChecking=no",
            "-o",
            "UserKnownHostsFile=/dev/null",
            "-o",
            "ConnectTimeout=5",
            f"labadmin@{ip}",
            cmd,
        ],
        capture_output=True,
        text=True,
        timeout=timeout,
    )


def get_eve_line_count() -> int:
    # bookmark eve.json before each test so old alerts don't leak into new checks
    res = ssh_run("edge-gw-ids", "sudo wc -l < /var/log/suricata/eve.json")
    return int(res.stdout.strip() or "0")


def fetch_new_eve_events(start_line: int, wait_s: float = 2.0) -> list[dict]:
    # give suricata a couple seconds to flush json to disk
    time.sleep(wait_s)
    res = ssh_run(
        "edge-gw-ids",
        f"sudo tail -n +{start_line + 1} /var/log/suricata/eve.json",
    )
    events = []
    for line in res.stdout.splitlines():
        line = line.strip()
        if not line:
            continue
        try:
            events.append(json.loads(line))
        except json.JSONDecodeError:
            continue
    return events


def has_alert_sid(events: list[dict], sid: int) -> bool:
    return any(
        ev.get("event_type") == "alert" and ev.get("alert", {}).get("signature_id") == sid
        for ev in events
    )
