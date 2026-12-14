#!/bin/sh
# mkiso.sh - turn the image built by ./build.sh into a bootable live ISO.
#
#   ./build.sh && ./mkiso.sh
#
# The ISO boots a read-only rootfs that is unpacked into a RAM disk, so the whole
# system (including /etc/portal and the generated nftables include) is writable at
# runtime. Changes are lost on reboot. Needs docker (same tool image).
#
# NOTE: OpenWrt does not ship ISOs for x86; the .img.gz from build.sh is the
# officially supported bootable artifact. This live ISO is a convenience wrapper.
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
IMAGE=${IMAGE:-openwrt-portal-imagebuilder}

# Docker Desktop on Windows needs C:/... paths; Git Bash's MSYS would also
# rewrite the container-side /work/... paths, so it is switched off for docker.
HOST_DIR=$(cygpath -m "$HERE" 2>/dev/null || printf '%s' "$HERE")
run_docker() { MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' docker "$@"; }

if ! ls "$HERE"/out/*rootfs.tar.gz >/dev/null 2>&1; then
	echo "run ./build.sh first: out/*rootfs.tar.gz is missing" >&2
	exit 1
fi

run_docker build -q -t "$IMAGE" "$HOST_DIR"
run_docker run --rm -v "$HOST_DIR:/work" "$IMAGE" /work/mkiso-in-container.sh
ls -lh "$HERE"/out/*.iso
