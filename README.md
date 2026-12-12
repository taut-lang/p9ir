# `p9ir` — Pure-Taut 5-Architecture Go Plan 9 (`.s`) Assembly → Kova KIR v0.1 Direct Translator

**`p9ir`** (`github.com/taut-lang/p9ir`) is a standalone, formally verified, **100% Pure-Taut** translator that lowers Go Plan 9 `.s` assembly across **all 5 core Go architectures (`arm64`, `amd64`/`386`, `riscv64`, `arm`, `wasm`)** directly to **Kova KIR v0.1** SSA IR — with **zero external assembler (`gas`/`clang`/`masm`)**, **zero `.c` files**, **zero Python scripts**, and **87 Kova Alive2 64-bit Z3 bit-exact equivalence proofs (`kova verify-equiv`)** against pure-Go reference implementations and across architectures.

Designed as both a standalone CLI (`p9ir translate`, `p9ir check`, `p9ir scan`) and a reusable multi-package Taut library dependency for [`taut-lang/plumb`](https://github.com/taut-lang/plumb).

---

## Modular Multi-Package Architecture

```
  Go Plan 9 Assembly (.s) — arm64 | amd64 | 386 | riscv64 | arm | wasm
            │
            ▼
  ┌──────────────────────────┐
  │ core/                    │  Shared front-end & single-source metadata (separate .tautmeta!)
  │  ├─ preproc.taut         │   //go:build, #include (textflag/funcdata/asm_*.h/go_asm.h), macros
  │  ├─ lexer.taut           │   UTF-8 Go symbols (`·`, `∕`), wrapping 64-bit literals
  │  ├─ parser.taut          │   Multi-dot suffixes (`.EQ.P`, `.DB.W`), `[R4-R7]`, `0(TLS)`, `$off(R)`
  │  ├─ ast.taut             │   6-target `Arch` AST & `@verify.checkfree` bit packers
  │  ├─ opspec.taut          │   Single-source declarative `OpSpec` table (family, width, flags, features)
  │  ├─ exclusive.taut       │   Shared LL/SC exclusive-region rewriter (ARM64, RISC-V64, ARM32)
  │  ├─ abi.taut             │   Go ABI0 `name+off(FP)` & ABIInternal analysis, DATA/GLOBL blob packer
  │  ├─ kir_builder.taut     │   Kova KIR v0.1 builder (32/64-bit ALU, FP, atomics, syscalls, barriers)
  │  └─ darwin_libc.taut     │   Darwin `JMP libc_*` → Kova `tailcall @<sym>` (0 inline asm!)
  └─────────┬────────────────┘
            ▼
  ┌──────────────────────────┐
  │ arch/                    │  Per-architecture lowering packages (isolated incremental verification)
  │  ├─ arm64/               │   AArch64 GPR/flags, LSE + LL/SC, NEON, SVC/0(TLS)/WORD passthrough
  │  ├─ amd64/               │   x86-64 + 386 (32-bit), sub-reg aliasing, SSE2, SYSCALL/INT/FS:/GS:
  │  ├─ riscv64/             │   RV64GC + Zbb/Zba + RV64A (LR/SC/AMO) + RV64FD + RVV 1.0 VLA + ECALL
  │  ├─ arm/                 │   ARMv7 32-bit, conditional suffixes on any op, barrel shifter, LDREX/STREX, VFP
  │  └─ wasm/                │   Wasm stack machine (lazy SSA slots), Block/Loop/If/Else/Br, SIMD128
  └─────────┬────────────────┘
            ▼
     Kova KIR v0.1 (.kir)
            ├──▶ `kova check` + `kova compile` (Mach-O arm64, ELF x86_64/riscv64, PE-COFF, Wasm32)
            └──▶ `kova verify-equiv` + Z3 (`QF_BV`/`QF_ABV` `unsat` across all 2^64 inputs & heap!)
```

---

## Single-Source Declarative `OpSpec` Engine (`core/opspec.taut`)

Every supported instruction across all 6 targets is described once in `lookup_op_spec(arch, mnemonic)` — deriving:
- `OpFamily` (`Move`, `Alu`, `Shift`, `Bit`, `MulDiv`, `Atomic`, `Fp`, `VecBin`, `VecUnary`, `VecShift`, `VecShuffle`, `Crypto`, `System`, `Branch`, `Compare`)
- Bit width (`8`/`16`/`32`/`64`/`128`), `KirSemOp`, terminator flag, and `supported` status
- Exact condition-flag read/write bitmasks (`FL_Z`, `FL_N`, `FL_C`, `FL_V`, `FL_ALL`)
- Required ISA `CpuFeature` bitmask (`FEAT_NEON`, `FEAT_LSE`, `FEAT_SSE2`, `FEAT_AVX2`, `FEAT_RVV`, `FEAT_VFP`, `FEAT_WASM_SIMD`, etc.)

Any unsupported instruction (e.g., `SHA256H`, `AESE`, `VPBROADCASTB`, AVX-512) fails closed with a structured `Err(P9Error { kind = UnsupportedOp, file, line, mnemonic, message })` (CLI exit code `2`) so compilers like `plumb` fall back cleanly to Go's `*_generic.go` implementations.

---

## Real Go 1.27.4 GOROOT `.s` Coverage (`p9ir scan`)

Measured directly on untouched `/opt/homebrew/Cellar/go/1.27.4/libexec/src` (`297` `.s` files across 6 targets):

| Arch | Files | Parsed | Translated | Unique Mnemonics Supported | Inst Occurrences |
|---|---:|---:|---:|---:|---:|
| **`riscv64`** | 39 | 36 (92.3%) | **35 / 39 (89.7%)** | **95 / 99 (95.9%)** | **11,883 / 11,888 (99.9%)** |
| **`arm`** (ARMv7) | 41 | 40 (97.5%) | **33 / 41 (80.4%)** | **54 / 57 (94.7%)** | **5,850 / 5,855 (99.9%)** |
| **`wasm`** | 15 | 14 (93.3%) | **12 / 15 (80.0%)** | **58 / 61 (95.0%)** | **449 / 458 (98.0%)** |
| **`arm64`** | 71 | 61 (85.9%) | 40 / 71 (56.3%) | 135 / 179 (75.4%) | 10,127 / 11,874 (85.2%) |
| **`386`** | 45 | 40 (88.8%) | 20 / 45 (44.4%) | 66 / 104 (63.4%) | 10,382 / 10,805 (96.0%) |
| **`amd64`** | 86 | 73 (84.8%) | 31 / 86 (36.0%) | 126 / 234 (53.8%) | 16,545 / 19,402 (85.2%) |
| **TOTAL** | **297** | **264 (88.8%)** | **171 / 297 (57.5%)** | — | **55,236 / 60,282 (91.6%)** |

Real untouched Go 1.27.4 GOROOT files verified end-to-end with `p9ir translate` + `kova check` include:
- **ARM64**: `syscall/zsyscall_darwin_arm64.s`, `syscall/asm_linux_arm64.s`, `internal/bytealg/{indexbyte,compare,equal,count}_arm64.s`, `internal/runtime/atomic/atomic_arm64.s`, `math/big/arith_arm64.s`
- **AMD64 / 386**: `syscall/zsyscall_darwin_amd64.s`, `syscall/asm_linux_386.s`, `internal/runtime/atomic/atomic_amd64.s`, `math/big/arith_{amd64,386}.s`, `crypto/internal/fips140/sha256/sha256block_386.s`
- **RISC-V64**: `internal/runtime/atomic/atomic_riscv64.s`, `internal/bytealg/{indexbyte,compare,equal}_riscv64.s`, `math/big/arith_riscv64.s`, `math/dim_riscv64.s`, `reflect/float32reg_riscv64.s`, `syscall/asm_linux_riscv64.s`, `crypto/internal/fips140/{sha256/sha256block,sha512/sha512block}_riscv64.s`
- **ARM32**: `internal/runtime/atomic/atomic_arm.s`, `internal/bytealg/{indexbyte,compare,equal}_arm.s`, `math/big/arith_arm.s`, `syscall/asm_linux_arm.s`
- **Wasm**: `internal/bytealg/{indexbyte,compare,equal}_wasm.s`, `math/big/arith_wasm.s`, `math/floor_wasm.s`, `runtime/sys_wasm.s`

---

## Formal Verification & 87 Alive2 64-Bit Z3 Equivalence Proofs

1. **Static Memory & Bounds Verification (`taut check`)**:
   - `taut check .`: **2,393 L0-fast + 284 L1-Z3 proofs** verified across all 7 workspace packages.
   - `taut check proofs/p9ir_proofs.taut --strict-overflow`: **45 L0-fast + 7 L1-Z3 proofs** (`pack_bits[UInt32]` register/opspec/flag bijections, RISC-V/ARM32/Wasm index bounds, ABI0 FP slot non-overlap, `DATA` byte-index bounds).
   - Pure-Taut 12-test suite passes on **both LLVM AOT (`live=0`, zero leaks) and Kova native backends**.
2. **87/87 Alive2 64-Bit `QF_BV` / `QF_ABV` Z3 Equivalence Proofs (`kova verify-equiv` + `z3` → `unsat`)**:
   - **ARM64 ↔ Go ref + AMD64**: 40 proofs (`ReverseBytes64`, `RotateLeft64`, `RotateRight64`, `LeadingZeros64`, `TrailingZeros64`, `MulHi64`, `Add64Carry`, `Sub64Borrow`, `Min64`, `Abs64`, `AtomicLoad64`/`Xchg64`/`Xadd64`/`Cas64`, `Equal8`, `Compare8`).
   - **RISC-V64 ↔ Go ref + ARM64 + AMD64**: 26 proofs (RV64GC + Zbb `REV8`/`ROL`/`ROR`/`CLZ`/`CTZ`/`CPOP`/`MULHU`/`SLTU`/`BLT`/`BGE`/`AMOSWAPD`/`AMOADDD`/`SEQZ`).
   - **ARM32 (ARMv7) ↔ Go 32-bit ref**: 12 proofs (`REV`, barrel-shifter `R0@>R1` & `R1<<2`, `RSB`, `ADD.S`+`ADC`, `SUB.S`+`MOVW.CC`, `CMP`+`MOVW.GT`/`RSB.LT`, `MULLU`, `BIC`, `Equal4`, `Compare4` with `.HI`+`MVN.LO`).
   - **WebAssembly ↔ Go ref + ARM64 + AMD64**: 9 proofs (`I64Rotl`, `I64Rotr`, `I64Clz`, `I64Ctz`, `I64Popcnt`, `I64LtU`, structured `If`/`Else`/`End` `Min64` & `Abs64`, `Equal8`).

---

## Usage

### Standalone CLI
```bash
# Build native CLI (LLVM AOT or Kova native)
taut build cmd/p9ir --backend llvm -o build/p9ir
# or: taut build cmd/p9ir --backend kova -o build/p9ir

# Translate any of the 6 supported Plan 9 targets to Kova KIR v0.1
./build/p9ir translate path/to/file_riscv64.s --arch riscv64 -o out.kir
kova check out.kir
kova compile out.kir aarch64 out.o -O2

# Scan any GOROOT tree for per-architecture .s & mnemonic coverage
./build/p9ir scan "$(go env GOROOT)/src"

# Translate in --tv mode and prove bit-exact equivalence via Kova Alive2 + Z3
./build/p9ir translate examples/verify_equiv/routines_riscv64.s --arch riscv64 --tv -o riscv64_tv.kir
kova verify-equiv examples/verify_equiv/go_reference.kir riscv64_tv.kir --fn Compare8 --out eq.smt2
z3 eq.smt2   # -> unsat (proved equivalent for all 2^64 inputs & heap bytes!)
```

### Taut Library Dependency (e.g., in `taut-lang/plumb`)
```toml
# taut.toml
[dependencies]
p9ir = { git = "https://github.com/taut-lang/p9ir.git" }
```

```taut
import p9ir

let cfg = p9ir.TranslateConfig.for_arch(p9ir.Arch.Riscv64, "bytealg")
let tr = p9ir.Translator.new(cfg)
match tr.translate_source("compare_riscv64.s", asm_src) {
    Ok(res) => { /* emit res.kir directly to Kova! */ }
    Err(err) => {
        if err.is_unsupported_op() {
            // Fall back cleanly to upstream *_generic.go
        }
    }
}
```
