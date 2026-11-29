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
  echo "Checking /sbin/block dynamic linkage:"
  sudo chroot "$root" /lib/ld-musl-x86_64.so.1 --list /sbin/block
  echo "Executing block info in isolated chroot:"
  sudo chroot "$root" /sbin/block info
} 2>&1 | tee "$out/validation.log"
if grep -Ei 'error loading shared library|error relocating|symbol not found|not found|cannot load' "$out/validation.log"; then
  echo "ABI/runtime validation failed" >&2
  exit 1
fi
(
  cd "$out"
  sha256sum "$image" packages.manifest packages.txt openwrt.env build.log validation.log > SHA256SUMS
)
echo "Build and userspace ABI validation passed. Physical boot/extroot test still required."
