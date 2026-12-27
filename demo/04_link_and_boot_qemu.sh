#!/usr/bin/env bash
# Step 4 (gpucc Side — strictly inside ./demo/gpucc-linux/):
# Link ALL 1,648/1,648 gpucc-compiled .o files into ./demo/gpucc-linux/arch/x86/boot/bzImage
# and boot live in QEMU (-smp 2)! Safe to run while GCC is still compiling ./demo/gcc-linux/!
#
# Usage:
#   ./demo/04_link_and_boot_qemu.sh          # Link bzImage + stream live QEMU serial boot to terminal
#   ./demo/04_link_and_boot_qemu.sh --auto   # Automated link + QEMU boot verification with timeout

set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"
check_gpucc_side

MODE="live"
while [ $# -gt 0 ]; do
    case "$1" in
        --live) MODE="live"; shift ;;
        --auto) MODE="auto"; shift ;;
        *) echo "Unknown option: $1" >&2; exit 1 ;;
    esac
done

N_OBJS=$(find "$GPUCC_OUT" -maxdepth 1 -name '*.o' 2>/dev/null | wc -l || echo 0)
if [ "$N_OBJS" -lt 1648 ]; then
    echo "ERROR: Expected 1,648 .o files in ${GPUCC_OUT}, found ${N_OBJS}. Run ./demo/03_build_gpucc.sh first!" >&2
    exit 1
fi

if [ "$MODE" = "auto" ]; then
    banner "gpucc SIDE: Link 1,648/1,648 .o Files & Automated QEMU -smp 2 Verification"
    python3 "$LINK_BOOT_PY" \
        --root "$GPUCC_LINUX_DIR" \
        --ref "$GPUCC_REF_DIR" \
        --cfiles "$GPUCC_CFILES" \
        --outdir "$GPUCC_OUT" \
        --initrd "$INITRAMFS_EXT" \
        --timeout 45
    exit 0
fi

banner "gpucc SIDE: Linking 1,648/1,648 gpucc .o Files (0 GCC C Objects) -> bzImage"
T0=$(date +%s.%N)
python3 "$LINK_BOOT_PY" \
    --root "$GPUCC_LINUX_DIR" \
    --ref "$GPUCC_REF_DIR" \
    --cfiles "$GPUCC_CFILES" \
    --outdir "$GPUCC_OUT" \
    --initrd "$INITRAMFS_EXT" \
    --link-only
T1=$(date +%s.%N)
LINK_S=$(python3 -c "print(f'{${T1} - ${T0}:.2f}')")
echo -e "${C_GREEN}[Link OK] Linked 1,648/1,648 gpucc C objects -> ${GPUCC_LINUX_DIR}/arch/x86/boot/bzImage in ${LINK_S} s${C_RESET}"

banner "gpucc SIDE: Booting 100% gpucc-Compiled Linux 6.12.6 SMP Live in QEMU (-smp 2)"
echo -e "${C_DIM}Kernel: ${GPUCC_LINUX_DIR}/arch/x86/boot/bzImage | Initrd: ${INITRAMFS_EXT}${C_RESET}"
echo ""

exec qemu-system-x86_64 \
    -kernel "${GPUCC_LINUX_DIR}/arch/x86/boot/bzImage" \
    -initrd "$INITRAMFS_EXT" \
    -smp 2 \
    -cpu max \
    -m 512M \
    -display none \
    -serial stdio \
    -no-reboot \
    -device virtio-net-pci \
    -device virtio-rng-pci \
    -append "console=ttyS0 earlyprintk=serial,0x3f8,115200 rdinit=/init"
