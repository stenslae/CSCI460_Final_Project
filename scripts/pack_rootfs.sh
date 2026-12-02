#!/usr/bin/env bash
#
# Pack the initramfs: busybox userland + /init + (if built) vuln.ko
# Re-run this every time the module gets rebuilt.
#
set -euo pipefail

BBVER=1.36.1
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INSTALL="$ROOT/rootfs/_install"

cd "$ROOT"
rm -rf "$INSTALL"
mkdir -p "$INSTALL"

# busybox applets + symlink tree
make -C "busybox-$BBVER" CONFIG_PREFIX="$INSTALL" install >/dev/null

# runtime dirs + init
mkdir -p "$INSTALL"/{proc,sys,dev,etc}
cp "$ROOT/rootfs/init" "$INSTALL/init"
chmod +x "$INSTALL/init"

# the target module, if it's been built
if [ -f "$ROOT/module/vuln.ko" ]; then
    cp "$ROOT/module/vuln.ko" "$INSTALL/vuln.ko"
    echo "[pack] included module/vuln.ko"
else
    echo "[pack] NOTE: no module/vuln.ko yet — booting without a target."
fi

# cpio (newc) + gzip
( cd "$INSTALL" && find . -print0 \
    | cpio --null -o --format=newc 2>/dev/null \
    | gzip -9 ) > "$ROOT/rootfs.cpio.gz"

echo "[pack] wrote $ROOT/rootfs.cpio.gz ($(du -h "$ROOT/rootfs.cpio.gz" | cut -f1))"
