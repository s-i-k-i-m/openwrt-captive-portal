FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates curl wget xz-utils zstd bzip2 gzip tar cpio \
        make gawk file \
        xorriso mtools grub-pc-bin grub-efi-amd64-bin busybox-static \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /work
CMD ["/bin/sh"]
