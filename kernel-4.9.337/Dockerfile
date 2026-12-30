# Pinned official Ubuntu 18.04 amd64 base; used only as an isolated legacy build host.
FROM ubuntu@sha256:dca176c9663a7ba4c1f0e710986f5a25e672842963d95b960191e2d9f7185ebe
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates git build-essential gcc-aarch64-linux-gnu gcc-7-aarch64-linux-gnu=7.5.0-3ubuntu1~18.04cross1 bc bison flex libssl-dev libelf-dev kmod python python3 python3-distutils perl cpio device-tree-compiler file xz-utils rsync && rm -rf /var/lib/apt/lists/*
RUN aarch64-linux-gnu-gcc -dumpfullversion | grep -Fx 7.5.0 && aarch64-linux-gnu-gcc -dumpmachine | grep -Fx aarch64-linux-gnu
