#!/usr/bin/env bash
# Step 1 (GCC Side — strictly inside ./demo/gcc-linux/):
# Compile ALL 1,648 C files of Expanded Linux 6.12.6 SMP with GCC (-O2 -j16).
# Safe to run concurrently alongside ./demo/03_build_gpucc.sh & ./demo/04_link_and_boot_qemu.sh!
#
# Usage:
#   ./demo/01_build_gcc.sh             # Direct apples-to-apples 1,648-file GCC -O2 -j16 compile (~50-53s)
#   ./demo/01_build_gcc.sh --kbuild    # Full Kbuild `make clean && make -j16 bzImage` inside ./demo/gcc-linux (~60-70s)
#   ./demo/01_build_gcc.sh -j 32       # Override parallelism (default: 16)

set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"
check_gcc_side

JOBS=16
MODE="direct"
while [ $# -gt 0 ]; do
    case "$1" in
        --kbuild) MODE="kbuild"; shift ;;
        --direct) MODE="direct"; shift ;;
        -j|--jobs) JOBS="$2"; shift 2 ;;
        -j*) JOBS="${1#-j}"; shift ;;
        *) echo "Unknown option: $1" >&2; exit 1 ;;
    esac
done

if [ "$MODE" = "kbuild" ]; then
    banner "GCC SIDE (./demo/gcc-linux): Full Kbuild Clean Build (-j${JOBS})"
    echo "Running: make -C ${GCC_LINUX_DIR} clean && make -j${JOBS} bzImage"
    make -C "$GCC_LINUX_DIR" clean >/dev/null
    T0=$(date +%s.%N)
    make -C "$GCC_LINUX_DIR" -j"${JOBS}" bzImage
    T1=$(date +%s.%N)
    ELAPSED=$(python3 -c "print(f'{${T1} - ${T0}:.3f}')")
    echo "$ELAPSED" > "$GCC_TIME_FILE"
    echo -e "${C_GREEN}[GCC Kbuild -j${JOBS}] Done in ${ELAPSED} s -> ${GCC_LINUX_DIR}/arch/x86/boot/bzImage${C_RESET}"
    exit 0
fi

banner "GCC SIDE (./demo/gcc-linux): Compile ALL 1,648 Linux 6.12.6 SMP C Files (-O2 -j${JOBS})"
rm -rf "$GCC_OUT"
mkdir -p "$GCC_OUT"

python3 - "$GCC_LINUX_DIR" "$GCC_CFILES" "$GCC_OUT" "$JOBS" "$GCC_TIME_FILE" << 'PYEOF'
import os, re, shlex, subprocess, sys, time
from concurrent.futures import ThreadPoolExecutor, as_completed

le, cfiles_path, out_dir, jobs, time_file = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4]), sys.argv[5]
files = [l.strip() for l in open(cfiles_path) if l.strip()]

kcmds = []
for path in files:
    rel = os.path.relpath(path, le)
    d = os.path.dirname(rel)
    base = os.path.basename(rel)[:-2]
    cmdfile = os.path.join(le, d, f".{base}.o.cmd")
    out_flags = []
    if os.path.exists(cmdfile):
        first = open(cmdfile).readline()
        m = re.search(r":=\s*(.+)$", first)
        if m:
            toks = shlex.split(m.group(1).split(";")[0].strip())
            i = 1
            has_opt = False
            while i < len(toks):
                t = toks[i]
                if t.startswith("-Wp,-MMD,"):
                    i += 1
                elif t == "-o":
                    i += 2
                elif t == rel or t == path:
                    i += 1
                else:
                    if t in ("-O0", "-O1", "-O2", "-O3", "-Os"):
                        has_opt = True
                    out_flags.append(t)
                    i += 1
            if not has_opt:
                out_flags.append("-O2")
    kcmds.append((rel, out_flags))

total = len(kcmds)
print(f"Folder : {le}", flush=True)
print(f"Output : {out_dir}", flush=True)
print(f"Task   : Compiling {total} C files (1,463,189 LOC) with gcc -O2 -j{jobs}\n", flush=True)

def compile_one(idx, rel, fl):
    obj = os.path.join(out_dir, f"{idx:04d}.o")
    cmd = ["gcc", "-isystem", "/usr/lib/gcc/x86_64-linux-gnu/13/include"] + fl + ["-w", rel, "-o", obj]
    r = subprocess.run(cmd, cwd=le, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    return r.returncode, rel, r.stderr.decode("utf-8", "ignore")[:200]

t0 = time.perf_counter()
done = 0
failed = 0
with ThreadPoolExecutor(max_workers=jobs) as ex:
    futs = [ex.submit(compile_one, idx, rel, fl) for idx, (rel, fl) in enumerate(kcmds)]
    for fut in as_completed(futs):
        rc, rel, err = fut.result()
        done += 1
        if rc != 0:
            failed += 1
            print(f"  FAILED: {rel}: {err}", flush=True)
        if done % 100 == 0 or done == total:
            dt = time.perf_counter() - t0
            print(f"  [{done:4d}/{total}] compiled ({dt:5.1f}s elapsed, {done/dt:5.1f} files/s)", flush=True)

elapsed = time.perf_counter() - t0
open(time_file, "w").write(f"{elapsed:.3f}\n")
print(f"\n[GCC -O2 -j{jobs}] Compiled {total - failed}/{total} files in {elapsed:.3f} s (failed={failed})", flush=True)
if failed:
    sys.exit(1)
PYEOF
