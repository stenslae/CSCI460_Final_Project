#!/usr/bin/env bash
#
# Same as run.sh but with a gdb stub, frozen at boot so you can set
# breakpoints before anything runs.
#
#   Terminal A:  ./scripts/debug.sh
#   Terminal B:  cd linux-6.6.63 && gdb vmlinux -ex 'target remote :1234'
#
# Breaking on a vmlinux symbol works by name:   (gdb) break commit_creds
# Breaking inside the module doesn't. in the guest: grep ' do_overflow' /proc/kallsyms
# and in gdb break on that raw address:    (gdb) break *0xffffffffc0XXXXXX
#
set -euo pipefail

KVER=6.6.63
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Keep these matched to whatever stage you're debugging in run.sh.
CPU="qemu64"
APPEND="console=ttyS0 nokaslr pti=off oops=panic panic=-1"

# Host folder shared into the VM over 9p
mkdir -p "$ROOT/shared"

echo "[debug] gdb stub on :1234, CPU frozen. Connect gdb, then 'continue'."
exec qemu-system-x86_64 \
    -kernel "$ROOT/linux-$KVER/arch/x86/boot/bzImage" \
    -initrd "$ROOT/rootfs.cpio.gz" \
    -append "$APPEND" \
    -cpu "$CPU" \
    -m 256M \
    -nographic \
    -no-reboot \
    -virtfs local,path="$ROOT/shared",mount_tag=host,security_model=none \
    -s -S
