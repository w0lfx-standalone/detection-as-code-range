#!/usr/bin/env bash
set -euo pipefail

RAW_IMG="/mnt/Fast_data/vm-images/debian-12-genericcloud-amd64.qcow2"
GOLDEN_IMG="/mnt/Fast_data/vm-images/debian-12-range-golden.qcow2"
WORK_IMG="/mnt/Fast_data/vm-images/range-bake-work.qcow2"
SEED_ISO="/mnt/Fast_data/vm-images/range-bake-seed.iso"
TMP_DIR="$(mktemp -d)"
QEMU_PID=""

cleanup() {
  if [[ -n "$QEMU_PID" ]] && kill -0 "$QEMU_PID" 2>/dev/null; then
    kill "$QEMU_PID" >/dev/null 2>&1 || true
    wait "$QEMU_PID" 2>/dev/null || true
  fi
  rm -f "$WORK_IMG" "$SEED_ISO"
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

if [[ ! -f "$RAW_IMG" ]]; then
  echo "missing base image: $RAW_IMG"
  exit 1
fi

SRC_IMG="$RAW_IMG"
if [[ -f "$GOLDEN_IMG" ]]; then
  echo "updating existing golden image..."
  SRC_IMG="$GOLDEN_IMG"
else
  echo "creating new golden image from $RAW_IMG..."
fi

cp "$SRC_IMG" "$WORK_IMG"
qemu-img resize "$WORK_IMG" 8G

PUB_KEY="$(cat ~/.ssh/lab_ed25519.pub)"
cat > "$TMP_DIR/user-data" <<EOF
#cloud-config
hostname: bake-tmp
users:
  - name: labadmin
    sudo: ALL=(ALL) NOPASSWD:ALL
    shell: /bin/bash
    ssh_authorized_keys:
      - $PUB_KEY
ssh_pwauth: false
EOF

cat > "$TMP_DIR/meta-data" <<EOF
instance-id: bake-tmp-$(date +%s)
local-hostname: bake-tmp
EOF

cat > "$TMP_DIR/network-config" <<EOF
version: 2
ethernets:
  net0:
    match:
      macaddress: "52:54:00:12:34:56"
    dhcp4: true
EOF

genisoimage -output "$SEED_ISO" -volid cidata -joliet -rock "$TMP_DIR/user-data" "$TMP_DIR/meta-data" "$TMP_DIR/network-config" >/dev/null 2>&1

qemu-system-x86_64 \
  -enable-kvm \
  -m 1536 \
  -smp 2 \
  -display none \
  -serial file:/tmp/bake-serial.log \
  -drive file="$WORK_IMG",if=virtio,format=qcow2 \
  -cdrom "$SEED_ISO" \
  -netdev user,id=net0,hostfwd=tcp::2222-:22 \
  -device virtio-net-pci,netdev=net0,mac=52:54:00:12:34:56 &
QEMU_PID=$!

echo "waiting for bake vm ssh on localhost:2222..."
READY=""
for _ in $(seq 1 40); do
  if ssh -i ~/.ssh/lab_ed25519 -p 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=2 labadmin@127.0.0.1 "true" 2>/dev/null; then
    READY="1"
    break
  fi
  sleep 2
done

if [[ -z "$READY" ]]; then
  echo "failed to reach bake vm over ssh"
  exit 1
fi

echo "baking packages..."
ssh -i ~/.ssh/lab_ed25519 -p 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null labadmin@127.0.0.1 "sudo bash -s" <<'REMOTE'
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get upgrade -y -qq
apt-get install -y -qq \
  nftables ethtool python3-yaml \
  postgresql postgresql-contrib \
  nginx python3-flask python3-psycopg2 \
  nmap curl dnsutils python3-scapy python3-requests netcat-openbsd
apt-get install -y -qq -t bookworm-backports suricata
systemctl disable --now suricata postgresql nginx >/dev/null 2>&1 || true
apt-get clean
rm -rf /var/lib/apt/lists/*
cloud-init clean --logs
sync
poweroff
REMOTE

echo "waiting for bake vm shutdown..."
wait "$QEMU_PID" || true
QEMU_PID=""

echo "compressing golden image to $GOLDEN_IMG..."
qemu-img convert -O qcow2 -c "$WORK_IMG" "${GOLDEN_IMG}.new"
mv "${GOLDEN_IMG}.new" "$GOLDEN_IMG"
chmod a+r "$GOLDEN_IMG"
echo "done: $(ls -lh "$GOLDEN_IMG")"
