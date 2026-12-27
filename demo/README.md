# Side-by-Side Linux 6.12.6 SMP Demo (`gcc` vs. `gpucc` + QEMU)

This directory contains helper scripts to race `gcc -O2 -j16` against `gpucc` + live QEMU `-smp 2` boot on two completely isolated Linux 6.12.6 SMP trees (1,648 C files, 1.46M LOC).

> [!NOTE]
> **Prerequisites**: These scripts expect a pre-configured Linux 6.12.6 kernel tree, a reference Kbuild output directory (for `.S` assembly objects and the `bzImage` wrapper), a C file list, and an initramfs image. By default, `demo/common.sh` reads their locations from:
> - `SRC_LINUX_EXT_DIR` (default: `/tmp/linux-boot-ext`)
> - `SRC_LINUX_EXT_REF` (default: `/tmp/linux-boot-ext-gcc-ref`)
> - `SRC_LINUX_EXT_CFILES` (default: `/tmp/linux_boot_ext_cfiles.txt`)
> - `SRC_INITRAMFS_EXT` (default: `/tmp/initramfs_ext.cpio.gz`)
>
> You also need `qemu-system-x86_64` (and optionally `tmux`) installed.

## Running the Side-by-Side Race

```bash
# 1. Initialize isolated demo/gcc-linux/ and demo/gpucc-linux/ trees
./demo/setup_side_by_side.sh

# 2. Run the live split-screen race (tmux)
./demo/run_parallel_demo.sh --cold      # cold-start gpucc + QEMU boot vs gcc -j16
./demo/run_parallel_demo.sh --daemon    # warm-daemon gpucc + QEMU boot vs gcc -j16
./demo/run_parallel_demo.sh --cold --no-tmux
```

## Script Reference

| Script | Purpose |
|---|---|
| `setup_side_by_side.sh` | Copies/resets isolated `demo/gcc-linux/` and `demo/gpucc-linux/` trees |
| `01_build_gcc.sh` | Compiles all 1,648 C files with `gcc -O2 -j16` (`--kbuild` for full Kbuild) |
| `02_clean_cache.sh` | Cleans build outputs and stops the `gpucc` daemon |
| `03_build_gpucc.sh` | Compiles all 1,648 C files on GPU (`--cold`, `--daemon`, or `--both`) |
| `04_link_and_boot_qemu.sh` | Links all `gpucc` `.o` files into `bzImage` and boots QEMU `-smp 2` |
| `run_parallel_demo.sh` | Runs GCC and `gpucc` + QEMU simultaneously |
| `run_demo.sh` | Sequential interactive walkthrough (`--pause`) |
