# `p9ir` — Pure-Taut 5-Architecture Plan 9 `.s` → Kova KIR/KBC Translator (`AGENTS.md`)

Repo-specific engineering and formal-verification rules for `taut-lang/p9ir`. Follow BOTH the workspace-level rules in `../AGENTS.md` / `../taut/AGENTS.md` and every invariant below.

## 1. Strategic Priority Order
1. **Tier 1 — Proof Coverage FIRST**: Maintain `100.0%` genuine, non-vacuous proof coverage (`0 NeedsProofOrSpec`, `0` vacuous `W0466`, `0` p9ir-local residual runtime traps) across ALL non-test packages (`core/`, `core/kernels/`, `arch/*`, `driver.taut`, `cmd/p9ir/`, `proofs/p9ir_proofs.taut`, `tools/*`), `0 sorry` Lean 4.36.0 metatheory (`axioms=0` in `taut-lean --strict --no-cache`, standard axioms only in `lake build`), and `100%` SHA-256 token-hash pin coverage (`verify/pins.txt`).
2. **Tier 2 — Correctness SECOND**: Maintain `100%` passing Kova + LLVM AOT test suites (`live=0`), `200/200` Kova Alive2 Z3 `unsat` equivalence proofs, `10/10` IEEE-754 FP NaN/`±0.0`/unordered-flag oracle checks, and `-O0 == -O2` differential parity.
3. **Tier 3 — Performance THIRD**: General verified lowering improvements without regressing Tiers 1–2.
4. **Tier 4 — Features FOURTH**: Keep `taut.toml` strictly `0.x`.

## 2. Architecture & Hygiene Invariants
- **100% Pure Taut**: Zero `.c`, `.cpp`, or `.py` source/script files in the repository.
- **1-Way Architecture DAG (`arch_dag.txt`)**:
  - Layer 0: `core`, `core/kernels`, `proofs`
  - Layer 1: `arch.{arm64,amd64,riscv64,arm,wasm}` (strictly isolated from sibling arches & upper layers)
  - Layer 2: `.` (`driver.taut`)
  - Layer 3: `cmd.p9ir`, `tools.*`
- **Modularity & Style**: Every non-test `.taut` file MUST stay `<= 1,450 LOC` (`<= 1,300` preferred), `0` closed-enum `_ =>` wildcards (`@deny(wildcard_match)`), `0` new `unsafe{}`, `taut fmt --check .`, and `0` `S001–S063` lint violations (`lint_style --strict --deny-warnings --max-file-loc 1450 --dag-config arch_dag.txt .`).
- **Lean 4 Hygiene**: `cd proofs/lean4 && lake build && lake setup-file P9IrMetatheory.lean` MUST exit `0`, AND `taut-lean verify-file --strict --no-cache --verbose proofs/lean4/P9IrMetatheory.lean` MUST report `mode=strict-zero-axiom` and `axioms=0 certified=0 transitive_axioms=[]`.
