#!/usr/bin/env bash
#
# Reproducible setup for the kernel ROP lab.
# First: download the bzImage and linux vm and put into this directory:
# https://cdn.kernel.org/pub/linux/kernel/v6.x/linux-6.6.63.tar.xz
# https://busybox.net/downloads/busybox-1.36.1.tar.bz2
#
# Then Run: ./scripts/setup.sh
# (Already done stuff will skip)
#
# Host deps (Debian/Ubuntu):
#   sudo apt install -y build-essential libelf-dev libssl-dev \
#                       flex bison bc cpio wget qemu-system-x86
#
set -euo pipefail

KVER=6.6.63
BBVER=1.36.1

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

KURL="https://cdn.kernel.org/pub/linux/kernel/v6.x/linux-${KVER}.tar.xz"
BBURL="https://busybox.net/downloads/busybox-${BBVER}.tar.bz2"

# fetch/extract kernel
if [ ! -d "linux-${KVER}" ]; then
  [ -f "linux-${KVER}.tar.xz" ] || wget -O "linux-${KVER}.tar.xz" "$KURL"
  echo "[*] extracting linux-${KVER} ..."
  tar xf "linux-${KVER}.tar.xz"
fi

# fetch extract busybox
if [ ! -d "busybox-${BBVER}" ]; then
  [ -f "busybox-${BBVER}.tar.bz2" ] || wget -O "busybox-${BBVER}.tar.bz2" "$BBURL"
  echo "[*] extracting busybox-${BBVER} ..."
  tar xf "busybox-${BBVER}.tar.bz2"
fi

# --- configure kernel ----------------------------------------------------
# Stock x86_64 defconfig + four lab tweaks. Everything mitigation-
# related is left at defconfig defaults (all ON) and toggled at boot time
cd "linux-${KVER}"
if [ ! -f .config ]; then
  make defconfig
  # DWARF5 debug info + gdb helper scripts for exploit debugging
  # puts all symbols (not just exported) in /proc/kallsyms.
  ./scripts/config -e DEBUG_KERNEL \
                   -d DEBUG_INFO_NONE -e DEBUG_INFO_DWARF5 \
                   -e GDB_SCRIPTS \
                   -e KALLSYMS_ALL
  # resolve any other settings
  make olddefconfig
fi

# build the kernel, might take a while depending on your computer.
# NOTE: need the `modules` target too -- it generates Module.symvers, which
# the out-of-tree module build (make -C module) requires to resolve kernel
# symbols. `bzImage` alone does NOT produce it.
if [ ! -f arch/x86/boot/bzImage ] || [ ! -f Module.symvers ]; then
  echo "[*] building kernel + modules (this takes a bit) ..."
  make -j"$(nproc)" bzImage modules
fi
cd "$ROOT"

# build busybox (static userspace)
cd "busybox-${BBVER}"
if [ ! -f busybox ]; then
  echo "[*] building static busybox ..."
  make defconfig
  sed -i 's/^# CONFIG_STATIC is not set/CONFIG_STATIC=y/' .config
  # tc breaks static builds
  sed -i 's/^CONFIG_TC=y/# CONFIG_TC is not set/' .config
  make oldconfig </dev/null
  make -j"$(nproc)"
fi
cd "$ROOT"

# if the kernel module exists, build it
if [ -f module/vuln.c ]; then
  echo "[*] building module/vuln.ko ..."
  make -C module clean
  make -C module
  # uncomment and comment out the make above to enable stack canaries
  # make -C module CANARY=1
else
  echo "[*] module/vuln.c not written yet — skipping (VM boots with no target)"
fi

# pack initramfs to add vuln.ko
./scripts/pack_rootfs.sh

echo
echo "[✓] all set. Boot the VM:   ./scripts/run.sh"
echo "    debug with gdb stub:    ./scripts/debug.sh"
