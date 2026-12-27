#!/usr/bin/env bash
# Step 2: Clean build outputs, GPU daemon VRAM caches, and OS buffers.
# Supports cleaning either side independently (safe during side-by-side runs) or both:
#   ./demo/02_clean_cache.sh          # Clean both GCC & gpucc outputs + stop gpucc daemon
#   ./demo/02_clean_cache.sh --gcc    # Clean ONLY GCC output dir
#   ./demo/02_clean_cache.sh --gpucc  # Clean ONLY gpucc output dir + stop gpucc daemon

set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

CLEAN_GCC=0
CLEAN_GPUCC=0
if [ $# -eq 0 ]; then
    CLEAN_GCC=1
    CLEAN_GPUCC=1
else
    while [ $# -gt 0 ]; do
        case "$1" in
            --all)   CLEAN_GCC=1; CLEAN_GPUCC=1; shift ;;
            --gcc)   CLEAN_GCC=1; shift ;;
            --gpucc) CLEAN_GPUCC=1; shift ;;
            *) echo "Unknown option: $1" >&2; exit 1 ;;
        esac
    done
fi

banner "Cleaning Demo Build Outputs & Caches"
mkdir -p "$DEMO_WORK"

if [ "$CLEAN_GCC" -eq 1 ]; then
    echo "1. Clearing GCC demo outputs (${GCC_OUT})..."
    rm -rf "$GCC_OUT" "$GCC_TIME_FILE"
    mkdir -p "$GCC_OUT"
fi

if [ "$CLEAN_GPUCC" -eq 1 ]; then
    echo "2. Clearing gpucc demo outputs (${GPUCC_OUT}) & stopping demo daemon (${DAEMON_SOCK})..."
    rm -rf "$GPUCC_OUT" "$GPUCC_COLD_TIME_FILE" "$GPUCC_WARM_TIME_FILE"
    mkdir -p "$GPUCC_OUT"
    if [ -S "$DAEMON_SOCK" ]; then
        "$GPUCC_CLIENT" --daemon-stop --daemon-sock "$DAEMON_SOCK" >/dev/null 2>&1 || true
        sleep 0.3
    fi
    rm -f "$DAEMON_SOCK"
fi

echo "3. Flushing filesystem buffers (and dropping Linux page cache if permitted)..."
sync
if [ -w /proc/sys/vm/drop_caches ]; then
    echo 3 > /proc/sys/vm/drop_caches 2>/dev/null && echo "   Dropped OS page cache (/proc/sys/vm/drop_caches = 3)." || true
else
    echo -e "   ${C_DIM}(/proc/sys/vm/drop_caches is read-only in this container; sync completed.)${C_RESET}"
fi

echo -n "4. GPU VRAM (used, free): "
nvidia-smi --query-gpu=memory.used,memory.free --format=csv,noheader
echo -e "${C_GREEN}[Clean] Ready.${C_RESET}"
