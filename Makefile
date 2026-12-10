# directory of this Makefile (valid both from the command line and when kbuild includes it)
SRC_DIR := $(patsubst %/,%,$(dir $(abspath $(lastword $(MAKEFILE_LIST)))))

# single source of truth for the version: dkms.conf
PKG_NAME := snd-hda-codec-cs8409
PKG_VER := $(shell sed -n 's/^PACKAGE_VERSION="\(.*\)"/\1/p' $(SRC_DIR)/dkms.conf)

snd-hda-codec-cs8409-objs := patch_cs8409.o patch_cs8409-tables.o
obj-m += snd-hda-codec-cs8409.o

ccflags-y += -DCS8409_DRV_VERSION='"$(PKG_VER)"'

# debug build flags
#ccflags-y += -DCONFIG_SND_DEBUG=1 -DMYSOUNDDEBUGFULL -DAPPLE_PINSENSE_FIXUP -DAPPLE_CODECS -DCONFIG_SND_HDA_RECONFIG=1 -Wno-unused-variable -Wno-unused-function
# normal build flags
ccflags-y += -DAPPLE_PINSENSE_FIXUP -DAPPLE_CODECS -DCONFIG_SND_HDA_RECONFIG=1

KVER ?= $(shell uname -r)
KDIR := /lib/modules/$(KVER)

DKMS_SRC := /usr/src/$(PKG_NAME)-$(PKG_VER)
DKMS_FILES := patch_cs8409.c patch_cs8409-tables.c *.h Makefile dkms.conf

.PHONY: all clean install verify-abi dkms-install dkms-uninstall dkms-remove

all:
	$(MAKE) -C $(KDIR)/build M=$(CURDIR) modules

clean:
	$(MAKE) -C $(KDIR)/build M=$(CURDIR) clean

verify-abi:
	python3 $(SRC_DIR)/scripts/verify-abi.py $(CURDIR)/snd-hda-codec-cs8409.ko

install:
	mkdir -p $(KDIR)/updates/
	cp snd-hda-codec-cs8409.ko $(KDIR)/updates/
	depmod -a $(KVER)

dkms-install:
	@case "$(PKG_VER)" in \
		""|*[!0-9A-Za-z._-]*) echo "Invalid PACKAGE_VERSION in dkms.conf: '$(PKG_VER)'" >&2; exit 1 ;; \
	esac
	@# remove every previously registered version, not just the current one
	for v in $$(dkms status -m $(PKG_NAME) | sed -n 's|^$(PKG_NAME)/\([^,:]*\).*|\1|p' | sort -u); do \
		case "$$v" in ""|*[!0-9A-Za-z._-]*) continue ;; esac; \
		dkms remove -m $(PKG_NAME) -v "$$v" --all; \
		rm -rf "/usr/src/$(PKG_NAME)-$$v"; \
	done
	rm -f "$(KDIR)/updates/snd-hda-codec-cs8409.ko"
	rm -rf "$(DKMS_SRC)"
	mkdir -p "$(DKMS_SRC)"
	cp $(DKMS_FILES) "$(DKMS_SRC)/"
	chown -R root:root "$(DKMS_SRC)"
	chmod -R u=rwX,go=rX "$(DKMS_SRC)"
	dkms add -m $(PKG_NAME) -v "$(PKG_VER)"
	dkms build -m $(PKG_NAME) -v "$(PKG_VER)" -k "$(KVER)"
	dkms install -m $(PKG_NAME) -v "$(PKG_VER)" -k "$(KVER)"

dkms-uninstall:
	for v in $$(dkms status -m $(PKG_NAME) | sed -n 's|^$(PKG_NAME)/\([^,:]*\).*|\1|p' | sort -u); do \
		case "$$v" in ""|*[!0-9A-Za-z._-]*) continue ;; esac; \
		dkms remove -m $(PKG_NAME) -v "$$v" --all || true; \
		rm -rf "/usr/src/$(PKG_NAME)-$$v"; \
	done
	@case "$(PKG_VER)" in ""|*[!0-9A-Za-z._-]*) ;; *) rm -rf "$(DKMS_SRC)" ;; esac

dkms-remove: dkms-uninstall
