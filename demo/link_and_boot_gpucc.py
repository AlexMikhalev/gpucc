#!/usr/bin/env python3
"""
Self-contained linker + QEMU (-smp 2) boot verifier operating strictly inside ./demo/gpucc-linux/
so it never touches ./demo/gcc-linux/ or /tmp/linux-boot-ext/ during parallel side-by-side demos.
"""
import argparse, os, shutil, subprocess, sys, time
from collections import Counter


def load_cfiles(path):
    with open(path) as f:
        return [l.strip() for l in f if l.strip()]


def map_gpucc_obj(cfiles, root, outdir):
    stems = Counter(os.path.splitext(os.path.basename(c))[0] for c in cfiles)
    mapping = {}
    for idx, c in enumerate(cfiles):
        rel_c = os.path.relpath(c, root)
        rel_o = rel_c[:-2] + ".o"
        stem = os.path.splitext(os.path.basename(c))[0]
        fname = f"{idx:04d}_{stem}.o" if stems[stem] > 1 else f"{stem}.o"
        mapping[rel_o] = os.path.join(outdir, fname)
    return mapping


def restore_all_ref(ref_dir, root):
    for dirpath, _, filenames in os.walk(ref_dir):
        for fn in filenames:
            if not (fn.endswith(".o") or fn.endswith(".a")):
                continue
            src = os.path.join(dirpath, fn)
            rel = os.path.relpath(src, ref_dir)
            dst = os.path.join(root, rel)
            shutil.copy2(src, dst)


def update_archives(root, selected):
    for ar in ["vmlinux.a", "lib/lib.a", "arch/x86/lib/lib.a"]:
        arp = os.path.join(root, ar)
        if not os.path.exists(arp):
            continue
        members = subprocess.check_output(["ar", "t", ar], cwd=root, text=True).splitlines()
        members = [m.strip() for m in members if m.strip()]
        if any(m in selected for m in members):
            os.remove(arp)
            subprocess.run(["ar", "cDPrsT", ar] + members, cwd=root, check=True)


