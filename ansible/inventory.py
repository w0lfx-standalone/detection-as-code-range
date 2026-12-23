#!/usr/bin/env python3
import json
import os
import subprocess
import sys

def main():
    tf_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "terraform"))
    raw = subprocess.check_output(
        ["terraform", f"-chdir={tf_dir}", "output", "-json", "vm_inventory"],
        text=True,
    )
    vms = json.loads(raw)

    inv = {
        "_meta": {"hostvars": {}},
        "all": {"hosts": list(vms.keys())},
    }
    for name, info in vms.items():
        group = name.replace("-", "_")
        inv[group] = {"hosts": [name]}
        inv["_meta"]["hostvars"][name] = {
            "ansible_host": info["mgmt_ip"],
            "ansible_user": info["ssh_user"],
            "dmz_ip": info["dmz_ip"],
            "internal_ip": info["internal_ip"],
        }

    if "--list" in sys.argv:
        print(json.dumps(inv, indent=2))
    elif "--host" in sys.argv:
        idx = sys.argv.index("--host") + 1
        host = sys.argv[idx]
        print(json.dumps(inv["_meta"]["hostvars"].get(host, {}), indent=2))
    else:
        print(json.dumps(inv, indent=2))

if __name__ == "__main__":
    main()
