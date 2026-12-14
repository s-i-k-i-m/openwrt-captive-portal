SHELL := /bin/sh
ROUTER ?= root@192.168.1.1
KEY ?= $(HOME)/.ssh/id_ed25519_router

SHELLS := portal/portal portal/cgi-bin/api portal/cgi-bin/admin \
	portal/install.sh portal/init.d/portal portal/rollback-guard.sh \
	portal/make-usb-installer.sh portal/selftest.sh portal/selftest-admin.sh

.PHONY: help test syntax dist install iso clean

help:
	@echo "make test     run shell syntax checks and both test suites"
	@echo "make dist     build portal/portal-install.sh (single-file USB installer)"
	@echo "make install  install/upgrade on the router over ssh"
	@echo "make iso      build a bootable x86-64 image inside docker (see iso/)"
	@echo "make clean    remove generated files"

syntax:
	@for f in $(SHELLS); do sh -n $$f || exit 1; done
	@echo "syntax ok"

test: syntax
	@cd portal && sh selftest.sh
	@cd portal && sh selftest-admin.sh
	@echo "all tests passed"

dist:
	@sh portal/make-usb-installer.sh

install:
	@cd portal && ROUTER=$(ROUTER) KEY=$(KEY) ./install.sh

iso:
	@cd iso && ./build.sh

clean:
	@rm -rf dist portal/portal-install.sh iso/out iso/work iso/imagebuilder-*
	@echo "cleaned"
