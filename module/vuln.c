#include <linux/module.h>
#include <linux/init.h>

static int __init my_init(void)
{
    pr_info("loaded\n");
    return 0;
}
static void __exit my_exit(void)
{
    pr_info("unloaded\n");
}

module_init(my_init);
module_exit(my_exit);
MODULE_LICENSE("GPL");
