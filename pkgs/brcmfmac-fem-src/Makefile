# Out-of-tree build wrapper for the patched brcmfmac (BCM43602 Apple FEM bit).
KDIR ?= /lib/modules/$(shell uname -r)/build
PWD := $(shell pwd)

all:
	$(MAKE) -C $(KDIR) M=$(PWD)/brcm80211/brcmfmac modules

clean:
	$(MAKE) -C $(KDIR) M=$(PWD)/brcm80211/brcmfmac clean
