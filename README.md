# detection-as-code-range

Most security labs are either "I ran nmap once in VirtualBox and called it a day" or a 10-page cloud bill waiting to happen.

This is a local, disposable 4-VM cyber range on KVM/libvirt that spins up in ~25 seconds, configures a segmented network (`nftables` + Suricata IDS + web + postgres + attacker) with Ansible, runs automated MITRE ATT&CK tests via `pytest`, fails the build if a firewall or IDS rule breaks, and nukes everything when it's done.

---

## why this exists

Humans edit firewall and IDS rules. Humans also make typos. Changing `policy drop` to `policy accept` or commenting out a Suricata rule in production is a great way to end up on the news.

So instead of pushing rules and hoping for the best, this treats security detections like unit tests:

```text
edit rule -> make up -> make provision -> make test -> pass/fail -> make destroy
```

---

## topology (~4 gb ram total)

```text
host (10.50.0.1) <-- range_mgmt (10.50.0.0/24) --> all 4 vms (ssh / ansible / pytest)

[red-attacker: 10.50.30.50]
         |
         | range_wan (10.50.30.0/24, isolated l2)
         v
[edge-gw-ids: 10.50.30.1 / 10.50.10.1 / 10.50.20.1]  (linux router + nftables + suricata)
         |                                      |
         | range_dmz (10.50.10.0/24, isolated)  | range_internal (10.50.20.0/24, isolated)
         v                                      v
[dmz-web: 10.50.10.10]                    [internal-db: 10.50.20.10]
 (nginx + flask)                           (postgresql corp_db)
```

- `red-attacker` is on its own isolated `wan` bridge so it can't cheat by talking to `dmz-web` over L2—every packet has to cross `edge-gw-ids`.
- `internal-db` only accepts PostgreSQL (`5432`) from `dmz-web`. Direct access from `red-attacker` is dropped and logged (`NFT_DROP_FWD:`).
- All 4 VMs boot from **one** read-only 332 MB Debian 12 cloud image using copy-on-write `.qcow2` overlays.

---

## prerequisites & downloads

Tested on **Pop!\_OS / Ubuntu 24.04 LTS** with hardware KVM (`/dev/kvm`).

1. **System packages + Terraform + Ansible:**
   ```bash
   sudo apt update && sudo apt install -y qemu-kvm libvirt-daemon-system virtinst genisoimage ansible python3-pytest curl gnupg

   # terraform (hashicorp noble repo)
   curl -fsSL https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
   echo "deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com noble main" | sudo tee /etc/apt/sources.list.d/hashicorp.list
   sudo apt update && sudo apt install -y terraform
   ```

2. **Add yourself to `libvirt` and `kvm` groups** (re-login after):
   ```bash
   sudo usermod -aG libvirt,kvm $USER
   ```

3. **Base Debian 12 GenericCloud image (~332 MB):**  
   Download from Debian's official cloud image mirror:  
   https://cloud.debian.org/images/cloud/bookworm/latest/debian-12-genericcloud-amd64.qcow2
   ```bash
   mkdir -p /mnt/Fast_data/vm-images
   curl -L -o /mnt/Fast_data/vm-images/debian-12-genericcloud-amd64.qcow2 \
     https://cloud.debian.org/images/cloud/bookworm/latest/debian-12-genericcloud-amd64.qcow2
   ```
   *(If you put it somewhere else, update `base_image_path` in `terraform/variables.tf`.)*

4. **Lab SSH keypair:**
   ```bash
   ssh-keygen -t ed25519 -f ~/.ssh/lab_ed25519 -N ""
   ```

5. **Ubuntu/Pop!\_OS libvirt backing-file fix:**  
   By default, Ubuntu/Pop!\_OS's `libvirt` security driver blocks QEMU from opening copy-on-write backing files created via `base_volume_id`. In `/etc/libvirt/qemu.conf`, set:
   ```text
   security_driver = "none"
   ```
   Then restart libvirt:
   ```bash
   sudo systemctl restart libvirtd
   ```

---

## usage

**Optional (recommended): bake a golden image once for 100% offline, ~1m runs:**
```bash
make bake        # installs all packages once into debian-12-range-golden.qcow2 (re-run anytime to update)
```

**Run the lab:**
```bash
make lint        # syntax check terraform, ansible, python, and bake.sh
make up          # create networks, cow disks, cloud-init isos, and boot 4 vms
make provision   # configure router, nftables, suricata, web app, postgres, attacker tools
make test        # run the 6 pytest assertions and print coverage.md
make destroy     # delete all 4 vms, disks, and virtual networks
```

> **Note on offline mode:** If `debian-12-range-golden.qcow2` exists, `make up` automatically uses it as the backing image and `make provision` skips `apt` completely—so the whole `up -> provision -> test -> destroy` loop works offline in ~1 minute.

Or run the entire lifecycle in one shot (always cleans up even if tests fail):

```bash
make ci-run
```

---

## what `make test` actually checks

| Test | MITRE | What happens | Expected result |
| :--- | :--- | :--- | :--- |
| `test_t1046_syn_scan` | `T1046` | `nmap -sS` from `red-attacker` to `dmz-web` | Suricata SID `1000001` in `eve.json` |
| `test_t1190_web_exploit_sqli` | `T1190` | `UNION SELECT` HTTP request to `/search` | Suricata SID `1000002` in `eve.json` |
| `test_t1021_lateral_movement_blocked` | `T1021` | `nc` from `red-attacker` to `internal-db:5432` | Blocked + `NFT_DROP_FWD:` in kernel log |
| `test_t1048_003_dns_exfiltration` | `T1048.003` | Long base32-like DNS query from `dmz-web` | Suricata SID `1000004` in `eve.json` |
| `test_t1071_anomalous_tls_ja4` | `T1071` | Python TLS client to local sinkhole on gw | SID `1000005` + `tls.ja3`/`ja4` logged |
| `test_negative_normal_health_check` | Negative | Normal `curl /health` | `200 OK` and `0` alerts fired |

---

## regression demo (break it on purpose)

Want to see it catch a real mistake?

**Break the firewall:**
```bash
sed -i 's/policy drop;/policy accept;/' detections/nftables/gateway.nft
make provision && make test
# test_t1021_lateral_movement_blocked FAILS
```

**Break an IDS rule:**
```bash
sed -i 's/^alert dns/# alert dns/' detections/suricata/custom.rules
make provision && make test
# test_t1048_003_dns_exfiltration FAILS
```

Fix it back, run `make provision && make test`, and you're back to `6 passed`.

---

## repo layout

- `terraform/` — `dmacvicar/libvirt` networks, cloud-init templates, cow disks, 4 vms
- `ansible/` — dynamic inventory (`inventory.py` reading `terraform output -json`) + 4 roles
- `detections/` — `nftables/gateway.nft` and `suricata/custom.rules`
- `tests/` — `attacks.py` + `test_detections.py`
- `scripts/bake.sh` — builds/updates the golden `.qcow2` image for offline runs
- `scripts/report.py` — turns `results.xml` into a `coverage.md` score summary
- `ci/sec-ci.yml` — self-hosted github actions workflow template (move to `.github/workflows/` if using actions)
- `Makefile` — `bake`, `lint`, `up`, `provision`, `test`, `destroy`, `ci-run`
