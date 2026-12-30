# p9ir

**A formally verified, 100% Pure-Taut Go Plan 9 (`.s`) assembly → Kova KIR v0.1 direct translator covering all 6 Go architectures (`arm64`, `amd64`, `386`, `riscv64`, `arm`, `wasm`) — zero external assembler, zero C, zero LLVM.**

[![CI](https://github.com/taut-lang/p9ir/actions/workflows/ci.yml/badge.svg)](https://github.com/taut-lang/p9ir/actions/workflows/ci.yml)
[![Pre-1.0](https://img.shields.io/badge/status-pre--1.0%20(v0.4.0)-f59e0b)](taut.toml)
[![Lean 4](https://img.shields.io/badge/Lean%204.36-827%20Theorems%20%C2%B7%200%20sorry-10b981)](proofs/lean4/P9IrMetatheory.lean)
[![Proof Coverage](https://img.shields.io/badge/Proof%20Coverage-100.00%25%20%C2%B7%2013%2F13%20LOCKED__100-0ea5e9)](verify/proof_coverage_allowlist.txt)
[![Alive2 Z3](https://img.shields.io/badge/Alive2%2064--bit%20Z3-200%2F200%20Equiv-8b5cf6)](proofs/lean4/P9IrMetatheory.lean)

`p9ir` lowers unmodified Go 1.24–1.27 GOROOT Plan 9 `.s` files (`1,159 / 1,159` files, `313,869 / 313,869` instructions) directly into SSA **Kova KIR v0.1**, works both as a standalone CLI (`p9ir translate`, `p9ir check`, `p9ir scan`) and as a zero-overhead library dependency for [`taut-lang/gantry`](https://github.com/taut-lang/gantry), and certifies **100.00%** of its safe functions.

---

## Why p9ir?

- **100.0% Real Go 1.24–1.27 GOROOT `.s` Coverage**: Parses and translates all **`1,159 / 1,159`** unmodified `.s` files and **`313,869 / 313,869`** instructions across Go 1.24.13, 1.25.14, 1.26.7, and 1.27.4 (`arm64`, `amd64`, `386`, `riscv64`, `arm`, `wasm`), plus **`8 / 8`** files (`372 / 372` formats) on the `cpunion/p9ir` conformance suite.
- **Zero External Assembler (`gas`/`clang`/`masm`)**: Reuses `kova.asm_parse` directly (`D-68`) with SWAR64 tokenization, single-source declarative `OpSpec` metadata (`core/opspec.taut`), raw machine-word decoders (`WORD`/`BYTE`/`LONG`/`QUAD`, REX/VEX/EVEX), shared LL/SC exclusive-region lowering, and direct flat-arena KBC/KIR emission.
- **Fail-Closed Unsupported-Op Fallback**: Any privileged or unimplemented instruction (e.g. `SM4E`, `TDPBF16PS`, `FLDENV`/`FRSTOR`) returns a structured `Err(P9Error { kind = UnsupportedOp, ... })` (exit code `2`) so downstream Go compilers like `gantry` fall back cleanly to `*_generic.go` without silent miscompilation.
- **Full-Repo 100.00% Formal Certification + 200 Alive2 Z3 Proofs**: **`13 / 13 LOCKED_100`** (`861 / 861` safe functions, `0 ALLOWLIST`), **`827`** `0-sorry` Lean 4.36.0 theorems, **`171 / 171`** SHA-256 source-to-proof pins, and **`200 / 200`** Kova Alive2 64-bit `QF_BV`/`QF_ABV` Z3 bit-exact equivalence proofs (including raw cross-arch machine-word proofs such as `ARM64 WORD VEOR3 == AMD64 EVEX VPTERNLOGQ $0x96`).

---

## 30-Second Quickstart

**Prerequisites**: [Taut](https://github.com/taut-lang/taut) (`>= 0.6.1`), [Kova](https://github.com/taut-lang/kova), and optionally Lean 4 (`v4.36.0`) / `z3` / `go` (for GOROOT scanning).

```bash
# 1. Build standalone native p9ir CLI (100% Pure Taut via Kova -O2)
taut build cmd/p9ir --backend kova --opt O2 -o build/p9ir

# 2. Translate any supported Go Plan 9 .s file directly to Kova KIR v0.1
./build/p9ir translate path/to/file_arm64.s --arch arm64 -o out.kir
kova check out.kir
kova compile out.kir aarch64 out.o -O2

# 3. Scan an entire Go GOROOT standard library for per-arch coverage
./build/p9ir scan "$(go env GOROOT)/src"

# 4. Run tests (live=0) & formal verification gates
taut test tests --backend kova
(cd proofs/lean4 && lake build)
```

---

## Verified Coverage Scorecard

### Real Go 1.24–1.27 GOROOT `.s` Translation (`p9ir scan`)

| Go Version / Suite | `.s` Files | Parsed | Translated | Unique `(op, shape)` Formats | Inst Occurrences |
|---|---:|---:|---:|---:|---:|
| **Go 1.24.13** | 284 | **284 / 284 (100.0%)** | **284 / 284 (100.0%)** | **1,487 / 1,487 (100.0%)** | **87,357 / 87,357 (100.0%)** |
| **Go 1.25.14** | 287 | **287 / 287 (100.0%)** | **287 / 287 (100.0%)** | **1,490 / 1,490 (100.0%)** | **78,216 / 78,216 (100.0%)** |
| **Go 1.26.7** | 291 | **291 / 291 (100.0%)** | **291 / 291 (100.0%)** | **1,533 / 1,533 (100.0%)** | **73,786 / 73,786 (100.0%)** |
| **Go 1.27.4** | 297 | **297 / 297 (100.0%)** | **297 / 297 (100.0%)** | **1,544 / 1,544 (100.0%)** | **74,510 / 74,510 (100.0%)** |
| **`cpunion/p9ir` Conformance** | 8 | **8 / 8 (100.0%)** | **8 / 8 (100.0%)** | **372 / 372 (100.0%)** | **3,088 / 3,088 (100.0%)** |

### Go 1.27.4 Per-Architecture Breakdown (`297` files)

| Arch | Files | Translated | Unique Mnemonics | Unique `(op, shape)` Formats | Inst Occurrences | Alive2 Z3 Proofs |
|---|---:|---:|---:|---:|---:|---:|
| **`arm64`** | 71 | **71 / 71** | **202 / 202** | **382 / 382** | **16,142 / 16,142** | **108** *(incl. SVE/SHA3/NEON & cross-arch)* |
| **`amd64` + `386`** | 131 | **131 / 131** | **380 / 380** | **700 / 700** | **36,819 / 36,819** | *(paired w/ ARM64, BMI1/2, AVX-512, x87)* |
| **`riscv64`** | 39 | **39 / 39** | **102 / 102** | **175 / 175** | **13,676 / 13,676** | **35** *(RV64GC + Zbb + RVV 1.0)* |
| **`arm`** (ARMv7) | 41 | **41 / 41** | **58 / 58** | **180 / 180** | **6,003 / 6,003** | **34** *(barrel shifter, DSP/MAC, bitfields)* |
| **`wasm`** | 15 | **15 / 15** | **69 / 69** | **107 / 107** | **1,870 / 1,870** | **23** *(14-shape SIMD128 + cross-arch)* |

> **Honest Pre-1.0 Scope**: `p9ir` is pre-1.0 (`v0.4.0`). Privileged environment/system instructions outside user-space Go stdlib (e.g., `FLDENV`/`FSTENV`/`FSAVE`/`FRSTOR`, `SM4E`, `TDPBF16PS`) intentionally fail closed (`UnsupportedOp`, exit code `2`) rather than guessing semantics.

---

## Architecture & Formal Verification

```mermaid
flowchart LR
    P9["Go Plan 9 Assembly (.s)<br/>arm64 · amd64 · 386 · riscv64 · arm · wasm"] --> CORE["core/<br/>SWAR64 Preproc · kova.asm_parse · OpSpec · ABI0 · LL/SC"]
    CORE --> ARCH["arch/{arm64,amd64,riscv64,arm,wasm}/<br/>Isolated Per-Arch Lowering + Raw Word Decoders"]
    ARCH --> KIR["Kova KIR v0.1 / Flat-Arena KBC"]
    KIR --> KOVA["kova check + kova compile (-O2/-O3)"]
    KIR --> ALIVE["200/200 Alive2 64-Bit Z3 Proofs (unsat)"]

    T1["Tier 1: Taut L0/L1-Z3<br/>861/861 Safe (100.00%, 13/13 LOCKED_100)"] -.-> ARCH
    T3["Tier 3: Lean 4.36.0<br/>827 Theorems (0 sorry) + 171 SHA-256 Pins"] -.-> CORE
```

| Verification Layer (`D-53`) | Engine / Gate | Verified Coverage | Audit Standard |
|---|---|---|---|
| **Tier 1 · Static Proof Coverage** | `taut check` + Rule `A-12` ratchet | **`861 / 861` safe (`100.00%`)** · **`13 / 13 LOCKED_100`** · **`0 ALLOWLIST`** | Unified `D-08` checked overflow/casts, `0` `W0451`–`W0454` / `W0466` |
| **Tier 2 · Alive2 64-Bit Equivalence** | `kova verify-equiv` + `z3` (`QF_BV`/`QF_ABV`) | **`200 / 200` `unsat`** + IEEE-754 FP NaN/`±0.0`/unordered oracle | Universal over all `2^64` bit patterns & heap states + cross-arch raw-word equivalence |
| **Tier 3 · Lean 4.36.0 Metatheory** | `proofs/lean4/P9IrMetatheory.lean` (`lake build`) | **`827` audited theorems · `0 sorry`** + **`171 / 171`** SHA-256 pins | Standard axioms `[propext, Classical.choice, Quot.sound]` only |
| **Cross-Backend Execution** | `taut test` (Kova + LLVM AOT + JIT) | **100% PASS (`live=0`)** across macOS ARM64, Linux x86_64/ARM64 | Zero Perceus leaks, verified on all 3 backends |

---

## Ecosystem & Contributing

- **[`taut-lang/gantry`](https://github.com/taut-lang/gantry)** — Pure-Taut Go 1.27 compiler consuming `p9ir` as a library dependency.
- **[`taut-lang/kova`](https://github.com/taut-lang/kova)** — Zero-LLVM native backend providing `kova.asm_parse`, KIR v0.1, and `kova verify-equiv`.
- **[`taut-lang/taut`](https://github.com/taut-lang/taut)** — Pure-Taut formally verified systems language & self-hosting compiler.
- **[Live Taut Arena](https://taut-lang.github.io/taut-arena/)** · **[Live Taut Leaderboards](https://taut-lang.github.io/taut-leaderboards/)**

Contributions are welcome — ensure `taut fmt --check`, `taut test --backend kova`, `13/13 LOCKED_100` (`0 ALLOWLIST`), and `cd proofs/lean4 && lake build` (`0 sorry`) pass before opening a PR.
