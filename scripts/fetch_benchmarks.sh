#!/usr/bin/env bash
set -euo pipefail
mkdir -p benchmarks && cd benchmarks

# 5 Mid-Scale Open-Source C99 Codebases (178 files, 460K LOC)
[ -d zlib-1.3.1 ] || curl -sL https://github.com/madler/zlib/releases/download/v1.3.1/zlib-1.3.1.tar.gz | tar xz
[ -d lua-5.4.7 ] || curl -sL https://www.lua.org/ftp/lua-5.4.7.tar.gz | tar xz
[ -d zstd-1.5.6 ] || curl -sL https://github.com/facebook/zstd/releases/download/v1.5.6/zstd-1.5.6.tar.gz | tar xz
[ -d mbedtls-2.28.9 ] || curl -sL https://github.com/Mbed-TLS/mbedtls/archive/refs/tags/v2.28.9.tar.gz | tar xz
[ -d sqlite-amalgamation-3470200 ] || (curl -sL https://www.sqlite.org/2024/sqlite-amalgamation-3470200.zip -o sqlite.zip && unzip -q -o sqlite.zip && rm -f sqlite.zip)

# Large-Scale Codebases (FFmpeg 7.1 + Linux 6.12.6 Kernel) when --all is passed
if [ "${1:-}" = "--all" ]; then
  if [ ! -d ffmpeg-7.1 ]; then
    curl -sL https://ffmpeg.org/releases/ffmpeg-7.1.tar.xz | tar xJ
    (cd ffmpeg-7.1 && ./configure --disable-asm --disable-inline-asm --disable-x86asm \
      --disable-doc --disable-programs --disable-network --disable-autodetect \
      --disable-zlib --disable-bzlib --disable-lzma)
  fi
  if [ ! -d linux-6.12.6 ]; then
    curl -sL https://cdn.kernel.org/pub/linux/kernel/v6.x/linux-6.12.6.tar.xz | tar xJ
    (cd linux-6.12.6 && make ARCH=x86_64 defconfig && make -j"$(nproc)" ARCH=x86_64 prepare)
  fi
fi

echo "Benchmark codebases fetched cleanly."
