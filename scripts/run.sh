#!/usr/bin/env bash
#
# Boot the lab VM in QEMU. Edit the STAGE block to add mitigations
#
set -euo pipefail

KVER=6.6.63
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# --- Mitigations Options:
# Uncomment one CPU + APPEND pair and comment out others.

# --- Easy: No KASLR, no KPTI, SMEP OFF ---
CPU="qemu64"
APPEND="console=ttyS0 nokaslr pti=off oops=panic panic=-1"

# --- Rop Required: NX/ROP. SMEP+SMAP ON ---
# CPU="qemu64,+smep,+smap"
# APPEND="console=ttyS0 nokaslr pti=off oops=panic panic=-1"

# --- Hard: KASLR ON. ---
# CPU="qemu64,+smep,+smap"
# APPEND="console=ttyS0 pti=off oops=panic panic=-1"

# Host folder shared into VM over 9p. Must compile exploits on the host, but
# easier to share files without repacking.
mkdir -p "$ROOT/shared"

exec qemu-system-x86_64 \
    -kernel "$ROOT/linux-$KVER/arch/x86/boot/bzImage" \
    -initrd "$ROOT/rootfs.cpio.gz" \
    -append "$APPEND" \
    -cpu "$CPU" \
    -m 256M \
    -nographic \
    -no-reboot \
    -virtfs local,path="$ROOT/shared",mount_tag=host,security_model=none
