#!/usr/bin/env bash
# Set up two completely isolated Linux 6.12.6 SMP kernel folders inside ./demo/
# for true simultaneous side-by-side GCC vs gpucc compilation & QEMU boot:
#   ./demo/gcc-linux/    (owned exclusively by GCC)
#   ./demo/gpucc-linux/  (owned exclusively by gpucc + QEMU)
# Usage:
#   ./demo/setup_side_by_side.sh               # Initialize any missing folders
#   ./demo/setup_side_by_side.sh --reset       # Rebuild both folders fresh from /tmp/linux-boot-ext
#   ./demo/setup_side_by_side.sh --reset-gcc   # Reset only ./demo/gcc-linux (e.g. after `make clean`)

set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

RESET_GCC=0
RESET_GPUCC=0
while [ $# -gt 0 ]; do
    case "$1" in
        --reset)       RESET_GCC=1; RESET_GPUCC=1; shift ;;
        --reset-gcc)   RESET_GCC=1; shift ;;
        --reset-gpucc) RESET_GPUCC=1; shift ;;
        *) echo "Unknown option: $1" >&2; exit 1 ;;
    esac
done

for p in "$SRC_LINUX_EXT_DIR" "$SRC_LINUX_EXT_REF" "$SRC_LINUX_EXT_CFILES" "$SRC_INITRAMFS_EXT"; do
    if [ ! -e "$p" ]; then
        echo "ERROR: Required source asset missing: $p" >&2
        exit 1
    fi
done

mkdir -p "$DEMO_WORK"

banner "Setting Up Isolated Side-by-Side Demo Folders in ./demo/"

if [ "$RESET_GCC" -eq 1 ] || [ ! -d "$GCC_LINUX_DIR" ]; then
    echo "1. Creating isolated GCC kernel tree -> ${GCC_LINUX_DIR} ..."
    rm -rf "$GCC_LINUX_DIR"
    cp -a "$SRC_LINUX_EXT_DIR" "$GCC_LINUX_DIR"
else
    echo "1. Keeping existing ${GCC_LINUX_DIR} (pass --reset-gcc to refresh)."
fi

if [ "$RESET_GPUCC" -eq 1 ] || [ ! -d "$GPUCC_LINUX_DIR" ]; then
    echo "2. Creating isolated gpucc kernel tree -> ${GPUCC_LINUX_DIR} ..."
    rm -rf "$GPUCC_LINUX_DIR"
    cp -a "$SRC_LINUX_EXT_DIR" "$GPUCC_LINUX_DIR"
else
    echo "2. Keeping existing ${GPUCC_LINUX_DIR} (pass --reset-gpucc to refresh)."
fi

if [ "$RESET_GPUCC" -eq 1 ] || [ ! -d "$GPUCC_REF_DIR" ]; then
    echo "3. Copying reference .S/.a objects -> ${GPUCC_REF_DIR} ..."
    rm -rf "$GPUCC_REF_DIR"
    cp -a "$SRC_LINUX_EXT_REF" "$GPUCC_REF_DIR"
fi

cp -f "$SRC_INITRAMFS_EXT" "$INITRAMFS_EXT"

# Rewrite the 1,648-file lists so each side points strictly to its own folder!
python3 - "$SRC_LINUX_EXT_DIR" "$SRC_LINUX_EXT_CFILES" "$GCC_LINUX_DIR" "$GCC_CFILES" "$GPUCC_LINUX_DIR" "$GPUCC_CFILES" << 'PYEOF'
import os, sys
src_dir, src_list, gcc_dir, gcc_out, gpu_dir, gpu_out = sys.argv[1:7]
lines = [l.strip() for l in open(src_list) if l.strip()]
gcc_lines = [os.path.join(gcc_dir, os.path.relpath(p, src_dir)) for p in lines]
gpu_lines = [os.path.join(gpu_dir, os.path.relpath(p, src_dir)) for p in lines]
open(gcc_out, "w").write("\n".join(gcc_lines) + "\n")
open(gpu_out, "w").write("\n".join(gpu_lines) + "\n")
print(f"4. Wrote {len(gcc_lines)} GCC paths -> {gcc_out}")
print(f"   Wrote {len(gpu_lines)} gpucc paths -> {gpu_out}")
PYEOF

mkdir -p "$GCC_OUT" "$GPUCC_OUT"
echo -e "${C_GREEN}[Setup Ready] Isolated folders ready for parallel side-by-side execution:${C_RESET}"
echo "  GCC folder  : ${GCC_LINUX_DIR}"
echo "  gpucc folder: ${GPUCC_LINUX_DIR}"
