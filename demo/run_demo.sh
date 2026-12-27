#!/usr/bin/env bash
# End-to-End Live Demo: GCC (-j16) -> Clean Cache -> gpucc (RTX 3090) -> Link & Boot Linux 6.12.6 SMP in QEMU!
# Usage:
#   ./demo/run_demo.sh                   # Full demo (GCC -j16 -> clean -> gpucc cold+warm -> live QEMU boot)
#   ./demo/run_demo.sh --pause           # Pause for Enter between steps (ideal for live presentations)
#   ./demo/run_demo.sh --daemon          # Show only warm-daemon gpucc-client (~0.56s) in Step 3
#   ./demo/run_demo.sh --cold            # Show only cold-start gpucc (~1.1s) in Step 3
#   ./demo/run_demo.sh --kbuild          # Run full Kbuild `make clean && make -j16 bzImage` in Step 1
#   ./demo/run_demo.sh --skip-gcc        # Skip Step 1 GCC build (quick rehearsal)
#   ./demo/run_demo.sh --auto-qemu       # Use automated QEMU check instead of streaming raw serial output

set -euo pipefail
DEMO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${DEMO_DIR}/common.sh"
check_prereqs

PAUSE=0
SKIP_GCC=0
GCC_ARGS=("-j" "16")
GPUCC_ARGS=("--both")
QEMU_ARGS=("--live")

while [ $# -gt 0 ]; do
    case "$1" in
        --pause)     PAUSE=1; shift ;;
        --skip-gcc)  SKIP_GCC=1; shift ;;
        --kbuild)    GCC_ARGS+=("--kbuild"); shift ;;
        -j|--jobs)   GCC_ARGS=("-j" "$2"); shift 2 ;;
        --cold)      GPUCC_ARGS=("--cold"); shift ;;
        --daemon)    GPUCC_ARGS=("--daemon"); shift ;;
        --both)      GPUCC_ARGS=("--both"); shift ;;
        --auto-qemu) QEMU_ARGS=("--auto"); shift ;;
        *) echo "Unknown option: $1" >&2; exit 1 ;;
    esac
done

maybe_pause() {
    if [ "$PAUSE" -eq 1 ]; then
        echo ""
        read -r -p "Press [Enter] to continue to: $1 ... "
    fi
}

rm -f "$GCC_TIME_FILE" "$GPUCC_COLD_TIME_FILE" "$GPUCC_WARM_TIME_FILE"

if [ "$SKIP_GCC" -eq 0 ]; then
    "${DEMO_DIR}/01_build_gcc.sh" "${GCC_ARGS[@]}"
    maybe_pause "Step 2 (Clean caches)"
fi

"${DEMO_DIR}/02_clean_cache.sh"
maybe_pause "Step 3 (Compile with gpucc on RTX 3090)"

"${DEMO_DIR}/03_build_gpucc.sh" "${GPUCC_ARGS[@]}"

# Print live head-to-head timing comparison before booting QEMU!
if [ -f "$GCC_TIME_FILE" ]; then
    banner "HEAD-TO-HEAD SUMMARY: 1,648-File Expanded Linux 6.12.6 SMP (1.46M LOC)"
    python3 - "$GCC_TIME_FILE" "$GPUCC_COLD_TIME_FILE" "$GPUCC_WARM_TIME_FILE" << 'PYEOF'
import os, sys
gcc_s = float(open(sys.argv[1]).read().strip())
print(f"  GCC -O2 -j16 (CPU)        : {gcc_s:6.3f} s")
if os.path.exists(sys.argv[2]):
    cs = float(open(sys.argv[2]).read().strip())
    print(f"  gpucc Cold Start (GPU)    : {cs:6.3f} s   ({gcc_s/cs:5.1f}x faster than GCC -j16!)")
if os.path.exists(sys.argv[3]):
    ws = float(open(sys.argv[3]).read().strip())
    print(f"  gpucc Warm Daemon (GPU)   : {ws:6.3f} s   ({gcc_s/ws:5.1f}x faster than GCC -j16!)")
PYEOF
fi

maybe_pause "Step 4 (Link bzImage & Boot Live in QEMU -smp 2)"
"${DEMO_DIR}/04_link_and_boot_qemu.sh" "${QEMU_ARGS[@]}"
