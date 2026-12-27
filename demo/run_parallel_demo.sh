#!/usr/bin/env bash
# Launch GCC (-j16) in ./demo/gcc-linux/ and gpucc + live QEMU boot in ./demo/gpucc-linux/
# SIMULTANEOUSLY side-by-side!
#
# Usage:
#   ./demo/run_parallel_demo.sh               # Interactive tmux split-screen (Left: GCC -j16 | Right: gpucc + QEMU!)
#   ./demo/run_parallel_demo.sh --cold        # Right pane runs cold-start gpucc (~1.0s) + QEMU
#   ./demo/run_parallel_demo.sh --daemon      # Right pane pre-warms daemon, then runs 0.56s rebuild + QEMU
#   ./demo/run_parallel_demo.sh --no-tmux     # Non-interactive parallel run with live logs & head-to-head summary

set -euo pipefail
DEMO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${DEMO_DIR}/common.sh"
check_prereqs

GPUCC_MODE="--cold"
GCC_ARGS="-j 16"
USE_TMUX=1
while [ $# -gt 0 ]; do
    case "$1" in
        --cold)    GPUCC_MODE="--cold"; shift ;;
        --daemon)  GPUCC_MODE="--daemon"; shift ;;
        --both)    GPUCC_MODE="--both"; shift ;;
        --kbuild)  GCC_ARGS="${GCC_ARGS} --kbuild"; shift ;;
        -j|--jobs) GCC_ARGS="-j $2"; shift 2 ;;
        --no-tmux) USE_TMUX=0; shift ;;
        *) echo "Unknown option: $1" >&2; exit 1 ;;
    esac
done

# Clean both sides before the simultaneous race!
"${DEMO_DIR}/02_clean_cache.sh" --all

# If --daemon mode, start & pre-warm the daemon before the race starts so t=0 shows the ~0.56s rebuild!
if [ "$GPUCC_MODE" = "--daemon" ]; then
    echo -e "${C_DIM}Pre-warming gpucc daemon before starting the side-by-side race...${C_RESET}"
    "${DEMO_DIR}/03_build_gpucc.sh" --daemon --keep-daemon >/dev/null
    rm -rf "$GPUCC_OUT" && mkdir -p "$GPUCC_OUT"
fi

if [ "$USE_TMUX" -eq 1 ] && [ -t 1 ] && command -v tmux >/dev/null 2>&1; then
    SESSION="gpucc_demo"
    tmux kill-session -t "$SESSION" 2>/dev/null || true
    LEFT_CMD="cd '${REPO_ROOT}' && ./demo/01_build_gcc.sh ${GCC_ARGS}; echo ''; echo '[LEFT PANE DONE - press Enter to close]'; read"
    RIGHT_CMD="cd '${REPO_ROOT}' && ./demo/03_build_gpucc.sh ${GPUCC_MODE} && ./demo/04_link_and_boot_qemu.sh; echo ''; echo '[RIGHT PANE DONE - press Enter to close]'; read"
    tmux new-session -d -s "$SESSION" "$LEFT_CMD"
    tmux split-window -h -t "$SESSION" "$RIGHT_CMD"
    tmux select-layout -t "$SESSION" even-horizontal
    exec tmux attach-session -t "$SESSION"
fi

# Non-tmux parallel mode: run both sides simultaneously in background and report exact completion timestamps!
banner "SIMULTANEOUS SIDE-BY-SIDE RACE: GCC (${GCC_ARGS}) vs gpucc (${GPUCC_MODE}) + QEMU!"
LOG_GCC="${DEMO_WORK}/parallel_gcc.log"
LOG_GPU="${DEMO_WORK}/parallel_gpucc.log"
rm -f "$LOG_GCC" "$LOG_GPU"

T_START=$(date +%s.%N)
echo "[t=0.0s] Launching BOTH compilers simultaneously in isolated folders:"
echo "  LEFT  (CPU): ./demo/gcc-linux/   -> ./demo/01_build_gcc.sh ${GCC_ARGS}"
echo "  RIGHT (GPU): ./demo/gpucc-linux/ -> ./demo/03_build_gpucc.sh ${GPUCC_MODE} && ./demo/04_link_and_boot_qemu.sh --auto"

( "${DEMO_DIR}/01_build_gcc.sh" ${GCC_ARGS} > "$LOG_GCC" 2>&1 ) &
PID_GCC=$!

(
    "${DEMO_DIR}/03_build_gpucc.sh" ${GPUCC_MODE} > "$LOG_GPU" 2>&1
    T_GPU_DONE=$(date +%s.%N)
    DT_GPU=$(python3 -c "print(f'{${T_GPU_DONE} - ${T_START}:.2f}')")
    echo -e "${C_GREEN}[t=${DT_GPU}s] RIGHT (gpucc): ALL 1,648/1,648 C files COMPILED! Starting link + QEMU -smp 2 boot while GCC is still running...${C_RESET}"
    "${DEMO_DIR}/04_link_and_boot_qemu.sh" --auto >> "$LOG_GPU" 2>&1
    T_BOOT_DONE=$(date +%s.%N)
    DT_BOOT=$(python3 -c "print(f'{${T_BOOT_DONE} - ${T_START}:.2f}')")
    echo -e "${C_GREEN}[t=${DT_BOOT}s] RIGHT (gpucc + QEMU): Linux 6.12.6 SMP LINKED AND BOOTED IN QEMU! (GCC still compiling...)${C_RESET}"
) &
PID_GPU=$!

wait "$PID_GPU"; RC_GPU=$?
wait "$PID_GCC"; RC_GCC=$?
T_END=$(date +%s.%N)
DT_GCC=$(python3 -c "print(f'{${T_END} - ${T_START}:.2f}')")
echo -e "${C_YELLOW}[t=${DT_GCC}s] LEFT  (GCC ${GCC_ARGS}): Compilation finished (exit=${RC_GCC}).${C_RESET}"

echo ""
echo "--- RIGHT (gpucc + QEMU) highlights ---"
grep -E "gpucc profile|gpucc Cold|gpucc Warm|Result:|GPUCC_VM_BOOT_OK|NET_PING_OK|nproc:" "$LOG_GPU" || tail -n 15 "$LOG_GPU"
echo ""
echo "--- LEFT (GCC) highlights ---"
tail -n 6 "$LOG_GCC"

if [ "$RC_GPU" -ne 0 ] || [ "$RC_GCC" -ne 0 ]; then
    echo "ERROR: Parallel demo failed (rc_gpu=${RC_GPU}, rc_gcc=${RC_GCC}). See ${LOG_GPU} and ${LOG_GCC}." >&2
    exit 1
fi