def link_bzimage(root):
    env = os.environ.copy()
    env.update({
        "srctree": ".", "objtree": ".", "SRCARCH": "x86",
        "KCONFIG_CONFIG": ".config", "ARCH": "x86_64",
        "NM": "nm", "OBJCOPY": "objcopy", "LD": "ld",
        "CC": "gcc", "AR": "ar", "MAKE": "make", "KBUILD_VERBOSE": "0",
        "CONFIG_SHELL": "/bin/bash",
    })
    cmds = [
        "ld -m elf_x86_64 -z noexecstack --no-warn-rwx-segments -z max-page-size=0x200000 --build-id=sha1 --orphan-handling=warn --script=./arch/x86/kernel/vmlinux.lds -o .tmp_vmlinux1 --whole-archive vmlinux.a init/version-timestamp.o .tmp_vmlinux0.kallsyms.o --no-whole-archive --start-group lib/lib.a arch/x86/lib/lib.a --end-group",
        "nm -n .tmp_vmlinux1 | sed -f scripts/mksysmap > .tmp_vmlinux1.syms && scripts/kallsyms --absolute-percpu .tmp_vmlinux1.syms > .tmp_vmlinux1.kallsyms.S",
        "gcc -nostdinc -I./arch/x86/include -I./arch/x86/include/generated -I./include -I./arch/x86/include/uapi -I./include/uapi -include ./include/linux/kconfig.h -D__KERNEL__ -D__ASSEMBLY__ -c -o .tmp_vmlinux1.kallsyms.o .tmp_vmlinux1.kallsyms.S",
        "ld -m elf_x86_64 -z noexecstack --no-warn-rwx-segments -z max-page-size=0x200000 --build-id=sha1 --orphan-handling=warn --script=./arch/x86/kernel/vmlinux.lds -o .tmp_vmlinux2 --whole-archive vmlinux.a init/version-timestamp.o .tmp_vmlinux1.kallsyms.o --no-whole-archive --start-group lib/lib.a arch/x86/lib/lib.a --end-group",
        "nm -n .tmp_vmlinux2 | sed -f scripts/mksysmap > .tmp_vmlinux2.syms && scripts/kallsyms --absolute-percpu .tmp_vmlinux2.syms > .tmp_vmlinux2.kallsyms.S",
        "gcc -nostdinc -I./arch/x86/include -I./arch/x86/include/generated -I./include -I./arch/x86/include/uapi -I./include/uapi -include ./include/linux/kconfig.h -D__KERNEL__ -D__ASSEMBLY__ -c -o .tmp_vmlinux2.kallsyms.o .tmp_vmlinux2.kallsyms.S",
        "ld -m elf_x86_64 -z noexecstack --no-warn-rwx-segments -z max-page-size=0x200000 --build-id=sha1 --orphan-handling=warn --script=./arch/x86/kernel/vmlinux.lds -o vmlinux --whole-archive vmlinux.a init/version-timestamp.o .tmp_vmlinux2.kallsyms.o --no-whole-archive --start-group lib/lib.a arch/x86/lib/lib.a --end-group",
        "if [ -x scripts/sorttable ]; then scripts/sorttable vmlinux; fi",
        "objcopy -R .comment -S vmlinux arch/x86/boot/compressed/vmlinux.bin",
        r"""nm vmlinux | sed -n -e 's/^\([0-9a-fA-F]*\) [ABCDGRSTVW] \(_text\|__start_rodata\|__bss_start\|_end\)$/#define VO_\2 _AC(0x\1,UL)/p' > arch/x86/boot/voffset.h""",
        "gzip -n -f -9 < arch/x86/boot/compressed/vmlinux.bin > arch/x86/boot/compressed/vmlinux.bin.gz",
        "arch/x86/boot/compressed/mkpiggy arch/x86/boot/compressed/vmlinux.bin.gz > arch/x86/boot/compressed/piggy.S",
        "gcc -nostdinc -I./arch/x86/include -I./arch/x86/include/generated -I./include -I./arch/x86/include/uapi -I./arch/x86/include/generated/uapi -I./include/uapi -I./include/generated/uapi -include ./include/linux/compiler-version.h -include ./include/linux/kconfig.h -D__KERNEL__ -m64 -O2 -fPIE -mcmodel=small -mno-red-zone -mno-mmx -mno-sse -ffreestanding -fno-stack-protector -D__ASSEMBLY__ -c -o arch/x86/boot/compressed/piggy.o arch/x86/boot/compressed/piggy.S",
        "ld -m elf_x86_64 --no-ld-generated-unwind-info -pie --no-dynamic-linker --orphan-handling=warn -z noexecstack --no-warn-rwx-segments -T arch/x86/boot/compressed/vmlinux.lds arch/x86/boot/compressed/kernel_info.o arch/x86/boot/compressed/head_64.o arch/x86/boot/compressed/misc.o arch/x86/boot/compressed/string.o arch/x86/boot/compressed/cmdline.o arch/x86/boot/compressed/error.o arch/x86/boot/compressed/piggy.o arch/x86/boot/compressed/cpuflags.o arch/x86/boot/compressed/early_serial_console.o arch/x86/boot/compressed/ident_map_64.o arch/x86/boot/compressed/idt_64.o arch/x86/boot/compressed/idt_handlers_64.o arch/x86/boot/compressed/pgtable_64.o arch/x86/boot/compressed/acpi.o -o arch/x86/boot/compressed/vmlinux",
        "objcopy -O binary -R .note -R .comment -S arch/x86/boot/compressed/vmlinux arch/x86/boot/vmlinux.bin",
        r"""nm arch/x86/boot/compressed/vmlinux | sed -n -e 's/^\([0-9a-fA-F]*\) [a-zA-Z] \(startup_32\|efi.._stub_entry\|efi\(32\)\?_pe_entry\|input_data\|kernel_info\|_end\|_ehead\|_text\|_e\?data\|z_.*\)$/#define ZO_\2 0x\1/p' > arch/x86/boot/zoffset.h""",
        "gcc -nostdinc -I./arch/x86/include -I./arch/x86/include/generated -I./include -I./arch/x86/include/uapi -I./arch/x86/include/generated/uapi -I./include/uapi -I./include/generated/uapi -include ./include/linux/compiler-version.h -include ./include/linux/kconfig.h -D__KERNEL__ -std=gnu11 -m16 -Os -march=i386 -mregparm=3 -fno-pic -mno-mmx -mno-sse -ffreestanding -fno-stack-protector -mpreferred-stack-boundary=2 -D_SETUP -D__ASSEMBLY__ -DSVGA_MODE=NORMAL_VGA -I./arch/x86/boot -c -o arch/x86/boot/header.o arch/x86/boot/header.S",
        "ld -m elf_i386 -z noexecstack -T arch/x86/boot/setup.ld arch/x86/boot/a20.o arch/x86/boot/bioscall.o arch/x86/boot/cmdline.o arch/x86/boot/copy.o arch/x86/boot/cpu.o arch/x86/boot/cpuflags.o arch/x86/boot/cpucheck.o arch/x86/boot/early_serial_console.o arch/x86/boot/edd.o arch/x86/boot/header.o arch/x86/boot/main.o arch/x86/boot/memory.o arch/x86/boot/pm.o arch/x86/boot/pmjump.o arch/x86/boot/printf.o arch/x86/boot/regs.o arch/x86/boot/string.o arch/x86/boot/tty.o arch/x86/boot/video.o arch/x86/boot/video-mode.o arch/x86/boot/version.o arch/x86/boot/video-vga.o arch/x86/boot/video-vesa.o arch/x86/boot/video-bios.o -o arch/x86/boot/setup.elf",
        "objcopy -O binary arch/x86/boot/setup.elf arch/x86/boot/setup.bin",
        "arch/x86/boot/tools/build arch/x86/boot/setup.bin arch/x86/boot/vmlinux.bin arch/x86/boot/zoffset.h arch/x86/boot/bzImage",
    ]
    for cmd in cmds:
        r = subprocess.run(cmd, shell=True, cwd=root, env=env,
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        if r.returncode != 0:
            print(f"[LINK FAILED] cmd: {cmd[:80]}...")
            print(r.stdout[-3000:])
            return False
    return True


def boot_qemu(root, initrd, timeout=45, smp=2, log_path="/tmp/demo_serial_ext.log"):
    if os.path.exists(log_path):
        os.remove(log_path)
    cmd = [
        "qemu-system-x86_64",
        "-kernel", f"{root}/arch/x86/boot/bzImage",
        "-initrd", initrd,
        "-smp", str(smp),
        "-cpu", "max", "-display", "none",
        "-device", "virtio-net-pci",
        "-device", "virtio-rng-pci",
        "-serial", f"file:{log_path}",
        "-no-reboot", "-m", "512M",
        "-append", "console=ttyS0 earlyprintk=serial,0x3f8,115200 rdinit=/init",
    ]
    t0 = time.time()
    try:
        subprocess.run(cmd, timeout=timeout, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        dt = time.time() - t0
    except subprocess.TimeoutExpired:
        dt = time.time() - t0
        txt = open(log_path, errors="replace").read() if os.path.exists(log_path) else ""
        return False, dt, "TIMEOUT\n" + txt
    txt = open(log_path, errors="replace").read() if os.path.exists(log_path) else ""
    ok = ("GPUCC_VM_BOOT_OK" in txt) and ("NET_PING_OK" in txt) and ("Bad page map" not in txt)
    return ok, dt, txt


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", required=True)
    ap.add_argument("--ref", required=True)
    ap.add_argument("--cfiles", required=True)
    ap.add_argument("--outdir", required=True)
    ap.add_argument("--initrd", required=True)
    ap.add_argument("--timeout", type=int, default=45)
    ap.add_argument("--smp", type=int, default=2)
    ap.add_argument("--link-only", action="store_true")
    args = ap.parse_args()

    cfiles = load_cfiles(args.cfiles)
    mapping = map_gpucc_obj(cfiles, args.root, args.outdir)

    restore_all_ref(args.ref, args.root)
    swapped = 0
    sel_set = set()
    for rel_o, src in mapping.items():
        if not os.path.exists(src):
            print(f"ERROR: Missing gpucc object: {src}", file=sys.stderr)
            sys.exit(1)
        shutil.copy2(src, os.path.join(args.root, rel_o))
        sel_set.add(rel_o)
        swapped += 1

    update_archives(args.root, sel_set)
    t0 = time.time()
    if not link_bzimage(args.root):
        sys.exit(1)
    ldt = time.time() - t0

    if args.link_only:
        print(f"Result: LINK_OK | Swapped: {swapped}/{len(cfiles)} gpucc .o files | Time: {ldt:.2f}s")
        sys.exit(0)

    ok, bdt, bout = boot_qemu(args.root, args.initrd, timeout=args.timeout, smp=args.smp)
    print(f"Result: {'OK' if ok else 'BOOT_FAIL'} | Swapped: {swapped}/{len(cfiles)} gpucc .o files | Time: {ldt + bdt:.2f}s")
    for line in bout.splitlines()[-35:]:
        print(" ", line)
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
