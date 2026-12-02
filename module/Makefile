# Out-of-tree build of the deliberately-vulnerable module.
# KDIR points at the kernel source tree we build the rest of the project against.
obj-m += vuln.o

# Stack-canary toggle
#   make -> CANARY=0 (default): no canary
#   make CANARY=1 -> canary ON
CANARY ?= 0
ifeq ($(CANARY),0)
ccflags-y += -fno-stack-protector
else
ccflags-y += -fstack-protector-strong
endif

KDIR ?= $(abspath $(CURDIR)/../linux-6.6.63)

all:
	$(MAKE) -C $(KDIR) M=$(CURDIR) modules
clean:
	$(MAKE) -C $(KDIR) M=$(CURDIR) clean
