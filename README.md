# `p9ir` — Pure-Taut 5-Architecture Go Plan 9 (`.s`) Assembly → Kova KIR v0.1 Direct Translator

**`p9ir`** (`github.com/taut-lang/p9ir`) is a standalone, formally verified, **100% Pure-Taut** translator that lowers Go Plan 9 `.s` assembly across **all 5 core Go architectures (`arm64`, `amd64`/`386`, `riscv64`, `arm`, `wasm`)** directly to **Kova KIR v0.1** SSA IR — achieving **100.0% whole-file, mnemonic, and `(opcode, operand-shape)` format coverage across Go 1.24, 1.25, 1.26, and 1.27 standard libraries (`1,159 / 1,159` `.s` files, `313,869 / 313,869` instructions)** AND **100.0% (`8 / 8` files, `372 / 372` formats, `3,088 / 3,088` instructions)** on the `cpunion/p9ir` conformance suite, with **zero external assembler (`gas`/`clang`/`masm`)**, **zero `.c` files**, **zero Python scripts**, and **200 Kova Alive2 64-bit Z3 bit-exact equivalence proofs (`kova verify-equiv`)** against pure-Go reference implementations and across architectures.

Designed as both a standalone CLI (`p9ir translate`, `p9ir check`, `p9ir scan`) and a reusable multi-package Taut library dependency for [`taut-lang/gantry`](https://github.com/taut-lang/gantry).

---

## Modular Multi-Package Architecture

```
  Go Plan 9 Assembly (.s) — arm64 | amd64 | 386 | riscv64 | arm | wasm
            │
            ▼
  ┌──────────────────────────┐
  │ core/                    │  Shared front-end & single-source metadata (separate .tautmeta!)
  │  ├─ preproc.taut         │   //go:build, #include (textflag/funcdata/go_tls/abi_*/go_asm.h), ## pasting
  │  ├─ lexer.taut           │   UTF-8 Go symbols (`·`, `∕`), wrapping 64-bit & C99 hex float (`0x...p0`) literals
  │  ├─ parser.taut          │   Multi-dot suffixes, scaled index `off(R1)(R2*s)`/`R3<<2(R12)`, `0(TLS)`/`FS:`/`GS:`
  │  ├─ ast.taut             │   6-target `Arch` AST & `@verify.checkfree` bit packers
  │  ├─ opspec.taut          │   Single-source declarative `OpSpec` table (family, width, flags, features)
  │  ├─ format.taut          │   Format-level `(opcode, operand-shape)` descriptor (`MOVD(Mem,Reg)`, etc.)
  │  ├─ exclusive.taut       │   Shared LL/SC exclusive-region rewriter (ARM64, RISC-V64, ARM32)
  │  ├─ abi.taut             │   Go ABI0 `name+off(FP)` & ABIInternal analysis, DATA/GLOBL blob packer
  │  ├─ kir_builder.taut     │   Kova KIR v0.1 builder (32/64-bit ALU, FP, atomics, syscalls, barriers)
  │  └─ darwin_libc.taut     │   Darwin `JMP libc_*` → Kova `tailcall @<sym>` (0 inline asm!)
  └─────────┬────────────────┘
            ▼
  ┌──────────────────────────┐
  │ arch/                    │  Per-architecture lowering packages (isolated incremental verification)
  │  ├─ arm64/               │   AArch64 GPR/flags, LSE + LL/SC, NEON, SVE/SVE2/FP8 (`Z0..Z31`, `P0..P15`), SHA3/AES/SHA/CRC, raw `WORD` decoder
  │  ├─ amd64/               │   x86-64 + 386, BMI1/2 (`PDEP`/`PEXT`/`BZHI`/`BEXTR`/`BLSI*`), SSE2–4.2, FMA3, AVX/AVX2, AVX-512/opmasks/GFNI/VNNI/IFMA, full 61-op x87 FP stack, raw `BYTE`/`WORD`/`LONG`/`QUAD` (REX/VEX/EVEX) decoder
  │  ├─ riscv64/             │   RV64GC + Zbb/Zba + RV64A (LR/SC/AMO) + RV64FD + RVV 1.0 (`VLSSEG4E32V`/`VLSSEG8E32V`/`VIDV`/`VMV4RV`) + ECALL
  │  ├─ arm/                 │   ARMv7 32-bit, conditional suffixes, barrel shifter, `BFC`/`BFI`/`BFX*`/`REVSH`/`XTA*`/`MMUL*`/`MUL{,A}{B,T,W}{B,T}`, `DIVUHW`/`MRC`, `LDREX`/`STREX`, full VFP + MAC/FMA, raw A32 `WORD` decoder
  │  └─ wasm/                │   Wasm stack machine (lazy SSA slots), Block/Loop/If/Else/Br, `Not`, `RET0..RET3`, full 14-shape SIMD128 + Relaxed-SIMD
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
- Required ISA `CpuFeature` bitmask (`FEAT_ATOMICS`, `FEAT_FP`, `FEAT_SIMD128`, `FEAT_AVX2`, `FEAT_AVX512`, `FEAT_BMI`, `FEAT_CRYPTO`, `FEAT_RVV`, `FEAT_ZBB`, `FEAT_SVE`)

Any unimplemented future or privileged-env instruction (e.g., `SM4E`, `TDPBF16PS`, `FLDENV`/`FSTENV`/`FSAVE`/`FRSTOR`) fails closed with a structured `Err(P9Error { kind = UnsupportedOp, file, line, mnemonic, message })` (CLI exit code `2`) so compilers like `gantry` fall back cleanly to Go's `*_generic.go` implementations.

---

## Real Go 1.24–1.27 GOROOT `.s` Coverage (`p9ir scan`)

Measured directly across **4 untouched Go GOROOT standard libraries** (both unique mnemonics AND unique `(opcode, operand-shape)` formats):

### Summary Across Go 1.24, 1.25, 1.26, and 1.27

| Go Version / Suite | Files | Parsed | Translated | Unique `(op, shape)` Formats | Inst Occurrences |
|---|---:|---:|---:|---:|---:|
| **Go 1.24.13** | 284 | **284 / 284 (100.0%)** | **284 / 284 (100.0%)** | **1,487 / 1,487 (100.0%)** | **87,357 / 87,357 (100.0%)** |
| **Go 1.25.14** | 287 | **287 / 287 (100.0%)** | **287 / 287 (100.0%)** | **1,490 / 1,490 (100.0%)** | **78,216 / 78,216 (100.0%)** |
| **Go 1.26.7** | 291 | **291 / 291 (100.0%)** | **291 / 291 (100.0%)** | **1,533 / 1,533 (100.0%)** | **73,786 / 73,786 (100.0%)** |
| **Go 1.27.4** | 297 | **297 / 297 (100.0%)** | **297 / 297 (100.0%)** | **1,544 / 1,544 (100.0%)** | **74,510 / 74,510 (100.0%)** |
| **`cpunion/p9ir` Conformance** | 8 | **8 / 8 (100.0%)** | **8 / 8 (100.0%)** | **372 / 372 (100.0%)** | **3,088 / 3,088 (100.0%)** |

### Per-Architecture Breakdown on Go 1.27.4 (`297` `.s` files)

| Arch | Files | Parsed | Translated | Unique Mnemonics | Unique `(op, shape)` Formats | Inst Occurrences |
|---|---:|---:|---:|---:|---:|---:|
| **`arm64`** | 71 | 71 (100.0%) | **71 / 71 (100.0%)** | **202 / 202 (100.0%)** | **382 / 382 (100.0%)** | **16,142 / 16,142 (100.0%)** |
| **`amd64`** | 86 | 86 (100.0%) | **86 / 86 (100.0%)** | **260 / 260 (100.0%)** | **457 / 457 (100.0%)** | **25,509 / 25,509 (100.0%)** |
| **`386`** | 45 | 45 (100.0%) | **45 / 45 (100.0%)** | **120 / 120 (100.0%)** | **243 / 243 (100.0%)** | **11,310 / 11,310 (100.0%)** |
| **`riscv64`** | 39 | 39 (100.0%) | **39 / 39 (100.0%)** | **102 / 102 (100.0%)** | **175 / 175 (100.0%)** | **13,676 / 13,676 (100.0%)** |
| **`arm`** (ARMv7) | 41 | 41 (100.0%) | **41 / 41 (100.0%)** | **58 / 58 (100.0%)** | **180 / 180 (100.0%)** | **6,003 / 6,003 (100.0%)** |
| **`wasm`** | 15 | 15 (100.0%) | **15 / 15 (100.0%)** | **69 / 69 (100.0%)** | **107 / 107 (100.0%)** | **1,870 / 1,870 (100.0%)** |
| **TOTAL** | **297** | **297 (100.0%)** | **297 / 297 (100.0%)** | — | **1,544 / 1,544 (100.0%)** | **74,510 / 74,510 (100.0%)** |

Real untouched Go 1.24–1.27 GOROOT files verified end-to-end with `p9ir translate` + `kova check` include:
- **ARM64**: `crypto/internal/fips140/sha3/sha3_arm64.s` (Go 1.25 SHA3), `crypto/internal/fips140/aes/gcm/gcm_arm64.s`, `math/exp_arm64.s`, `internal/chacha8rand/chacha8_arm64.s`, `runtime/{preempt,sys_linux}_arm64.s`, `syscall/zsyscall_darwin_arm64.s`, `internal/bytealg/*_arm64.s`, `internal/runtime/atomic/atomic_arm64.s`
- **AMD64 / 386**: `hash/crc32/crc32_amd64.s` (Go 1.26 AVX-512 `VPTERNLOGD`), `crypto/internal/fips140/aes/aes_amd64.s`, `crypto/internal/fips140/sha256/sha256block_amd64.s`, `crypto/sha1/sha1block_amd64.s`, `internal/bytealg/compare_{amd64,386}.s`, `math/exp_amd64.s`, `math/floor_386.s` (x87), `internal/runtime/atomic/atomic_386.s` (MMX + `CMPXCHG8B`), `runtime/{memmove_amd64,sys_windows_386}.s`
- **RISC-V64**: `internal/chacha8rand/chacha8_riscv64.s` (RVV `VLSSEG4E32V`/`VIDV`/`VMV4RV`), `internal/runtime/atomic/atomic_riscv64.s`, `internal/bytealg/indexbyte_riscv64.s`, `math/big/arith_riscv64.s`
- **ARM32**: `runtime/{vlop,sys_linux,sys_windows}_arm.s` (`DIVUHW`/`MULAWT`/`MRC`/`R3<<2(R12)`), `internal/bytealg/indexbyte_arm.s`, `internal/runtime/atomic/atomic_arm.s`
- **Wasm**: `runtime/{asm,sys}_wasm.s` (`CALLFN`, `RET0..RET3`, `Not`, hex floats `0x...p0`), `reflect/asm_wasm.s`, `internal/bytealg/indexbyte_wasm.s`

---

## Formal Verification & 200 Alive2 64-Bit Z3 Equivalence Proofs

1. **Static Memory & Bounds Verification (`taut check`)**:
   - `taut check .`: **3,327+ static proofs** (`2,963` L0-fast + `364` L1-Z3) verified across all 7 workspace packages (`32` `.taut` files, every file `<= 1,466` LOC — ~3× more compact than `cpunion/p9ir`!).
   - `taut check proofs/p9ir_proofs.taut --strict-overflow`: **45 L0-fast + 7 L1-Z3 proofs** (`pack_bits[UInt32]` register/opspec/flag bijections, RISC-V/ARM32/Wasm index bounds, ABI0 FP slot non-overlap, `DATA` byte-index bounds).
   - Pure-Taut 20-test suite passes on **ALL THREE Taut backends: LLVM AOT (`live=0`), Kova native, and Cranelift JIT (`live=0`)**.
2. **200/200 Alive2 64-Bit `QF_BV` / `QF_ABV` Z3 Equivalence Proofs (`kova verify-equiv` + `z3` → `unsat`) + IEEE-754 FP Oracle**:
   - **ARM64 ↔ Go ref + AMD64 (108 proofs)**: core `math/bits`, atomics, `Equal8`/`Compare8`, trap-free `UDIV`/`SDIV`/`UDIVW`/`SDIVW`, SHA3 (`VEOR3`, `VBCAX`, `VRAX1`, `VXAR`), SVE/SVE2 (`RDVL`, `ADDVL`, `PPTRUE`, `PWHILELO`, `PCNTP`, `ZDUP`, `ZADD P0/M`, `ZSEL`, `ZLSR`), conformance bitfields (`BFI`/`BFXIL`/`SBFIZ`/`UBFXW`/`CINV`), `MADD`/`CCMP` operand ordering, NEON lane-exact `VADD.B16`/`VREV64.H8`/`VZIP1.B16`, AVX-512 (`VPTERNLOGQ`, `VPCMPUQ`, `KANDNQ`, `KNOTW`, `VPROLQ`, `VPOPCNTQ`), SSE/AVX shifts (`PSLLQ`/`PSRAL`/`PSRLL`/`VPSRLQ`), `PSHUFHW`, arbitrary-count `RCLQ`, BMI1/2 (`ANDNQ`, `RORXQ`, `BLSIQ`, `BLSRQ`, `BLSMSKQ`, `BZHIQ`, `BEXTRQ`), `BTCQ`, legacy colon `SHLL CX, R11:AX`, AND **raw machine-code cross-arch theorems**: **`ARM64 raw WORD VEOR3 == AMD64 raw BYTE EVEX VPTERNLOGQ $0x96`**, **`ARM64 raw WORD CLZ == AMD64 raw BYTE LZCNTQ`**, and **`ARM64 raw WORD REV == AMD64 raw BYTE BSWAPQ`**!
   - **RISC-V64 ↔ Go ref + ARM64 + AMD64 (35 proofs)**: RV64GC + M-ext trap-free `DIV`/`REM` (`b==0` & `INT64_MIN/-1`) + Zbb (`REV8`/`ROL`/`ROR`/`RORI`/`CLZ`/`CTZ`/`CPOP`/`ANDN`/`MULHU`/`SLTU`/`AMOSWAPD`/`AMOADDD`/`SEQZ`) + RVV 1.0 (`VIDV`, `VMV4RV`, `VMSEQVV`, `VMSNEVX`, `VFIRSTM`, `VCPOPM`).
   - **ARM32 (ARMv7) ↔ Go 32-bit ref (34 proofs)**: `REV`, barrel shifter `R0@>R1`/`R1<<2` AND exact LSL/LSR/ASR/ROR carry-out on `.S` ops, saturating register shifts `SLL`/`SRA` (`Rs[7:0] >= 32`), `RSB`, `ADD.S`+`ADC`, `SUB.S`+`MOVW.CC`, `MULLU`, `BIC`, `DIVUHW`/`DIVHW`, silicon-exact `MULAWT` (`SMLAWT`), `MMUL`/`MMULA`/`MMULS` (exact 64-bit `SMMLS` bit-31 borrow), `BFC`/`BFI`/`BFX`/`BFXU`, `REVSH`, `XTAB`/`XTABU`, raw A32 `WORD` decoded `REV`/`REV16`, scaled-register memory `MOVW R1<<2(R0), R0`, `Equal4`, `Compare4`.
   - **WebAssembly ↔ Go ref + ARM64 + AMD64 (23 proofs)**: scalar `I64Rotl`/`I64Rotr`/`I64Clz`/`I64Ctz`/`I64Popcnt`/`I64LtU`/`I32Extend8S`, structured `If`/`Else`/`End` `Min64`/`Abs64`, `Equal8`, `Not`, `RET0`, 14-shape SIMD128 (`V128Bitselect`, `I64x2Add`, `I32x4Mul`, `I32x4Shl`, `I16x8AddSatU`, `I32x4DotI16x8S`, `I64x2ExtendLowI32x4S`), plus cross-arch **`Wasm I64Popcnt == AMD64 AVX-512 VPOPCNTQ`** and 4-way `Andn64`!
   - **IEEE-754 FP NaN / `±0.0` / Unordered-Flag Oracle (`kova run` + Layer-2 `go tool asm` Hardware Diff)**: verifies NaN propagation & `+0.0 > -0.0` on ARM64 `FMAXD`/`FMIND`, unordered `NZCV = 0011` on `FCMPD`/`CMPD` + `FCSELD LT`, and exact x86 `MAXSD`/`MINSD`/`UCOMISD` semantics.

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

### Taut Library Dependency (e.g., in `taut-lang/gantry`)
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
