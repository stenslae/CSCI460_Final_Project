/* module.c - a vulnerable module
 *
 * Registers a character device /dev/vulnmod, and world r/w.
 * Any user can open this, but to root you have to exploit bugs
 * and call the kernel's own prepare_kernel_cred() and commit_creds()
 * via rop chain.
 *
 * VULN_OVERFLOW - copy attacker controlled length into fixed 128 byte buffer
 * VULN_STATE - return "device info" struct, but copy out MORE bytes than
 * the handler initializes.
 */
#include <linux/module.h>
#include <linux/init.h>
#include <linux/fs.h>
#include <linux/miscdevice.h>
#include <linux/uaccess.h>
#include <linux/cred.h>

/* kernel i/o, read for state (userspace read) user input (userspace write) */
#define VULN_OVERFLOW _IOW('V', 1, struct v_req)
#define VULN_STATE _IOR('V', 2, struct v_stat)

/* the input request */
struct v_req {
    unsigned long len;
    void __user *buf;
};

/* the output struct sent back to userspace, just normal device info.
 * padding hole to align everything */
struct v_stat {
    unsigned int type;
    unsigned int capacity;
    unsigned int nr_opens;
    unsigned long reserved;
};

/* init open count, atomic so all operations can get counted */
static atomic_t open_count = ATOMIC_INIT(0);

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

static long v_ioctl(struct file *f, unsigned int cmd, unsigned long arg)
{
    struct v_req user_req;

    switch (cmd) {
    case VULN_OVERFLOW:
        /* take arg and put it into req */
        if (copy_from_user(&user_req, (void __user *)arg, sizeof(user_req))) {
            return -EFAULT;
        }
        do_overflow(&user_req);
        return 0;
    case VULN_STATE: {
        struct v_stat info;
        info.type = 1;
        info.capacity = 128;
        info.nr_opens = atomic_read(&open_count);
        info.reserved = 0;
        /* copy out leak_len bytes from a 24-byte struct. */
        if (copy_out((void __user *)arg, &info, leak_len)) {
            return -EFAULT;
        }
        return 0;
    }
    }
    return -ENOTTY;
}

static int v_open(struct inode *ino, struct file *f)
{
    /* count the file operations */
    atomic_inc(&open_count);
    return 0;
}

/* set the operations for the device */
static const struct file_operations v_fops = {
    .owner = THIS_MODULE,
    .open = v_open,
    .unlocked_ioctl = v_ioctl,
};

/* register a misc device with file operations and in world r/w mode (0666) */
static struct miscdevice v_dev = {
    .minor = MISC_DYNAMIC_MINOR,
    .name = "vulndev",
    .fops = &v_fops,
    .mode = 0666,
};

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
