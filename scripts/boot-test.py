#!/usr/bin/env python3
"""Boot a disposable copy of the exact candidate under UEFI/TCG and exercise userspace."""
import os
import pathlib
import re
import select
import shutil
import subprocess
import sys
import time

disk, work, log = map(pathlib.Path, sys.argv[1:4])
code = pathlib.Path("/usr/share/OVMF/OVMF_CODE_4M.fd")
vars_template = pathlib.Path("/usr/share/OVMF/OVMF_VARS_4M.fd")
if not code.is_file() or not vars_template.is_file():
    raise SystemExit("OVMF 4M firmware not found")
vm_disk = work / "vm-disk.img"
nvram = work / "vm-vars.fd"
shutil.copyfile(disk, vm_disk)
shutil.copyfile(vars_template, nvram)
args = [
    "qemu-system-x86_64", "-machine", "q35,accel=tcg", "-cpu", "max",
    "-m", "1024", "-smp", "2", "-display", "none", "-monitor", "none",
    "-serial", "stdio", "-no-reboot",
    "-drive", f"if=pflash,format=raw,readonly=on,file={code}",
    "-drive", f"if=pflash,format=raw,file={nvram}",
    "-drive", f"if=ide,format=raw,file={vm_disk}",
    "-nic", "user,model=e1000e,restrict=on",
]
cmd = (
    "if test -d /sys/firmware/efi && "
    "test \"$(uname -r)\" = 6.12.112 && "
    "grep -q ' /overlay ' /proc/mounts && "
    "test -w /overlay && "
    "touch /overlay/.ci-probe && rm /overlay/.ci-probe && "
    "block info && tc -V && iptables -V && curl --version && "
    "apk info -e kmod-tun && apk info -e sqm-scripts && "
    "ip link show eth0; then printf '\\n%s\\n' OPENWRT_VM_PASS; "
    "else printf '\\n%s\\n' OPENWRT_VM_FAIL; fi\n"
)
p = subprocess.Popen(args, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
deadline = time.monotonic() + 300
buffer = b""
sent_enter = False
sent_cmd = False
try:
    with open(log, "wb") as output:
        while time.monotonic() < deadline:
            if select.select([p.stdout], [], [], 1)[0]:
                chunk = os.read(p.stdout.fileno(), 65536)
                if not chunk:
                    break
                output.write(chunk)
                output.flush()
                sys.stdout.buffer.write(chunk)
                sys.stdout.buffer.flush()
                buffer = (buffer + chunk)[-65536:]
                if not sent_enter and b"Please press Enter" in buffer:
                    p.stdin.write(b"\n")
                    p.stdin.flush()
                    sent_enter = True
                if not sent_cmd and re.search(rb"root@[^\r\n]+:.*#\s*$", buffer):
                    p.stdin.write(cmd.encode())
                    p.stdin.flush()
                    sent_cmd = True
                if re.search(rb"(?m)^OPENWRT_VM_FAIL\r?$", buffer):
                    raise SystemExit("UEFI guest smoke test failed")
                if sent_cmd and re.search(rb"(?m)^OPENWRT_VM_PASS\r?$", buffer):
                    print("UEFI boot and guest smoke test passed")
                    break
            if p.poll() is not None:
                raise SystemExit(f"QEMU exited unexpectedly: {p.returncode}")
        else:
            raise SystemExit("UEFI boot test timed out")
        if not sent_cmd or not re.search(rb"(?m)^OPENWRT_VM_PASS\r?$", buffer):
            raise SystemExit("UEFI guest did not report success")
finally:
    p.terminate()
    try:
        p.wait(timeout=10)
    except subprocess.TimeoutExpired:
        p.kill()
        p.wait()
