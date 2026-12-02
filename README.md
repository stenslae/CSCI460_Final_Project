# CSCI460 Final Project

## Background
- Intel SDM Vol. 3
- https://ropemporium.com/
- https://github.com/xairy/linux-kernel-exploitation
- https://github.com/pwndbg/pwndbg
- https://wiki.osdev.org/Security
- https://github.com/a13xp0p0v/linux-kernel-defence-map
- https://lkmidas.github.io/posts/20210123-linux-kernel-pwn-part-1/
- https://pawnyable.cafe/linux-kernel/
- https://sysprog21.github.io/lkmpg/
- https://ir0nstone.gitbook.io/notes

## Todo
- [ ] Make Vuln KM
- [X] Build Configs Decide (linux kernel with simple userspace)
- [X] Make build configs accessible
- [ ] Compile & test K.O.
- [ ] Exploit fun
- [ ] Research mitigation options for expansion
- [ ] Report
- [ ] Demo prep

## Lab Configuration

### Build Setup
1. Download The Following into this repo:
- Busybox 1.36.1: https://busybox.net/downloads/busybox-1.36.1.tar.bz2
- Linux 6.6.63: https://cdn.kernel.org/pub/linux/kernel/v6.x/linux-6.6.63.tar.xz

2. Install the following packages (Debian/Ubuntu):
```bash
sudo apt install -y build-essential libelf-dev libssl-dev flex bison bc cipo wget qemu-system-x86
```

3. Run this:
```bash
cd scripts/
./setup.sh
```

build.sh extracts the zip files, configures the kernel, then compiles the kernel with the vmlinux option as a bzImage (for QEMU). It then compiles busybox (the bare-bones userspace) for this project. It then compiles the module (see Compiling the Kernel Module), and then hands off to the packer.

### Kernel Module


### Compiling The Kernel Module
Gets compiled automatically with setup.sh calling pack_rootfs.sh, code snippet:

```bash
# --- setup.sh:
    make -C module

# --- pack_rootfs.sh:
    # adds busybox applets and /bin/sh
    make -C busybox-1.36.1 CONFIG_PREFIX="$INSTALL" install
    # make empty mount points
    mkdir -p "$INSTALL"/{proc,sys,dev,etc}
    # pid-1 script
    cp rootfs/init "$INSTALL/init"; chmod +x "$INSTALL/init"
    ( cd "$INSTALL" && find . -print0 | cpio --null -o --format=newc | gzip -9 ) > rootfs.cpio.gz
    # bake in the module to the build
    cp "$ROOT/module/vuln.ko" "$INSTALL/vuln.ko"

```
After that, all artifacts are on the script and will be booted.

### Booting the VM

To boot the artifacts, run the following: ./scripts/run.sh

The boot can be modified in a few ways to alter the lab:
1. In run.sh:
Comment out/in the script to set the following options:

```text
# Default, no mitigations
CPU="qemu64"
APPEND="console=ttyS0 nokaslr pti=off oops=panic panic=-1"

# Rop Required
CPU="qemu64,+smep,+smap"
APPEND="console=ttyS0 nokaslr pti=off oops=panic panic=-1"

# KASLR ON
CPU="qemu64,+smep,+smap"
APPEND="console=ttyS0 pti=off oops=panic panic=-1"
```

2. In build.sh:
You'll have to rebuild for this new compiled module following the steps above.
```text
# line 79 - 81
  make -C module clean
  make -C module
  # uncomment and comment out the make above to enable stack canaries
  # make -C module CANARY=1
```

## Exploit Process
