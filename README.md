# CSCI460 Final Project

## Lab Configuration

### Prerequisites
You'll need a Unix-like system with the following set up:
- qemu-system-x86_64
- standard utilites: gcc, make, binutils, etc.
- standard zipping tools that should be included in UNIX systems

This should work automatically on WSL2 or any linux machine.

### Build Setup
1. Download The Following into this repo:
- Busybox 1.36.1: https://busybox.net/downloads/busybox-1.36.1.tar.bz2
- Linux 6.6.63: https://cdn.kernel.org/pub/linux/kernel/v6.x/linux-6.6.63.tar.xz

2. Install the following packages (Debian/Ubuntu):
```bash
sudo apt install -y build-essential libelf-dev libssl-dev flex bison bc cpio wget qemu-system-x86
```

3. Run this:
```bash
cd scripts/
./setup.sh
```

build.sh extracts the zip files, configures the kernel, then compiles the kernel with the vmlinux option as a bzImage (for QEMU). It then compiles busybox (the bare-bones userspace) for this project. It then compiles the module (see [Compiling the Kernel Module](#compiling-the-kernel-module)), and then hands off to the packer.

### Kernel Module
This is a simple char driver that works as follows:

There's an option to take a user argument, and save it into a 128 byte buffer,
without checking its size.

Kernel Code:
``` c
#define VULN_OVERFLOW _IOW('V', 1, struct v_req)

struct v_req {
    unsigned long len;      // how many bytes to copy
    void __user *buf;       // where (in userspace) to copy them from
};

static long v_ioctl(...) {
...
case VULN_OVERFLOW:
    if (copy_from_user(&user_req, (void __user *)arg, sizeof(user_req)))
        return -EFAULT;
    do_overflow(&user_req);
    return 0;
...
```

Usage Example:
``` c
struct v_req req;
char payload[512];
req.len = sizeof(payload);
req.buf = payload;
ioctl(fd, VULN_OVERFLOW, &req);
```

Then there is a way to measure how often vulndev is opened, and output a struct with an ioctl call to give some stats about the module's state:

Kernel Code:
```c
/* "export" the macro for the userspace */
#define VULN_STATE _IOR('V', 2, struct v_stat)

/* struct that stores all the details, padding for alignment */
struct v_stat {
    unsigned int type;
    unsigned int capacity;
    unsigned int nr_opens;
    unsigned long reserved;
};
...

static long v_ioctl(...){
    ...
/* VULN_STATE ioctl command, takes the stat, fills the details, and sends it
 * back to the user. */
case VULN_STATE: {
    struct v_stat info;
    info.type = 1;
    info.capacity = 128;
    info.nr_opens = atomic_read(&open_count);
    info.reserved = 0;
    /* BUG: copy out leak_len bytes from a 24-byte struct. */
    if (copy_out((void __user *)arg, &info, leak_len)) {
        return -EFAULT;
    }
    return 0;
        ...
}
```

Example Usage:
``` c
int fd = open("/dev/vulndev", O_RDWR);
ioctl(fd, VULN_STATE, &data);
```

This one uses a misc device, this is an easy way to avoid allocations on our end and dealing with cdev stuff, so the kernel can give us a device node under a shared major and picks a free major. Our module describes our device as vulndev with universal read/write permissions, so everyone can use this driver. We also have an operations table that maps userspace syscalls to handlers: opening vulndev and ioctl() calls.
``` c
static const struct file_operations v_fops = {
    .owner = THIS_MODULE,
    .open = v_open,
    .unlocked_ioctl = v_ioctl,
};
static struct miscdevice v_dev = {
    .minor = MISC_DYNAMIC_MINOR,
    .name = "vulndev",
    .fops = &v_fops,
    .mode = 0666,
};
```

Lastly, it has the classic module setup at the end. It initializes the module, registers the divce, exits the module and deregisters it and pins the liscense, author, description, and the init/exit for insmod/rmmod, respectively:
``` c
/* standard init function, register the device */
static int __init my_init(void)
{
    pr_info("The vuln module has been loaded!\n");
    return misc_register(&v_dev);
}

/* standard exit function */
static void __exit my_exit(void)
{
    /* deregister the "device" you have */
    misc_deregister(&v_dev);
    pr_info("The vuln module has been unloaded...\n");
}

/* need these for module id */
module_init(my_init);
module_exit(my_exit);
MODULE_LICENSE("GPL");
MODULE_AUTHOR("Emma stensland");
MODULE_DESCRIPTION("Intentionally Vulnerable Kernel Module");
```

Importantly, it has two bugs in it (the $$$ for exploits):

1. Info Leak
``` c
/* the output struct sent back to userspace, just normal device info.
 * padding hole to align everything */
struct v_stat {
    unsigned int type;
    unsigned int capacity;
    unsigned int nr_opens;
    unsigned long reserved;
};
...
/* Over-read helper. */
static noinline long copy_out(void __user *dst, const void *src, unsigned long len)
{
    return copy_to_user(dst, src, len);
}

/* How many bytes VULN_STATE copies out. Larger than sizeof(struct v_stat)
 * (24 bytes), so the tail of the copy over-reads up the kernel stack into
 * saved RBP / return addresses. */
static unsigned long leak_len = 128;
/* make it modifiable so you can mess around with it */
module_param(leak_len, ulong, 0644);
MODULE_PARM_DESC(leak_len, "bytes VULN_STATE copies out (over-read window)");
...
```

2. Buffer Overflow
``` c
/* prevent FORTIFY_SOURCE or compiler blocking by hiding the dst */
static noinline long copy_here(char *dst, void __user *src, unsigned long len)
{
    /* copy user input into kernel module */
    return copy_from_user(dst, src, len);
}

static noinline void do_overflow(struct v_req *user_req)
{
    /* set up a buffer here */
    char local[128];
    /* trust the supplied input length and buffer, copy into 128 byte buffer */
    if (copy_here(local, user_req->buf, user_req->len)) {
        return;
    }
}
```

### Compiling The Kernel Module
Gets compiled automatically with [setup.sh](scripts/setup.sh) calling [pack_rootfs.sh](scripts/pack_rootfs.sh), code snippet:

``` bash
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

Since this just runs x86_64, the comiling is simple, it just finds the kernel, then compiles with that directory, but puts it in the /module directory.
``` make
KDIR ?= $(abspath $(CURDIR)/../linux-6.6.63)

all:
	$(MAKE) -C $(KDIR) M=$(CURDIR) modules
clean:
	$(MAKE) -C $(KDIR) M=$(CURDIR) clean
```


One unique part is theres an enable/disable option for stack canaries. Use make vuln.c CANARY=1/0, for this enable/disable option.
``` bash
CANARY ?= 0
ifeq ($(CANARY),0)
ccflags-y += -fno-stack-protector
else
ccflags-y += -fstack-protector-strong
endif
```

After that, all artifacts are on the script and will be booted.

### Booting the VM

To boot the artifacts, run the following: [./scripts/run.sh](scripts/run.sh)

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

### ROP Chaining

The full writeup (memory layout and the addresses we call into) lives in [recon.md](learning_stuff/recon.md). The exploit itself is [rop_code.c](shared/rop_code.c) in the shared folder.

[Booting the VM](#booting-the-vm) is covered above. Once the machine is up, statically compile the exploit on the host and run it inside the VM:

``` bash
# on the host
gcc -static -no-pie -O2 -o shared/rop_code shared/rop_code.c

# in the guest
cd /mnt/shared && ./rop_code
```

It auto-checks state: the program prints your uid/privilege info before and after the chain runs, so a successful run shows the uid drop from unprivileged to 0 (root).
