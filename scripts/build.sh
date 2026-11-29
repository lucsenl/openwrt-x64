#!/usr/bin/env bash
set -Eeuo pipefail
repo="$(cd "$(dirname "$0")/.." && pwd)"
source "$repo/openwrt.env"
[[ "$OPENWRT_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
[[ "$IMAGEBUILDER_SHA256" =~ ^[a-f0-9]{64}$ ]]
work="$(mktemp -d)"
trap 'sudo rm -rf -- "$work"' EXIT
out="$repo/dist"
mkdir -p "$out"
if [[ -n "$(ls -A "$out")" ]]; then
  echo "dist/ must be empty before building" >&2
  exit 1
fi
archive="openwrt-imagebuilder-${OPENWRT_VERSION}-x86-64.Linux-x86_64.tar.zst"
url="https://downloads.openwrt.org/releases/${OPENWRT_VERSION}/targets/x86/64/$archive"
curl --fail --location --retry 3 --output "$work/$archive" "$url"
printf '%s  %s\n' "$IMAGEBUILDER_SHA256" "$work/$archive" | sha256sum -c -
tar --zstd -xf "$work/$archive" -C "$work"
builder="$work/${archive%.tar.zst}"
mapfile -t packages < <(sed -E 's/#.*//; s/^[[:space:]]+//; s/[[:space:]]+$//; /^[[:space:]]*$/d' "$repo/packages.txt")
# Official ImageBuilder defaults + LuCI (stable web interface) + additions.
make -C "$builder" image PROFILE=generic PACKAGES="luci ${packages[*]}" 2>&1 | tee "$out/build.log"
bin="$builder/bin/targets/x86/64"
image="openwrt-${OPENWRT_VERSION}-x86-64-generic-squashfs-combined-efi.img.gz"
test -s "$bin/$image"
mapfile -t manifests < <(find "$bin" -maxdepth 1 -name '*.manifest' -type f)
test "${#manifests[@]}" -eq 1
cp "$bin/$image" "$out/"
cp "${manifests[0]}" "$out/packages.manifest"
cp "$repo/packages.txt" "$repo/openwrt.env" "$out/"
# Extract the actual disk image, read partition 2's byte offset and unpack its SquashFS.
gzip -dc "$out/$image" > "$work/disk.img"
sfdisk --json "$work/disk.img" > "$work/partitions.json"
# A prior release was checked against the physical SSD by the terminal agent.
reference_url="https://github.com/lucsenl/openwrt-x64/releases/download/v25.12.6-build.46273297315.1/openwrt-25.12.6-x86-64-generic-squashfs-combined-efi.img.gz"
curl --fail --location --retry 3 --output "$work/reference.img.gz" "$reference_url"
printf '%s  %s\n' '3a60d88e2be5f764394d47e3a33053147e2311b386615c15b799a2b62f6d79f3' "$work/reference.img.gz" | sha256sum -c -
gzip -dc "$work/reference.img.gz" > "$work/reference.img"
sfdisk --json "$work/reference.img" > "$work/reference-partitions.json"
python3 "$repo/scripts/check-layout.py" "$work/partitions.json" "$work/reference-partitions.json" "$work/disk.img" "$out/layout.json" | tee "$out/layout.log"
offset="$(python3 - "$work/partitions.json" <<'PY'
import json, sys
with open(sys.argv[1]) as f:
    table = json.load(f)["partitiontable"]
assert table["label"] == "gpt"
p = next(p for p in table["partitions"] if p["node"].endswith("img2"))
print(p["start"] * table["sectorsize"])
PY
)"
root="$work/rootfs"
sudo unsquashfs -no-progress -o "$offset" -d "$root" "$work/disk.img"
# Native x86_64 musl loader: check real ELF dependencies/relocations in the image.
# No host /dev, /proc or /sys mounts: this is an isolated userspace smoke test.
{
  echo "Checking requested packages inside final image:"
  for pkg in luci "${packages[@]}"; do
    sudo chroot "$root" /usr/bin/apk info -e "$pkg"
    printf 'OK: %s\n' "$pkg"
  done
  echo "Checking expected kernel package and ABI:"
  sudo chroot "$root" /usr/bin/apk list --installed kernel | grep -F '6.12.112~b4125196ecec75391093e1e2edeba490-r1'
  echo "Checking external Tailscale manager prerequisites:"
  for utility in wget iptables jsonfilter uci sha256sum tar crontab; do
    sudo chroot "$root" /bin/sh -c 'command -v "$1"' sh "$utility"
  done
  sudo find "$root/lib/modules" -type f -name 'tun.ko*' -print | grep '/tun\.ko'
  for forbidden in tailscale luci-app-tailscale-community; do
    if sudo chroot "$root" /usr/bin/apk info -e "$forbidden"; then
      echo "Conflicting package: $forbidden" >&2
      exit 1
    fi
  done
  if sudo chroot "$root" /bin/sh -c 'command -v tailscaled'; then
    echo "Unexpected tailscaled binary" >&2
    exit 1
  fi
  echo "Checking binary dynamic linkage:"
  for bin_name in block tc iptables curl irqbalance; do
    bin_path="$(sudo chroot "$root" /bin/sh -c 'command -v "$1"' sh "$bin_name")"
    resolved="$(sudo python3 "$repo/scripts/resolve-guest-path.py" "$root" "$bin_path")"
    echo "Checking $bin_name ($resolved)"
    sudo readelf -h "$root$resolved" >/dev/null
    if sudo readelf -l "$root$resolved" | grep 'INTERP' >/dev/null; then
      sudo chroot "$root" /lib/ld-musl-x86_64.so.1 --list "$bin_path"
    else
      echo "Static ELF; no dynamic loader required"
    fi
  done
  echo "Executing block info in isolated chroot:"
  sudo chroot "$root" /sbin/block info
} 2>&1 | tee "$out/validation.log"
if grep -Ei 'error loading shared library|error relocating|symbol not found|not found|cannot load' "$out/validation.log"; then
  echo "ABI/runtime validation failed" >&2
  exit 1
fi
python3 "$repo/scripts/boot-test.py" "$work/disk.img" "$work" "$out/qemu.log"
(
  cd "$out"
  sha256sum "$image" packages.manifest packages.txt openwrt.env build.log validation.log layout.json layout.log qemu.log > SHA256SUMS
)
echo "Build and userspace ABI validation passed. Physical boot/extroot test still required."
