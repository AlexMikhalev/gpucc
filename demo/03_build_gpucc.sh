#!/usr/bin/env bash
# Step 3 (gpucc Side — strictly inside ./demo/gpucc-linux/):
# Compile ALL 1,648/1,648 C files of Expanded Linux 6.12.6 SMP on NVIDIA RTX 3090 with gpucc.
# Safe to run concurrently alongside ./demo/01_build_gcc.sh!
#
# Usage:
#   ./demo/03_build_gpucc.sh           # Both cold start (~1.0s) AND warm daemon via gpucc-client (~0.56s)
#   ./demo/03_build_gpucc.sh --cold    # Cold start only (zero daemon, builds K=20 Multi-PCH from scratch)
#   ./demo/03_build_gpucc.sh --daemon  # Resident daemon + zero-CUDA gpucc-client (~0.56s warm rebuild)

set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"
check_gpucc_side

MODE="both"
KEEP_DAEMON=0
while [ $# -gt 0 ]; do
    case "$1" in
        --cold)        MODE="cold"; shift ;;
        --daemon|--warm) MODE="daemon"; shift ;;
        --both)        MODE="both"; shift ;;
        --keep-daemon) KEEP_DAEMON=1; shift ;;
        *) echo "Unknown option: $1" >&2; exit 1 ;;
    esac
done

run_cold() {
    banner "gpucc SIDE (./demo/gpucc-linux): Cold Start (Zero Daemon, Builds K=20 Multi-PCH)"
    rm -rf "$GPUCC_OUT" && mkdir -p "$GPUCC_OUT"
    T0=$(date +%s.%N)
    OUT=$(cd "$GPUCC_LINUX_DIR" && "$GPUCC" "${GPUCC_LINUX_FLAGS[@]}" --outdir "$GPUCC_OUT" "@${GPUCC_CFILES}")
    T1=$(date +%s.%N)
    echo "$OUT"
    WALL_MS=$(echo "$OUT" | sed -n 's/.*Wall_Total=\([0-9.]*\)ms.*/\1/p' | tail -n1)
    PROC_S=$(python3 -c "print(f'{${T1} - ${T0}:.3f}')")
    WALL_S=$(python3 -c "print(f'{float(\"${WALL_MS:-0}\")/1000.0:.3f}')")
    echo "$WALL_S" > "$GPUCC_COLD_TIME_FILE"
    N_OBJS=$(find "$GPUCC_OUT" -maxdepth 1 -name '*.o' | wc -l)
    echo -e "${C_GREEN}[gpucc Cold] Emitted ${N_OBJS}/1648 .o files | Compiler Wall=${WALL_S} s (Process Wall=${PROC_S} s)${C_RESET}"
}

run_daemon() {
    banner "gpucc SIDE (./demo/gpucc-linux): Resident Daemon + Zero-CUDA gpucc-client"
    if [ ! -S "$DAEMON_SOCK" ]; then
        echo -e "${C_DIM}Starting resident gpucc daemon (${DAEMON_SOCK})...${C_RESET}"
        "$GPUCC" --daemon --daemon-sock "$DAEMON_SOCK" >/dev/null 2>&1 &
        for _ in $(seq 1 100); do
            [ -S "$DAEMON_SOCK" ] && break
            sleep 0.05
        done
        echo -e "${C_YELLOW}--- Warmup Run (populates mtime-validated VRAM VFS + Pass0 + K=20 Multi-PCH cache) ---${C_RESET}"
        rm -rf "$GPUCC_OUT" && mkdir -p "$GPUCC_OUT"
        (cd "$GPUCC_LINUX_DIR" && "$GPUCC_CLIENT" --daemon-sock "$DAEMON_SOCK" "${GPUCC_LINUX_FLAGS[@]}" --outdir "$GPUCC_OUT" "@${GPUCC_CFILES}")
        echo ""
    fi

    echo -e "${C_YELLOW}--- Warm Daemon Rebuild (all 1,648 .o files to fresh --outdir) ---${C_RESET}"
    rm -rf "$GPUCC_OUT" && mkdir -p "$GPUCC_OUT"
    T0=$(date +%s.%N)
    OUT=$(cd "$GPUCC_LINUX_DIR" && "$GPUCC_CLIENT" --daemon-sock "$DAEMON_SOCK" "${GPUCC_LINUX_FLAGS[@]}" --outdir "$GPUCC_OUT" "@${GPUCC_CFILES}")
    T1=$(date +%s.%N)
    echo "$OUT"
    PROC_S=$(python3 -c "print(f'{${T1} - ${T0}:.3f}')")
    WALL_MS=$(echo "$OUT" | sed -n 's/.*Wall_Total=\([0-9.]*\)ms.*/\1/p' | tail -n1)
    WALL_S=$(python3 -c "print(f'{float(\"${WALL_MS:-0}\")/1000.0:.3f}')")
    echo "$PROC_S" > "$GPUCC_WARM_TIME_FILE"
    N_OBJS=$(find "$GPUCC_OUT" -maxdepth 1 -name '*.o' | wc -l)
    echo -e "${C_GREEN}[gpucc Warm Daemon] Emitted ${N_OBJS}/1648 .o files | Wall=${WALL_S} s (gpucc-client proc=${PROC_S} s)${C_RESET}"

    if [ "$KEEP_DAEMON" -eq 0 ]; then
        "$GPUCC_CLIENT" --daemon-stop --daemon-sock "$DAEMON_SOCK" >/dev/null 2>&1 || true
        rm -f "$DAEMON_SOCK"
    fi
}

case "$MODE" in
    cold)   run_cold ;;
    daemon) run_daemon ;;
    both)   run_cold; run_daemon ;;
esac
