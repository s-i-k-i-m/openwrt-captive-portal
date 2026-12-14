#!/bin/sh
# build.sh - build a bootable x86-64 OpenWrt image with the portal baked in.
#
#   ./build.sh                 # uses the version below
#   VERSION=24.10.4 ./build.sh
#
# Needs: docker + network access to downloads.openwrt.org
# Output: out/openwrt-*-generic-squashfs-combined-efi.img.gz  (write to USB)
#
# On Windows run it from Git Bash with Docker Desktop running.
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
VERSION=${VERSION:-25.12.6}
IMAGE=${IMAGE:-openwrt-portal-imagebuilder}

# Docker Desktop on Windows needs C:/... paths, not the /c/... paths Git Bash
# uses, and MSYS rewrites arguments that look like POSIX paths (it would turn
# the container-side /work/... into a Windows path). Convert the host path
# ourselves and stop the rewriting for docker.
HOST_DIR=$(cygpath -m "$HERE" 2>/dev/null || printf '%s' "$HERE")
run_docker() { MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' docker "$@"; }

command -v docker >/dev/null 2>&1 || {
	echo "docker is required: https://docs.docker.com/engine/install/" >&2
	exit 1
}

echo "== assembling files overlay"
sh "$HERE/make-overlay.sh"

echo "== building tool image ($IMAGE)"
run_docker build -q -t "$IMAGE" "$HOST_DIR"

echo "== building OpenWrt $VERSION x86-64 image"
run_docker run --rm -v "$HOST_DIR:/work" -e VERSION="$VERSION" \
	-e OPENWRT_MIRROR="${OPENWRT_MIRROR:-https://downloads.openwrt.org}" \
	"$IMAGE" /work/build-image.sh

echo
echo "done. artifacts in $HERE/out:"
ls -lh "$HERE/out"
echo
echo "write it to a USB stick:"
echo "  Linux:   xz -dc out/*.img.gz | sudo dd of=/dev/sdX bs=4M conv=fsync status=progress"
echo "  Windows: gunzip -k out/*.img.gz, then write out/*.img with balenaEtcher or Rufus"
echo "or build a live ISO:  ./mkiso.sh"
