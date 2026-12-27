/-!
# `p9ir` Formal Metatheory (`proofs/lean4/P9IrMetatheory.lean`)

Machine-checked Lean 4 (`v4.36.0`, zero Mathlib, `0 sorry`, `0` custom axioms)
metatheory directly modeling `p9ir`'s actual ABI, calling convention, frame layout,
Plan 9 pseudo-register addressing, flat-PC CFG branch resolution, and bit-packed
descriptor invariants across `core/ast.taut`, `core/abi.taut`, `core/kir_builder.taut`,
`core/branch_cfg.taut`, `arch/*/lower_*.taut`, and `proofs/p9ir_proofs.taut`:

1. **Exhaustive 6-Target `Arch` ABI Invariants** (`arm64`, `amd64`, `x86_32`, `riscv64`, `arm32`, `wasm`):
   - Tag bijection, word sizes (`4 | 8`), power-of-2 stack alignment (`4 | 8 | 16`),
     word-divides-stack-alignment, GPR count & arg-register bounds.
   - Strict caller-saved vs. callee-saved GPR disjointness across all architectures.
   - Return-register validity, slot-0 alignment, ABIInternal register injectivity
     (no argument slot aliasing), exact stack-spill boundary, `FuncSig.abi_internal` ↔
     `AbiRegId.abi_internal_arg_pos` round-trip bijection, and `x86_32` upper-register
     isolation (`r < 8`, preventing silent `amd64` `R8..R11` fallback).
2. **ABI0 Stack Frame Slot Layout & Call-Frame Alignment Preservation**:
   - `alignUp` monotonicity, idempotence, divisibility (`slot_offset % align = 0`), and
     additive composition.
   - Sequential ABI0 slot packing (`FuncSig.abi0_typed`): natural alignment, monotonic
     cursor growth, strict pairwise non-overlap, 8-byte parameter/return partition
     disjointness, `fp_frame_bytes` 8-byte alignment, and call-frame stack alignment
     preservation (`(sp - alignUp frame (stackAlignBytes a)) % stackAlignBytes a = 0`).
3. **Plan 9 Pseudo-Register (`FP`, `SP`, `SB`) Frame-Offset Bijections**:
   - Exact address round-trip & injectivity for `FP`, `SP`, and `SB`.
   - Full `FP ↔ SP` frame-offset bijection (`fpToSpOffset` / `spToFpOffset`), strict
     separation of local `SP` slots, saved return address, and caller `FP` args, plus
     `FpOff.is_valid_slot` overflow-free frame-bound preservation (`≤ 65536`).
4. **Flat-PC CFG Label & Branch-Target Bounds Preservation (`core/branch_cfg.taut`)**:
   - `pcRelTargetIdx`, `fallthroughTargetIdx`, `endBlockTargetIdx` (empty-function
     self-loop exclusion), label-map branch-target bounds preservation, and poison-free
     64-bit / 32-bit shift clamping.
5. **Bit-Packed Register & `OpSpec` Descriptor Bijections (`proofs/p9ir_proofs.taut`)**:
   - Zero-overlap round-trip & injectivity for `pack_p9_reg_meta` and `pack_opspec_meta`.
6. **Direct Binary KBC v1 Wire Bridges & Closed IR Opcode Bijections (`core/kbc_emit.taut`, `core/kir_ir.taut`)**:
   - `KirTy` wire-tag round-trip/injectivity/width/int-const characterization; `KirBinOp` `(opcode, wrapFlag)` injectivity & exact wrap-flag bijection; `KirIcmpPred`, `KirFcmpPred`, `KirMemOrder`, `KirAtomicRmwOp` injectivity & bounds; `Arch.to_kova_target` 64-bit soundness.
7. **KBC v1 Function Index Partitioning, Checked VReg/Block Lookup & SSA Allocation (`core/kbc_emit.taut`, `core/kir_builder.taut`)**:
   - Strict extern vs. defined function index disjointness/injectivity/bounds; fail-closed negative/OOB rejection in `map_kbc_vreg`/`map_kbc_bb`; monotonic, parameter-disjoint SSA value allocation (`alloc_val`).
8. **Trap-Free Division/Remainder, LL/SC Exclusive Atomics & Bitmask Bijections (`core/kir_builder_math.taut`, `core/exclusive.taut`, `core/ids.taut`, `proofs/p9ir_proofs.taut`)**:
   - Zero-divisor & `INT64_MIN / -1` trap-freedom for `safe_udiv_i64`/`safe_urem_i64`/`safe_sdiv_i64`; LL/SC CAS status `{0, 1}` exactness (`old = exp ↔ status = 0`); `pack_textflags` 5-bit bijection & `CondFlagMask` 4-bit closure.
9. **`DATA`/`GLOBL` Buffer Bounds & Little-Endian Byte-Packing Round-Trips (`core/abi.taut`, `proofs/p9ir_proofs.taut`)**:
   - Write-index bounds safety (`offset + byte_i < blob_len`) and exact little-endian 2/4/8-byte packing round-trip theorems (`mod 2^(8*w)`).
10. **Plan 9 Operand Width, Zero/Sign-Extension & Sub-Register Semantics (`amd64`, `arm64`, `riscv64`, `386`, `arm32`)**:
    - `zext8`/`zext16`/`zext32` bounds/idempotence/widening, `sext8`/`sext16`/`sext32` signed range/sign-bit equivalence, AMD64 32-bit zero-ext & partial/high-8 preservation, ARM64 `ZR` & RV64 `X0` write discard, RV64 `W`-op 32-bit sign extension.
11. **Multi-Arch Memory Addressing, Alignment & ARM64 Pre/Post-Index + `LDP`/`STP` Pairs**:
    - Scale `{1,2,4,8}` shift bijection, `adapt_operand` scale clamp, effective-address stride monotonicity & disjointness, natural alignment preservation, ARM64 pre/post-index writeback & pair non-overlap.
12. **Condition-Code Flags (`NZCV`/`EFLAGS`), 14-Condition Complement Involution & IEEE-754 Unordered NaN Semantics**:
    - 4-bit `CondFlagMask` round-trip/injectivity, exact 14-condition `invertCond` complement involution, ARM64 carry vs AMD64 borrow duality, ARM64 `FCMP` unordered NaN semantics (`arch/arm64/lower_arm64_flags.taut`).
13. **Stack-Frame, Callee-Saved ABI Register Preservation & Slot-Sort Permutation Soundness**:
    - Prologue/epilogue SP round-trip & alignment, callee-saved vs arg/ret disjointness, register-restore exactness, spill-slot pairwise disjointness, and `insertionSort` sortedness + length + exact multiset preservation (`sort_slots_by_offset`).
14. **ARM64 `WORD` Inline Decoding Non-Recursion (`b71918d`) & Instruction Bitfield / Register-Encoding Bounds**:
    - Well-founded depth-1 termination of ARM64 `WORD` decoding (decoded result never re-enters `rawWord`), 5-bit register bitfield bounds/injectivity, AMD64 REX/EVEX register-index bijections, `kova.asm_parse` adapter bijections.
15. **`A-11 v2` `TargetCaps` (`OPT-06`), `DEF-296` Independent Bitmanip & `DEF-295` Single-Rounding FMA Soundness**:
    - `Arch.to_cap_arch` bijection, pairwise independence of x86-64 `POPCNT`/`BMI1`/`LZCNT` across `v1`/`v2`/`v3` + negative controls, 4-way `FpContractMode` separation (`FiniteOnly`/`ErrorBound` never contract FMA), 3-axis `selectLoweringPath` completeness.
16. **`.kbc` v2 Proof-Carrying `FACT` (`KirFact`/`KbcFact`) Soundness & SHA-256 Tamper Rejection (`OPT-10`)**:
    - Wire enum bijections, v1/v2 version negotiation (`v1` rejects `HAS_FACTS`), zext/sext/mask/FP-offset/non-zero/interval-intersection soundness, narrow `i32` add/sub/mul `NoSignedOverflow`, IEEE-754 finite-float non-contraction (`DEF-295`), `DisjointRegion` irreflexivity/symmetry & fail-closed write invalidation, SHA-256 certificate tamper/forgery rejection.
-/

namespace P9IrMetatheory

-- =========================================================================
-- 1. Exhaustive 6-Target `Arch` ABI Specification (`core/ast.taut`, `core/abi.taut`)
-- =========================================================================

/-- Closed 6-target architecture enum mirroring `@ffi.repr(UInt8) pub enum Arch` in `core/ast.taut`. -/
inductive Arch where
  | arm64
  | amd64
  | x86_32
  | riscv64
  | arm32
  | wasm
  deriving DecidableEq

/-- Canonical `@ffi.repr(UInt8)` discriminant tag of `Arch`. -/
def archTag : Arch → Nat
  | .arm64   => 0
  | .amd64   => 1
  | .x86_32  => 2
  | .riscv64 => 3
  | .arm32   => 4
  | .wasm    => 5

/-- Checked discriminant decoder mirroring `Arch.from_tag`. -/
def archFromTag : Nat → Option Arch
  | 0 => some .arm64
  | 1 => some .amd64
  | 2 => some .x86_32
  | 3 => some .riscv64
  | 4 => some .arm32
  | 5 => some .wasm
  | _ => none

/-- Word size in bytes mirroring `Arch.word_bytes`. -/
def wordBytes : Arch → Nat
  | .x86_32 | .arm32 => 4
  | .arm64 | .amd64 | .riscv64 | .wasm => 8

/-- ABI stack alignment in bytes mirroring `Arch.stack_align_bytes`. -/
def stackAlignBytes : Arch → Nat
  | .arm64 | .amd64 | .riscv64 | .wasm => 16
  | .arm32  => 8
  | .x86_32 => 4

/-- Power-of-2 exponent of `stackAlignBytes`. -/
def stackAlignExp : Arch → Nat
  | .arm64 | .amd64 | .riscv64 | .wasm => 4
  | .arm32  => 3
  | .x86_32 => 2

/-- Addressable architectural GPR count mirroring `Arch.gpr_count`. -/
def gprCount : Arch → Nat
  | .arm64   => 31
  | .amd64   => 16
  | .x86_32  => 8
  | .riscv64 => 32
  | .arm32   => 16
  | .wasm    => 16

/-- Maximum Go ABIInternal integer parameter/return register slots (`Arch.abi_internal_max_regs`). -/
def abiInternalMaxRegs : Arch → Nat
  | .arm64   => 16
  | .amd64   => 9
  | .x86_32  => 5
  | .riscv64 => 16
  | .arm32   => 4
  | .wasm    => 16

/-- Maximum register-passed integer arguments scanned by `TextDecl.infer_sig` (`Arch.infer_max_arg_regs`). -/
def inferMaxArgRegs : Arch → Nat
  | .arm64   => 8
  | .amd64   => 6
  | .x86_32  => 5
  | .riscv64 => 8
  | .arm32   => 4
  | .wasm    => 8

/-- Canonical primary integer return register ID (`Arch.ret_reg_id`). -/
def retRegId : Arch → Nat
  | .arm64 | .amd64 | .x86_32 | .arm32 | .wasm => 0
  | .riscv64 => 10

/-- Go ABIInternal AMD64 integer register order (`Amd64GprId.abi_internal`):
    0:AX(0), 1:BX(3), 2:CX(1), 3:DI(7), 4:SI(6), 5:R8(8), 6:R9(9), 7:R10(10), 8:R11(11). -/
def amd64AbiReg : Nat → Nat
  | 0 => 0
  | 1 => 3
  | 2 => 1
  | 3 => 7
  | 4 => 6
  | 5 => 8
  | 6 => 9
  | 7 => 10
  | _ => 11

/-- Go ABIInternal integer slot-to-register mapping mirroring `Arch.abi_internal_reg`. -/
def abiInternalReg (a : Arch) (slotIdx : Nat) : Option Nat :=
  match a with
  | .arm64   => if slotIdx < 16 then some slotIdx else none
  | .amd64   => if slotIdx < 9 then some (amd64AbiReg slotIdx) else none
  | .x86_32  => if slotIdx < 5 then some (amd64AbiReg slotIdx) else none
  | .riscv64 => if slotIdx < 16 then some (10 + slotIdx) else none
  | .arm32   => if slotIdx < 4 then some slotIdx else none
  | .wasm    => if slotIdx < 16 then some slotIdx else none

/-- Inverse register-to-argument-slot lookup for AMD64 (`amd64_raw_arg_pos`). -/
def amd64RawArgPos : Nat → Option Nat
  | 0  => some 0
  | 3  => some 1
  | 1  => some 2
  | 7  => some 3
  | 6  => some 4
  | 8  => some 5
  | 9  => some 6
  | 10 => some 7
  | 11 => some 8
  | _  => none

/-- Inverse register-to-argument-slot lookup for X86_32 (`x86_32_raw_arg_pos`). -/
def x86_32RawArgPos : Nat → Option Nat
  | 0 => some 0
  | 3 => some 1
  | 1 => some 2
  | 7 => some 3
  | 6 => some 4
  | _ => none

/-- Inverse register-to-argument-slot lookup mirroring `AbiRegId.abi_internal_arg_pos`. -/
def abiInternalArgPos (a : Arch) (raw maxN : Nat) : Option Nat :=
  match a with
  | .arm64 | .arm32 | .wasm =>
    if raw < maxN then some raw else none
  | .riscv64 =>
    if 10 ≤ raw ∧ raw < 10 + maxN then some (raw - 10) else none
  | .amd64 =>
    match amd64RawArgPos raw with
    | some pos => if pos < maxN then some pos else none
    | none     => none
  | .x86_32 =>
    match x86_32RawArgPos raw with
    | some pos => if pos < maxN then some pos else none
    | none     => none

/-- Caller-saved (volatile / ABIInternal arg) GPR predicate mirroring `Arch.is_caller_saved_gpr`. -/
def isCallerSavedGpr (a : Arch) (r : Nat) : Bool :=
  match a with
  | .arm64   => decide (r ≤ 18)
  | .amd64   => decide (r = 0 ∨ r = 1 ∨ r = 2 ∨ r = 3 ∨ r = 6 ∨ r = 7 ∨ (8 ≤ r ∧ r ≤ 11))
  | .x86_32  => decide (r = 0 ∨ r = 1 ∨ r = 2 ∨ r = 3 ∨ r = 6 ∨ r = 7)
  | .riscv64 => decide ((5 ≤ r ∧ r ≤ 7) ∨ (10 ≤ r ∧ r ≤ 25) ∨ (28 ≤ r ∧ r ≤ 31))
  | .arm32   => decide (r ≤ 3 ∨ r = 12)
  | .wasm    => decide (r ≤ 15)

/-- Callee-saved (preserved across calls) GPR predicate mirroring `Arch.is_callee_saved_gpr`. -/
def isCalleeSavedGpr (a : Arch) (r : Nat) : Bool :=
  match a with
  | .arm64   => decide (19 ≤ r ∧ r ≤ 28)
  | .amd64   => decide (r = 5 ∨ (12 ≤ r ∧ r ≤ 15))
  | .x86_32  => decide (r = 5)
  | .riscv64 => decide (r = 8 ∨ r = 9 ∨ r = 26 ∨ r = 27)
  | .arm32   => decide (4 ≤ r ∧ r ≤ 11)
  | .wasm    => decide (r = 32 ∨ r = 34)

theorem arch_tag_roundtrip (a : Arch) :
    archFromTag (archTag a) = some a := by
  cases a <;> rfl

theorem arch_tag_injective (a b : Arch) (h : archTag a = archTag b) :
    a = b := by
  cases a <;> cases b <;> first | rfl | cases h

theorem arch_word_bytes_valid (a : Arch) :
    wordBytes a = 4 ∨ wordBytes a = 8 := by
  cases a
  · exact Or.inr rfl
  · exact Or.inr rfl
  · exact Or.inl rfl
  · exact Or.inr rfl
  · exact Or.inl rfl
  · exact Or.inr rfl

theorem arch_stack_align_pow2 (a : Arch) :
    stackAlignBytes a = 2 ^ stackAlignExp a ∧ 2 ≤ stackAlignExp a ∧ stackAlignExp a ≤ 4 := by
  cases a <;> decide

theorem arch_stack_align_pos (a : Arch) :
    0 < stackAlignBytes a := by
  cases a <;> decide

theorem arch_stack_align_divides_word (a : Arch) :
    wordBytes a ≤ stackAlignBytes a ∧ stackAlignBytes a % wordBytes a = 0 := by
  cases a <;> decide

theorem arch_arg_reg_bounds (a : Arch) :
    0 < inferMaxArgRegs a ∧ inferMaxArgRegs a ≤ abiInternalMaxRegs a ∧ abiInternalMaxRegs a ≤ gprCount a := by
  cases a <;> decide

/-- Strict caller-saved vs. callee-saved register disjointness across all 6 architectures and all register IDs. -/
theorem arch_caller_callee_disjoint (a : Arch) (r : Nat) :
    ¬ (isCallerSavedGpr a r = true ∧ isCalleeSavedGpr a r = true) := by
  cases a <;> intro h
  · have h1 : r ≤ 18 := of_decide_eq_true h.1
    have h2 : 19 ≤ r ∧ r ≤ 28 := of_decide_eq_true h.2
    omega
  · have h1 : r = 0 ∨ r = 1 ∨ r = 2 ∨ r = 3 ∨ r = 6 ∨ r = 7 ∨ (8 ≤ r ∧ r ≤ 11) := of_decide_eq_true h.1
    have h2 : r = 5 ∨ (12 ≤ r ∧ r ≤ 15) := of_decide_eq_true h.2
    omega
  · have h1 : r = 0 ∨ r = 1 ∨ r = 2 ∨ r = 3 ∨ r = 6 ∨ r = 7 := of_decide_eq_true h.1
    have h2 : r = 5 := of_decide_eq_true h.2
    omega
  · have h1 : (5 ≤ r ∧ r ≤ 7) ∨ (10 ≤ r ∧ r ≤ 25) ∨ (28 ≤ r ∧ r ≤ 31) := of_decide_eq_true h.1
    have h2 : r = 8 ∨ r = 9 ∨ r = 26 ∨ r = 27 := of_decide_eq_true h.2
    omega
  · have h1 : r ≤ 3 ∨ r = 12 := of_decide_eq_true h.1
    have h2 : 4 ≤ r ∧ r ≤ 11 := of_decide_eq_true h.2
    omega
  · have h1 : r ≤ 15 := of_decide_eq_true h.1
    have h2 : r = 32 ∨ r = 34 := of_decide_eq_true h.2
    omega

theorem arch_ret_reg_valid (a : Arch) :
    retRegId a < gprCount a ∧ isCallerSavedGpr a (retRegId a) = true ∧ isCalleeSavedGpr a (retRegId a) = false := by
  cases a <;> decide

theorem arch_ret_reg_eq_slot0 (a : Arch) :
    abiInternalReg a 0 = some (retRegId a) := by
  cases a <;> rfl

theorem amd64AbiReg_in_bounds (i : Nat) (hi : i < 9) :
    amd64AbiReg i < 16 ∧ isCallerSavedGpr .amd64 (amd64AbiReg i) = true := by
  match i with
  | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 => decide
  | n + 9 => omega

theorem x86_32_abiReg_in_bounds (i : Nat) (hi : i < 5) :
    amd64AbiReg i < 8 ∧ isCallerSavedGpr .x86_32 (amd64AbiReg i) = true := by
  match i with
  | 0 | 1 | 2 | 3 | 4 => decide
  | n + 5 => omega

theorem arch_abi_reg_in_bounds (a : Arch) (i r : Nat)
    (h : abiInternalReg a i = some r) :
    i < abiInternalMaxRegs a ∧ r < gprCount a := by
  cases a
  · dsimp only [abiInternalReg, abiInternalMaxRegs, gprCount] at h ⊢
    split at h
    · rename_i hi; injection h with hr; subst hr; exact ⟨hi, by omega⟩
    · cases h
  · dsimp only [abiInternalReg, abiInternalMaxRegs, gprCount] at h ⊢
    split at h
    · rename_i hi; injection h with hr; subst hr
      exact ⟨hi, (amd64AbiReg_in_bounds i hi).1⟩
    · cases h
  · dsimp only [abiInternalReg, abiInternalMaxRegs, gprCount] at h ⊢
    split at h
    · rename_i hi; injection h with hr; subst hr
      exact ⟨hi, (x86_32_abiReg_in_bounds i hi).1⟩
    · cases h
  · dsimp only [abiInternalReg, abiInternalMaxRegs, gprCount] at h ⊢
    split at h
    · rename_i hi; injection h with hr; subst hr; exact ⟨hi, by omega⟩
    · cases h
  · dsimp only [abiInternalReg, abiInternalMaxRegs, gprCount] at h ⊢
    split at h
    · rename_i hi; injection h with hr; subst hr; exact ⟨hi, by omega⟩
    · cases h
  · dsimp only [abiInternalReg, abiInternalMaxRegs, gprCount] at h ⊢
    split at h
    · rename_i hi; injection h with hr; subst hr; exact ⟨hi, by omega⟩
    · cases h

theorem arch_abi_reg_spill_none (a : Arch) (i : Nat)
    (hge : abiInternalMaxRegs a ≤ i) :
    abiInternalReg a i = none := by
  cases a <;> dsimp only [abiInternalReg, abiInternalMaxRegs] at hge ⊢ <;> split <;> first | rfl | omega

theorem arch_abi_reg_caller_saved (a : Arch) (i r : Nat)
    (h : abiInternalReg a i = some r) :
    isCallerSavedGpr a r = true ∧ isCalleeSavedGpr a r = false := by
  have hcaller : isCallerSavedGpr a r = true := by
    cases a
    · dsimp only [abiInternalReg] at h
      split at h
      · rename_i hi; injection h with hr; subst hr
        dsimp only [isCallerSavedGpr]; exact decide_eq_true (by omega)
      · cases h
    · dsimp only [abiInternalReg] at h
      split at h
      · rename_i hi; injection h with hr; subst hr
        exact (amd64AbiReg_in_bounds i hi).2
      · cases h
    · dsimp only [abiInternalReg] at h
      split at h
      · rename_i hi; injection h with hr; subst hr
        exact (x86_32_abiReg_in_bounds i hi).2
      · cases h
    · dsimp only [abiInternalReg] at h
      split at h
      · rename_i hi; injection h with hr; subst hr
        dsimp only [isCallerSavedGpr]; exact decide_eq_true (by omega)
      · cases h
    · dsimp only [abiInternalReg] at h
      split at h
      · rename_i hi; injection h with hr; subst hr
        dsimp only [isCallerSavedGpr]; exact decide_eq_true (by omega)
      · cases h
    · dsimp only [abiInternalReg] at h
      split at h
      · rename_i hi; injection h with hr; subst hr
        dsimp only [isCallerSavedGpr]; exact decide_eq_true (by omega)
      · cases h
  refine ⟨hcaller, ?_⟩
  cases hcs : isCalleeSavedGpr a r
  · rfl
  · exfalso
    exact arch_caller_callee_disjoint a r ⟨hcaller, hcs⟩

theorem amd64AbiReg_injective (i j : Nat) (hi : i < 9) (hj : j < 9)
    (heq : amd64AbiReg i = amd64AbiReg j) :
    i = j := by
  match i, j with
  | 0, 0 | 1, 1 | 2, 2 | 3, 3 | 4, 4 | 5, 5 | 6, 6 | 7, 7 | 8, 8 => rfl
  | 0, 1 | 0, 2 | 0, 3 | 0, 4 | 0, 5 | 0, 6 | 0, 7 | 0, 8
  | 1, 0 | 1, 2 | 1, 3 | 1, 4 | 1, 5 | 1, 6 | 1, 7 | 1, 8
  | 2, 0 | 2, 1 | 2, 3 | 2, 4 | 2, 5 | 2, 6 | 2, 7 | 2, 8
  | 3, 0 | 3, 1 | 3, 2 | 3, 4 | 3, 5 | 3, 6 | 3, 7 | 3, 8
  | 4, 0 | 4, 1 | 4, 2 | 4, 3 | 4, 5 | 4, 6 | 4, 7 | 4, 8
  | 5, 0 | 5, 1 | 5, 2 | 5, 3 | 5, 4 | 5, 6 | 5, 7 | 5, 8
  | 6, 0 | 6, 1 | 6, 2 | 6, 3 | 6, 4 | 6, 5 | 6, 7 | 6, 8
  | 7, 0 | 7, 1 | 7, 2 | 7, 3 | 7, 4 | 7, 5 | 7, 6 | 7, 8
  | 8, 0 | 8, 1 | 8, 2 | 8, 3 | 8, 4 | 8, 5 | 8, 6 | 8, 7 => cases heq
  | _ + 9, _ => omega
  | _, _ + 9 => omega

/-- Distinct ABIInternal parameter/return slots NEVER alias the same architectural register on any `Arch`. -/
theorem arch_abi_reg_injective (a : Arch) (i j r : Nat)
    (hi : abiInternalReg a i = some r)
    (hj : abiInternalReg a j = some r) :
    i = j := by
  cases a
  · dsimp only [abiInternalReg] at hi hj
    split at hi <;> split at hj
    · injection hi with h1; injection hj with h2; omega
    · cases hj
    · cases hi
    · cases hi
  · dsimp only [abiInternalReg] at hi hj
    split at hi <;> split at hj
    · rename_i hlti hltj
      injection hi with h1; injection hj with h2
      exact amd64AbiReg_injective i j hlti hltj (by omega)
    · cases hj
    · cases hi
    · cases hi
  · dsimp only [abiInternalReg] at hi hj
    split at hi <;> split at hj
    · rename_i hlti hltj
      injection hi with h1; injection hj with h2
      exact amd64AbiReg_injective i j (by omega) (by omega) (by omega)
    · cases hj
    · cases hi
    · cases hi
  · dsimp only [abiInternalReg] at hi hj
    split at hi <;> split at hj
    · injection hi with h1; injection hj with h2; omega
    · cases hj
    · cases hi
    · cases hi
  · dsimp only [abiInternalReg] at hi hj
    split at hi <;> split at hj
    · injection hi with h1; injection hj with h2; omega
    · cases hj
    · cases hi
    · cases hi
  · dsimp only [abiInternalReg] at hi hj
    split at hi <;> split at hj
    · injection hi with h1; injection hj with h2; omega
    · cases hj
    · cases hi
    · cases hi

theorem amd64_raw_arg_pos_roundtrip (i : Nat) (hi : i < 9) :
    amd64RawArgPos (amd64AbiReg i) = some i := by
  match i with
  | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 => rfl
  | _ + 9 => omega

theorem x86_32_raw_arg_pos_roundtrip (i : Nat) (hi : i < 5) :
    x86_32RawArgPos (amd64AbiReg i) = some i := by
  match i with
  | 0 | 1 | 2 | 3 | 4 => rfl
  | _ + 5 => omega

/-- Exact slot-to-register-to-slot round-trip bijection between `FuncSig.abi_internal`
    and `AbiRegId.abi_internal_arg_pos` across all 6 architectures. -/
theorem arch_abi_arg_pos_roundtrip (a : Arch) (i r : Nat)
    (hi : i < inferMaxArgRegs a)
    (hreg : abiInternalReg a i = some r) :
    abiInternalArgPos a r (inferMaxArgRegs a) = some i := by
  cases a
  · dsimp only [inferMaxArgRegs, abiInternalReg, abiInternalArgPos] at hi hreg ⊢
    split at hreg
    · injection hreg with hr; subst hr
      split
      · rfl
      · omega
    · cases hreg
  · dsimp only [inferMaxArgRegs, abiInternalReg, abiInternalArgPos] at hi hreg ⊢
    split at hreg
    · rename_i h9
      injection hreg with hr; subst hr
      rw [amd64_raw_arg_pos_roundtrip i h9]
      dsimp only
      split
      · rfl
      · omega
    · cases hreg
  · dsimp only [inferMaxArgRegs, abiInternalReg, abiInternalArgPos] at hi hreg ⊢
    split at hreg
    · rename_i h5
      injection hreg with hr; subst hr
      rw [x86_32_raw_arg_pos_roundtrip i h5]
      dsimp only
      split
      · rfl
      · omega
    · omega
  · dsimp only [inferMaxArgRegs, abiInternalReg, abiInternalArgPos] at hi hreg ⊢
    split at hreg
    · injection hreg with hr; subst hr
      split
      · exact congrArg some (by omega)
      · omega
    · cases hreg
  · dsimp only [inferMaxArgRegs, abiInternalReg, abiInternalArgPos] at hi hreg ⊢
    split at hreg
    · injection hreg with hr; subst hr
      split
      · rfl
      · omega
    · omega
  · dsimp only [inferMaxArgRegs, abiInternalReg, abiInternalArgPos] at hi hreg ⊢
    split at hreg
    · injection hreg with hr; subst hr
      split
      · rfl
      · omega
    · cases hreg

/-- Directly encodes the P0-7 regression invariant: 32-bit `x86_32` NEVER inherits
    64-bit `amd64` upper registers (`R8..R11`). -/
theorem arch_x86_32_no_amd64_high_regs (i r : Nat)
    (h : abiInternalReg .x86_32 i = some r) :
    r < 8 := by
  exact (arch_abi_reg_in_bounds .x86_32 i r h).2

theorem arch_distinct_abi_profiles :
    abiInternalReg .amd64 1 ≠ abiInternalReg .arm64 1 ∧
    abiInternalReg .riscv64 0 ≠ abiInternalReg .arm64 0 ∧
    abiInternalReg .amd64 5 ≠ abiInternalReg .x86_32 5 ∧
    abiInternalReg .arm32 4 ≠ abiInternalReg .arm64 4 ∧
    wordBytes .arm32 ≠ wordBytes .wasm := by
  decide

-- =========================================================================
-- 2. ABI0 Stack Frame Slot Layout, Alignment & Call-Frame Preservation
-- =========================================================================

/-- Natural alignment rounding mirroring `FuncSig.abi0_typed` & `FuncSig.fp_frame_bytes`. -/
def alignUp (off align : Nat) : Nat :=
  let r := off % align
  if r = 0 then off else off + (align - r)

theorem alignUp_ge (off align : Nat) :
    off ≤ alignUp off align := by
  unfold alignUp; dsimp only; split <;> omega

theorem alignUp_mod_zero (off align : Nat) (ha : 0 < align) :
    alignUp off align % align = 0 := by
  unfold alignUp; dsimp only
  split
  · assumption
  · have hlt : off % align < align := Nat.mod_lt off ha
    have hdm := Nat.div_add_mod off align
    have h1 : off + (align - off % align) = (off / align + 1) * align := by
      rw [Nat.add_mul, Nat.one_mul, Nat.mul_comm (off / align) align]
      omega
    rw [h1, Nat.mul_mod_left]

theorem alignUp_fixed_of_mod_zero (off align : Nat) (hmod : off % align = 0) :
    alignUp off align = off := by
  unfold alignUp; dsimp only; split
  · rfl
  · omega

theorem alignUp_idempotent (off align : Nat) (ha : 0 < align) :
    alignUp (alignUp off align) align = alignUp off align :=
  alignUp_fixed_of_mod_zero (alignUp off align) align (alignUp_mod_zero off align ha)

theorem alignUp_monotone (off1 off2 align : Nat) (ha : 0 < align) (hle : off1 ≤ off2) :
    alignUp off1 align ≤ alignUp off2 align := by
  have hlt1 : off1 % align < align := Nat.mod_lt off1 ha
  have hlt2 : off2 % align < align := Nat.mod_lt off2 ha
  have hdiv1 : align * (off1 / align) + off1 % align = off1 := Nat.div_add_mod off1 align
  have hdiv2 : align * (off2 / align) + off2 % align = off2 := Nat.div_add_mod off2 align
  have hq : off1 / align ≤ off2 / align := Nat.div_le_div_right hle
  unfold alignUp; dsimp only
  split <;> split
  · exact hle
  · omega
  · rename_i hne1 hzero2
    have hqlt : off1 / align < off2 / align := by
      cases Nat.eq_or_lt_of_le hq with
      | inl heq => rw [heq] at hdiv1; omega
      | inr hlt => exact hlt
    have hmul : align * (off1 / align + 1) ≤ align * (off2 / align) :=
      Nat.mul_le_mul_left align hqlt
    rw [Nat.mul_add, Nat.mul_one] at hmul
    omega
  · have hmul : align * (off1 / align) ≤ align * (off2 / align) :=
      Nat.mul_le_mul_left align hq
    omega

theorem alignUp_pos_of_pos (off align : Nat) (hoff : 0 < off) :
    0 < alignUp off align := by
  have hge := alignUp_ge off align
  omega

/-- Single ABI0 slot allocation: returns `(alignedStartOffset, nextCursor)`. -/
def slotAlloc (curOff sz : Nat) : Nat × Nat :=
  let al := if 0 < sz then sz else 1
  let start := alignUp curOff al
  (start, start + sz)

theorem slotAlloc_aligned (curOff sz : Nat) (hsz : 0 < sz) :
    (slotAlloc curOff sz).1 % sz = 0 := by
  unfold slotAlloc; dsimp only
  split
  · exact alignUp_mod_zero curOff sz hsz
  · omega

theorem slotAlloc_monotone (curOff sz : Nat) :
    curOff ≤ (slotAlloc curOff sz).1 ∧ (slotAlloc curOff sz).1 + sz = (slotAlloc curOff sz).2 := by
  unfold slotAlloc; dsimp only
  exact ⟨alignUp_ge curOff (if 0 < sz then sz else 1), rfl⟩

/-- Sequential ABI0 slot layout mirroring the loop in `FuncSig.abi0_typed`:
    returns `(allocated (offset, size) pairs, finalCursor)`. -/
def layoutSlots : Nat → List Nat → List (Nat × Nat) × Nat
  | curOff, [] => ([], curOff)
  | curOff, sz :: rest =>
    let step := slotAlloc curOff sz
    let tail := layoutSlots step.2 rest
    ((step.1, sz) :: tail.1, tail.2)

theorem layoutSlots_monotone (curOff : Nat) (sizes : List Nat) :
    curOff ≤ (layoutSlots curOff sizes).2 := by
  induction sizes generalizing curOff with
  | nil => exact Nat.le_refl curOff
  | cons sz rest ih =>
    unfold layoutSlots; dsimp only
    have hstep := slotAlloc_monotone curOff sz
    have htail := ih (slotAlloc curOff sz).2
    omega

theorem layoutSlots_in_bounds (curOff : Nat) (sizes : List Nat) (sl : Nat × Nat)
    (hmem : sl ∈ (layoutSlots curOff sizes).1) :
    curOff ≤ sl.1 ∧ sl.1 + sl.2 ≤ (layoutSlots curOff sizes).2 := by
  induction sizes generalizing curOff with
  | nil => cases hmem
  | cons sz rest ih =>
    unfold layoutSlots at hmem ⊢
    dsimp only at hmem ⊢
    cases hmem with
    | head =>
      have hstep := slotAlloc_monotone curOff sz
      have htail := layoutSlots_monotone (slotAlloc curOff sz).2 rest
      omega
    | tail _ htl =>
      have hstep := slotAlloc_monotone curOff sz
      have hsub := ih (slotAlloc curOff sz).2 htl
      omega

theorem layoutSlots_all_aligned (curOff : Nat) (sizes : List Nat)
    (hpos : ∀ sz ∈ sizes, 0 < sz)
    (sl : Nat × Nat)
    (hmem : sl ∈ (layoutSlots curOff sizes).1) :
    0 < sl.2 ∧ sl.1 % sl.2 = 0 := by
  induction sizes generalizing curOff with
  | nil => cases hmem
  | cons sz rest ih =>
    unfold layoutSlots at hmem
    dsimp only at hmem
    have hsz : 0 < sz := hpos sz (List.Mem.head rest)
    cases hmem with
    | head =>
      exact ⟨hsz, slotAlloc_aligned curOff sz hsz⟩
    | tail _ htl =>
      exact ih (slotAlloc curOff sz).2 (fun x hx => hpos x (List.Mem.tail sz hx)) htl

/-- Every pair of slots allocated by `layoutSlots` is strictly non-overlapping (`o1 + s1 ≤ o2`). -/
theorem layoutSlots_pairwise_disjoint (curOff : Nat) (sizes : List Nat) :
    (layoutSlots curOff sizes).1.Pairwise (fun a b => a.1 + a.2 ≤ b.1) := by
  induction sizes generalizing curOff with
  | nil => exact List.Pairwise.nil
  | cons sz rest ih =>
    unfold layoutSlots; dsimp only
    refine List.Pairwise.cons ?_ (ih (slotAlloc curOff sz).2)
    intro b hb
    have hstep := slotAlloc_monotone curOff sz
    have hb_in := layoutSlots_in_bounds (slotAlloc curOff sz).2 rest b hb
    omega

/-- ABI0 parameter & return areas separated by `alignUp paramEnd 8` are strictly disjoint:
    no parameter slot ever overlaps any return slot. -/
theorem abi0_params_rets_disjoint (paramSizes retSizes : List Nat)
    (p r : Nat × Nat)
    (hp : p ∈ (layoutSlots 0 paramSizes).1)
    (hr : r ∈ (layoutSlots (alignUp (layoutSlots 0 paramSizes).2 8) retSizes).1) :
    p.1 + p.2 ≤ r.1 := by
  have hp_b := layoutSlots_in_bounds 0 paramSizes p hp
  have hal := alignUp_ge (layoutSlots 0 paramSizes).2 8
  have hr_b := layoutSlots_in_bounds (alignUp (layoutSlots 0 paramSizes).2 8) retSizes r hr
  omega

/-- Model of `FuncSig.fp_frame_bytes`: minimum 8 bytes, aligned up to 8 bytes. -/
def fpFrameBytes (rawEnd : Nat) : Nat :=
  alignUp (if rawEnd < 8 then 8 else rawEnd) 8

theorem fpFrameBytes_invariants (rawEnd : Nat) :
    fpFrameBytes rawEnd % 8 = 0 ∧ 8 ≤ fpFrameBytes rawEnd ∧ rawEnd ≤ fpFrameBytes rawEnd := by
  unfold fpFrameBytes
  split
  · have hmod := alignUp_mod_zero 8 8 (by decide)
    have hge := alignUp_ge 8 8
    exact ⟨hmod, by omega, by omega⟩
  · have hmod := alignUp_mod_zero rawEnd 8 (by decide)
    have hge := alignUp_ge rawEnd 8
    exact ⟨hmod, by omega, by omega⟩

/-- Subtracting an aligned multiple preserves modulus zero (`(sp - k) % a = 0`). -/
theorem sub_aligned_mod_zero (sp k align : Nat)
    (hsp : sp % align = 0) (hk : k % align = 0) (hle : k ≤ sp) :
    (sp - k) % align = 0 := by
  have hds := Nat.div_add_mod sp align
  have hdk := Nat.div_add_mod k align
  have hq : k / align ≤ sp / align := Nat.div_le_div_right hle
  have hsplit : sp / align = (sp / align - k / align) + k / align := by omega
  have hmul : (sp / align) * align = (sp / align - k / align) * align + (k / align) * align := by
    rw [← Nat.add_mul, ← hsplit]
  have hcm1 := Nat.mul_comm (sp / align) align
  have hcm2 := Nat.mul_comm (k / align) align
  have hsub : sp - k = (sp / align - k / align) * align := by omega
  rw [hsub, Nat.mul_mod_left]

/-- ABI stack-alignment preservation across function calls for all 6 architectures:
    pushing a frame rounded to `stackAlignBytes a` keeps `SP % stackAlignBytes a = 0`. -/
theorem abi_call_preserves_stack_align (a : Arch) (sp frameBytes : Nat)
    (hsp : sp % stackAlignBytes a = 0)
    (hle : alignUp frameBytes (stackAlignBytes a) ≤ sp) :
    (sp - alignUp frameBytes (stackAlignBytes a)) % stackAlignBytes a = 0 := by
  have ha := arch_stack_align_pos a
  have hf := alignUp_mod_zero frameBytes (stackAlignBytes a) ha
  exact sub_aligned_mod_zero sp (alignUp frameBytes (stackAlignBytes a)) (stackAlignBytes a) hsp hf hle

/-- Monotonic downward stack growth on any non-empty call frame. -/
theorem abi_call_monotonic_stack_growth (a : Arch) (sp frameBytes : Nat)
    (hpos : 0 < frameBytes)
    (hle : alignUp frameBytes (stackAlignBytes a) ≤ sp) :
    sp - alignUp frameBytes (stackAlignBytes a) < sp := by
  have hf := alignUp_pos_of_pos frameBytes (stackAlignBytes a) hpos
  omega

-- =========================================================================
-- 3. Plan 9 Pseudo-Register (`FP`, `SP`, `SB`) Frame-Offset Bijections
-- =========================================================================

/-- Plan 9's three architectural pseudo-registers (`core/ast.taut`). -/
inductive PseudoReg where
  | fp
  | sp
  | sb
  deriving DecidableEq

/-- Effective address computation for a Plan 9 pseudo-register base + non-negative offset. -/
def pseudoAddr (base off : Nat) : Nat :=
  base + off

/-- Inverse offset recovery given the pseudo-register base. -/
def pseudoOff (base addr : Nat) : Nat :=
  addr - base

theorem pseudoAddr_roundtrip (base off : Nat) :
    pseudoOff base (pseudoAddr base off) = off := by
  unfold pseudoOff pseudoAddr; omega

theorem pseudoOff_roundtrip (base addr : Nat) (hle : base ≤ addr) :
    pseudoAddr base (pseudoOff base addr) = addr := by
  unfold pseudoAddr pseudoOff; omega

theorem pseudoAddr_injective (base o1 o2 : Nat)
    (h : pseudoAddr base o1 = pseudoAddr base o2) :
    o1 = o2 := by
  unfold pseudoAddr at h; omega

/-- Plan 9 canonical `FP`-to-`SP` frame offset translation:
    an argument at `off(FP)` sits at `(frameSize + retAddrSize + off)(SP)`. -/
def fpToSpOffset (frameSize retAddrSize fpOff : Nat) : Nat :=
  frameSize + retAddrSize + fpOff

/-- Exact inverse `SP`-to-`FP` frame offset translation. -/
def spToFpOffset (frameSize retAddrSize spOff : Nat) : Nat :=
  spOff - (frameSize + retAddrSize)

theorem fp_to_sp_left_inv (frameSize retAddrSize fpOff : Nat) :
    spToFpOffset frameSize retAddrSize (fpToSpOffset frameSize retAddrSize fpOff) = fpOff := by
  unfold spToFpOffset fpToSpOffset; omega

theorem fp_to_sp_right_inv (frameSize retAddrSize spOff : Nat)
    (hle : frameSize + retAddrSize ≤ spOff) :
    fpToSpOffset frameSize retAddrSize (spToFpOffset frameSize retAddrSize spOff) = spOff := by
  unfold fpToSpOffset spToFpOffset; omega

theorem fp_to_sp_injective (frameSize retAddrSize o1 o2 : Nat)
    (h : fpToSpOffset frameSize retAddrSize o1 = fpToSpOffset frameSize retAddrSize o2) :
    o1 = o2 := by
  unfold fpToSpOffset at h; omega

/-- Local `SP` frame `[0, frameSize)`, saved return address `[frameSize, frameSize + wordBytes a)`,
    and caller `FP` slots `[frameSize + wordBytes a, ...)` are pairwise strictly disjoint. -/
theorem fp_sp_retaddr_regions_disjoint (a : Arch) (frameSize localOff fpOff : Nat)
    (hloc : localOff < frameSize) :
    localOff < frameSize ∧
    frameSize < frameSize + wordBytes a ∧
    frameSize + wordBytes a ≤ fpToSpOffset frameSize (wordBytes a) fpOff := by
  have hwb : 0 < wordBytes a := by cases a <;> decide
  unfold fpToSpOffset
  omega

/-- Maximum ABI0 FP frame size constant mirroring `MAX_FP_OFFSET` / `P9_MAX_FP_FRAME`. -/
def MAX_FP_OFFSET : Nat := 65536

/-- Valid ABI0 slot check mirroring `FpOff.is_valid_slot` in `core/abi.taut`. -/
def isValidFpSlot (off sz : Nat) : Bool :=
  decide ((sz = 1 ∨ sz = 2 ∨ sz = 4 ∨ sz = 8) ∧ off ≤ MAX_FP_OFFSET - sz)

theorem fp_slot_valid_no_overflow (off sz : Nat)
    (h : isValidFpSlot off sz = true) :
    0 < sz ∧ sz ≤ 8 ∧ off + sz ≤ MAX_FP_OFFSET := by
  unfold isValidFpSlot at h
  have hp := of_decide_eq_true h
  unfold MAX_FP_OFFSET at hp ⊢
  omega

-- =========================================================================
-- 4. Flat-PC CFG Label & Branch-Target Bounds (`core/branch_cfg.taut`)
-- =========================================================================

/-- Faithful model of `pc_rel_target_idx` in `core/branch_cfg.taut`:
    resolves `curIdx + pcOffset` iff it lands within `[0, nInsts]`. -/
def pcRelTargetIdx (curIdx : Nat) (pcOffset : Int) (nInsts : Nat) : Option Nat :=
  let tgt : Int := (curIdx : Int) + pcOffset
  if 0 ≤ tgt ∧ tgt ≤ (nInsts : Int) then
    some tgt.toNat
  else
    none

/-- Faithful model of `fallthrough_target_idx` in `core/branch_cfg.taut`. -/
def fallthroughTargetIdx (curIdx nInsts : Nat) : Option Nat :=
  if curIdx < nInsts then some (curIdx + 1) else none

/-- Faithful model of `end_block_target_idx` in `core/branch_cfg.taut`. -/
def endBlockTargetIdx (nInsts : Nat) : Option Nat :=
  if 0 < nInsts then some nInsts else none

theorem pcRelTargetIdx_in_bounds (curIdx nInsts tgt : Nat) (pcOffset : Int)
    (h : pcRelTargetIdx curIdx pcOffset nInsts = some tgt) :
    tgt ≤ nInsts := by
  unfold pcRelTargetIdx at h
  dsimp only at h
  split at h
  · rename_i hcond
    injection h with ht
    subst ht
    omega
  · cases h

theorem pcRelTargetIdx_zero_self (curIdx nInsts : Nat) (hle : curIdx ≤ nInsts) :
    pcRelTargetIdx curIdx 0 nInsts = some curIdx := by
  unfold pcRelTargetIdx; dsimp only
  split
  · exact congrArg some (by omega)
  · omega

theorem pcRelTargetIdx_oob_neg (curIdx nInsts : Nat) (pcOffset : Int)
    (hneg : (curIdx : Int) + pcOffset < 0) :
    pcRelTargetIdx curIdx pcOffset nInsts = none := by
  unfold pcRelTargetIdx; dsimp only
  split
  · omega
  · rfl

theorem pcRelTargetIdx_oob_pos (curIdx nInsts : Nat) (pcOffset : Int)
    (hhi : (nInsts : Int) < (curIdx : Int) + pcOffset) :
    pcRelTargetIdx curIdx pcOffset nInsts = none := by
  unfold pcRelTargetIdx; dsimp only
  split
  · omega
  · rfl

theorem fallthroughTargetIdx_bounds (curIdx nInsts nxt : Nat)
    (h : fallthroughTargetIdx curIdx nInsts = some nxt) :
    nxt = curIdx + 1 ∧ 1 ≤ nxt ∧ nxt ≤ nInsts := by
  unfold fallthroughTargetIdx at h
  split at h
  · injection h with hn; omega
  · cases h

theorem endBlockTargetIdx_empty_none :
    endBlockTargetIdx 0 = none := by
  rfl

theorem endBlockTargetIdx_nonempty (nInsts : Nat) (hpos : 0 < nInsts) :
    endBlockTargetIdx nInsts = some nInsts := by
  unfold endBlockTargetIdx
  split
  · rfl
  · omega

/-- Abstract branch-target resolution combining named label lookup and PC-relative offset,
    mirroring `BranchCfg.resolve_branch_bb` in `core/branch_cfg.taut`. -/
inductive BranchTarget where
  | labelRef (lbl : Nat)
  | pcRel (offset : Int)
  | invalid

def resolveBranchTarget (labelMap : Nat → Option Nat) (curIdx nInsts : Nat) :
    BranchTarget → Option Nat
  | .labelRef lbl => labelMap lbl
  | .pcRel off    => pcRelTargetIdx curIdx off nInsts
  | .invalid      => none

/-- If every entry in `labelMap` points within `[0, nInsts]` (guaranteed by `BranchCfgPlan.flatten`),
    then EVERY resolved branch target stays strictly inside `[0, nInsts]`. -/
theorem resolveBranchTarget_preserves_bounds
    (labelMap : Nat → Option Nat) (curIdx nInsts tgt : Nat) (bt : BranchTarget)
    (hlabels : ∀ lbl idx, labelMap lbl = some idx → idx ≤ nInsts)
    (hres : resolveBranchTarget labelMap curIdx nInsts bt = some tgt) :
    tgt ≤ nInsts := by
  cases bt with
  | labelRef lbl => exact hlabels lbl tgt hres
  | pcRel off => exact pcRelTargetIdx_in_bounds curIdx nInsts tgt off hres
  | invalid => cases hres

/-- Poison-free KIR shift count clamping mirroring `ShiftAmt64.clamp` & `ShiftAmt32.clamp`. -/
def shiftClamp64 (raw : Nat) : Nat := raw % 64
def shiftClamp32 (raw : Nat) : Nat := raw % 32

theorem shiftClamp64_lt_64 (raw : Nat) : shiftClamp64 raw < 64 :=
  Nat.mod_lt raw (by decide)

theorem shiftClamp32_lt_32 (raw : Nat) : shiftClamp32 raw < 32 :=
  Nat.mod_lt raw (by decide)

-- =========================================================================
-- 5. Bit-Packed Register & `OpSpec` Metadata Bijections (`proofs/p9ir_proofs.taut`)
-- =========================================================================

/-- Arithmetic model of `pack_p9_reg_meta` (`[2:0] arch_id | [4:3] reg_class | [9:5] reg_num |
    [14:10] width_bytes | [15] is_high8`). -/
def packP9RegMeta (archId regClass regNum widthBytes isHigh8 : Nat) : Nat :=
  archId + 8 * regClass + 32 * regNum + 1024 * widthBytes + 32768 * isHigh8

theorem packP9RegMeta_roundtrip
    (archId regClass regNum widthBytes isHigh8 : Nat)
    (h0 : archId < 8) (h1 : regClass < 4) (h2 : regNum < 32)
    (h3 : widthBytes < 32) (h4 : isHigh8 < 2) :
    let w := packP9RegMeta archId regClass regNum widthBytes isHigh8
    w % 8 = archId ∧
    (w / 8) % 4 = regClass ∧
    (w / 32) % 32 = regNum ∧
    (w / 1024) % 32 = widthBytes ∧
    (w / 32768) % 2 = isHigh8 := by
  dsimp only [packP9RegMeta]
  omega

theorem packP9RegMeta_injective
    (a1 c1 r1 w1 h1 a2 c2 r2 w2 h2 : Nat)
    (ha1 : a1 < 8) (hc1 : c1 < 4) (hr1 : r1 < 32) (hw1 : w1 < 32)
    (ha2 : a2 < 8) (hc2 : c2 < 4) (hr2 : r2 < 32) (hw2 : w2 < 32)
    (heq : packP9RegMeta a1 c1 r1 w1 h1 = packP9RegMeta a2 c2 r2 w2 h2) :
    a1 = a2 ∧ c1 = c2 ∧ r1 = r2 ∧ w1 = w2 ∧ h1 = h2 := by
  unfold packP9RegMeta at heq
  omega

/-- Arithmetic model of `pack_opspec_meta` / `pack_op_spec_bits` (`[4:0] family_id | [9:5] width_bytes |
    [13:10] flags_read | [17:14] flags_written | [18] is_term | [19] is_supported`). -/
def packOpSpecMeta (familyId widthBytes flagsRead flagsWritten isTerm isSupported : Nat) : Nat :=
  familyId + 32 * widthBytes + 1024 * flagsRead + 16384 * flagsWritten + 262144 * isTerm + 524288 * isSupported

theorem packOpSpecMeta_roundtrip
    (familyId widthBytes flagsRead flagsWritten isTerm isSupported : Nat)
    (h0 : familyId < 32) (h1 : widthBytes < 32) (h2 : flagsRead < 16)
    (h3 : flagsWritten < 16) (h4 : isTerm < 2) (h5 : isSupported < 2) :
    let w := packOpSpecMeta familyId widthBytes flagsRead flagsWritten isTerm isSupported
    w % 32 = familyId ∧
    (w / 32) % 32 = widthBytes ∧
    (w / 1024) % 16 = flagsRead ∧
    (w / 16384) % 16 = flagsWritten ∧
    (w / 262144) % 2 = isTerm ∧
    (w / 524288) % 2 = isSupported := by
  dsimp only [packOpSpecMeta]
  omega

theorem packOpSpecMeta_injective
    (f1 w1 r1 wr1 t1 s1 f2 w2 r2 wr2 t2 s2 : Nat)
    (hf1 : f1 < 32) (hw1 : w1 < 32) (hr1 : r1 < 16) (hwr1 : wr1 < 16) (ht1 : t1 < 2)
    (hf2 : f2 < 32) (hw2 : w2 < 32) (hr2 : r2 < 16) (hwr2 : wr2 < 16) (ht2 : t2 < 2)
    (heq : packOpSpecMeta f1 w1 r1 wr1 t1 s1 = packOpSpecMeta f2 w2 r2 wr2 t2 s2) :
    f1 = f2 ∧ w1 = w2 ∧ r1 = r2 ∧ wr1 = wr2 ∧ t1 = t2 ∧ s1 = s2 := by
  unfold packOpSpecMeta at heq
  omega

-- =========================================================================
-- 6. Direct Binary KBC v1 Wire Bridges & Closed IR Opcode Bijections
--    (`core/kbc_emit.taut`, `core/kir_ir.taut`)
-- =========================================================================

/-- Closed 10-variant KIR type enum mirroring `@ffi.repr(UInt8) pub enum KirTy`. -/
inductive KirTy where
  | void
  | i1
  | i8
  | i16
  | i32
  | i64
  | f32
  | f64
  | ptr
  | v128
  deriving DecidableEq

/-- Canonical KBC v1 wire tag mirroring `KirTy.to_kbc_tag`. -/
def kirTyTag : KirTy → Nat
  | .void => 0
  | .i1   => 1
  | .i8   => 2
  | .i16  => 3
  | .i32  => 4
  | .i64  => 5
  | .f32  => 6
  | .f64  => 7
  | .ptr  => 8
  | .v128 => 9

/-- Checked inverse wire decoder for `KirTy`. -/
def kirTyFromTag : Nat → Option KirTy
  | 0 => some .void
  | 1 => some .i1
  | 2 => some .i8
  | 3 => some .i16
  | 4 => some .i32
  | 5 => some .i64
  | 6 => some .f32
  | 7 => some .f64
  | 8 => some .ptr
  | 9 => some .v128
  | _ => none

/-- Storage byte width mirroring `KirTy.byte_width`. -/
def kirTyByteWidth : KirTy → Nat
  | .void => 0
  | .i1 | .i8 => 1
  | .i16 => 2
  | .i32 | .f32 => 4
  | .i64 | .f64 | .ptr => 8
  | .v128 => 16

/-- Integer-constant admissibility mirroring `emit_kbc_const_int` in `core/kbc_emit.taut`. -/
def kirTyIsIntConst : KirTy → Bool
  | .i1 | .i8 | .i16 | .i32 | .i64 => true
  | .void | .f32 | .f64 | .ptr | .v128 => false

theorem kirTy_tag_roundtrip (t : KirTy) :
    kirTyFromTag (kirTyTag t) = some t := by
  cases t <;> rfl

theorem kirTy_tag_injective (a b : KirTy) (h : kirTyTag a = kirTyTag b) :
    a = b := by
  cases a <;> cases b <;> first | rfl | cases h

theorem kirTy_tag_lt_10 (t : KirTy) :
    kirTyTag t < 10 := by
  cases t <;> decide

theorem kirTy_nonvoid_width_pos (t : KirTy) (hne : t ≠ .void) :
    0 < kirTyByteWidth t ∧ kirTyByteWidth t ≤ 16 := by
  cases t
  · exfalso; exact hne rfl
  · decide
  · decide
  · decide
  · decide
  · decide
  · decide
  · decide
  · decide
  · decide

theorem kirTy_width_valid_set (t : KirTy) (hne : t ≠ .void) :
    kirTyByteWidth t = 1 ∨ kirTyByteWidth t = 2 ∨ kirTyByteWidth t = 4 ∨
    kirTyByteWidth t = 8 ∨ kirTyByteWidth t = 16 := by
  cases t
  · exfalso; exact hne rfl
  · exact Or.inl rfl
  · exact Or.inl rfl
  · exact Or.inr (Or.inl rfl)
  · exact Or.inr (Or.inr (Or.inl rfl))
  · exact Or.inr (Or.inr (Or.inr (Or.inl rfl)))
  · exact Or.inr (Or.inr (Or.inl rfl))
  · exact Or.inr (Or.inr (Or.inr (Or.inl rfl)))
  · exact Or.inr (Or.inr (Or.inr (Or.inl rfl)))
  · exact Or.inr (Or.inr (Or.inr (Or.inr rfl)))

theorem kirTy_const_int_exact (t : KirTy) :
    kirTyIsIntConst t = true ↔
      (t = .i1 ∨ t = .i8 ∨ t = .i16 ∨ t = .i32 ∨ t = .i64) := by
  cases t <;> decide

/-- Closed 17-variant binary operator enum mirroring `@ffi.repr(UInt8) pub enum KirBinOp`. -/
inductive KirBinOp where
  | addWrap | subWrap | mulWrap
  | sdiv | udiv | srem | urem
  | band | bor | bxor
  | shl | lshr | ashr
  | fadd | fsub | fmul | fdiv
  deriving DecidableEq

/-- KBC v1 `(opcodeTag, wrapFlag)` encoding mirroring `kbc_binop_code` in `core/kbc_emit.taut`. -/
def kbcBinOpCode : KirBinOp → Nat × Bool
  | .addWrap => (0, true)
  | .subWrap => (1, true)
  | .mulWrap => (2, true)
  | .sdiv    => (3, false)
  | .udiv    => (4, false)
  | .srem    => (5, false)
  | .urem    => (6, false)
  | .band    => (7, false)
  | .bor     => (8, false)
  | .bxor    => (9, false)
  | .shl     => (10, false)
  | .lshr    => (11, false)
  | .ashr    => (12, false)
  | .fadd    => (13, false)
  | .fsub    => (14, false)
  | .fmul    => (15, false)
  | .fdiv    => (16, false)

theorem kbcBinOp_injective (a b : KirBinOp) (h : kbcBinOpCode a = kbcBinOpCode b) :
    a = b := by
  cases a <;> cases b <;> first | rfl | cases h

theorem kbcBinOp_wrap_iff (op : KirBinOp) :
    (kbcBinOpCode op).2 = true ↔ (op = .addWrap ∨ op = .subWrap ∨ op = .mulWrap) := by
  cases op <;> decide

/-- Closed 10-variant integer comparison predicate mirroring `KirIcmpPred`. -/
inductive KirIcmpPred where
  | eq | ne | slt | sle | sgt | sge | ult | ule | ugt | uge
  deriving DecidableEq

def kbcIcmpPredTag : KirIcmpPred → Nat
  | .eq  => 0
  | .ne  => 1
  | .slt => 2
  | .sle => 3
  | .sgt => 4
  | .sge => 5
  | .ult => 6
  | .ule => 7
  | .ugt => 8
  | .uge => 9

theorem kbcIcmpPred_injective (a b : KirIcmpPred) (h : kbcIcmpPredTag a = kbcIcmpPredTag b) :
    a = b := by
  cases a <;> cases b <;> first | rfl | cases h

/-- Closed 6-variant ordered FP comparison predicate mirroring `KirFcmpPred`. -/
inductive KirFcmpPred where
  | oeq | one | olt | ole | ogt | oge
  deriving DecidableEq

def kbcFcmpPredTag : KirFcmpPred → Nat
  | .oeq => 0
  | .one => 1
  | .olt => 2
  | .ole => 3
  | .ogt => 4
  | .oge => 5

theorem kbcFcmpPred_injective (a b : KirFcmpPred) (h : kbcFcmpPredTag a = kbcFcmpPredTag b) :
    a = b := by
  cases a <;> cases b <;> first | rfl | cases h

/-- Closed 5-variant atomic memory ordering mirroring `KirMemOrder`. -/
inductive KirMemOrder where
  | relaxed | acquire | release | acqRel | seqCst
  deriving DecidableEq

def kbcMemOrderTag : KirMemOrder → Nat
  | .relaxed => 0
  | .acquire => 1
  | .release => 2
  | .acqRel  => 3
  | .seqCst  => 4

theorem kbcMemOrder_injective (a b : KirMemOrder) (h : kbcMemOrderTag a = kbcMemOrderTag b) :
    a = b := by
  cases a <;> cases b <;> first | rfl | cases h

theorem kbcMemOrder_strict_chain (o : KirMemOrder) :
    kbcMemOrderTag .relaxed < kbcMemOrderTag .acquire ∧
    kbcMemOrderTag .acquire < kbcMemOrderTag .release ∧
    kbcMemOrderTag .release < kbcMemOrderTag .acqRel ∧
    kbcMemOrderTag .acqRel < kbcMemOrderTag .seqCst ∧
    kbcMemOrderTag o < 5 := by
  cases o <;> decide

/-- Closed 4-variant atomic RMW operator mirroring `KirAtomicRmwOp`. -/
inductive KirAtomicRmwOp where
  | add | xchg | band | bor
  deriving DecidableEq

def kbcAtomicRmwTag : KirAtomicRmwOp → Nat
  | .add  => 0
  | .xchg => 1
  | .band => 2
  | .bor  => 3

theorem kbcAtomicRmw_injective (a b : KirAtomicRmwOp) (h : kbcAtomicRmwTag a = kbcAtomicRmwTag b) :
    a = b := by
  cases a <;> cases b <;> first | rfl | cases h

/-- Direct Kova native/Wasm target admissibility mirroring `Arch.to_kova_target`. -/
def archSupportsKovaTarget : Arch → Bool
  | .arm64 | .amd64 | .riscv64 | .wasm => true
  | .x86_32 | .arm32 => false

theorem arch_kova_target_iff_64bit (a : Arch) :
    archSupportsKovaTarget a = true ↔ wordBytes a = 8 := by
  cases a <;> decide

-- =========================================================================
-- 7. KBC v1 Function Index Partitioning, Checked VReg/Block Lookup & SSA Allocation
--    (`core/kbc_emit.taut`, `core/kir_builder.taut`)
-- =========================================================================

/-- KBC v1 function index assigned to the `e`-th active extern (`0 ≤ e < nExterns`). -/
def kbcExternIdx (e : Nat) : Nat := e

/-- KBC v1 function index assigned to the `f`-th defined function (`nExterns + f`). -/
def kbcDefIdx (nExterns f : Nat) : Nat := nExterns + f

theorem kbc_fn_idx_extern_in_bounds (nExterns nDefs e : Nat) (he : e < nExterns) :
    kbcExternIdx e < nExterns + nDefs := by
  unfold kbcExternIdx; omega

theorem kbc_fn_idx_def_in_bounds (nExterns nDefs f : Nat) (hf : f < nDefs) :
    nExterns ≤ kbcDefIdx nExterns f ∧ kbcDefIdx nExterns f < nExterns + nDefs := by
  unfold kbcDefIdx; omega

/-- Active extern indices `[0, nExterns)` and defined function indices `[nExterns, nExterns + nDefs)`
    are strictly disjoint: no defined function can ever alias an extern declaration slot. -/
theorem kbc_fn_idx_extern_def_disjoint (nExterns e f : Nat) (he : e < nExterns) :
    kbcExternIdx e ≠ kbcDefIdx nExterns f := by
  unfold kbcExternIdx kbcDefIdx; omega

theorem kbc_fn_idx_def_injective (nExterns f1 f2 : Nat)
    (h : kbcDefIdx nExterns f1 = kbcDefIdx nExterns f2) :
    f1 = f2 := by
  unfold kbcDefIdx at h; omega

/-- Fail-closed table lookup mirroring `map_kbc_vreg` & `map_kbc_bb` in `core/kbc_emit.taut`:
    rejects negative IDs, out-of-bounds indices, and negative (`-1`) unmapped table entries. -/
def mapKbcId (tableLen : Nat) (lookup : Nat → Int) (raw : Int) : Option Nat :=
  if 0 ≤ raw ∧ raw.toNat < tableLen then
    let v := lookup raw.toNat
    if 0 ≤ v then some v.toNat else none
  else
    none

theorem mapKbcId_neg_none (tableLen : Nat) (lookup : Nat → Int) (raw : Int) (hneg : raw < 0) :
    mapKbcId tableLen lookup raw = none := by
  unfold mapKbcId
  split
  · rename_i h; omega
  · rfl

theorem mapKbcId_oob_none (tableLen : Nat) (lookup : Nat → Int) (raw : Int)
    (hge : (tableLen : Int) ≤ raw) :
    mapKbcId tableLen lookup raw = none := by
  unfold mapKbcId
  split
  · rename_i h; omega
  · rfl

theorem mapKbcId_some_in_bounds (tableLen : Nat) (lookup : Nat → Int) (raw : Int) (dst : Nat)
    (h : mapKbcId tableLen lookup raw = some dst) :
    0 ≤ raw ∧ raw.toNat < tableLen ∧ lookup raw.toNat = (dst : Int) := by
  unfold mapKbcId at h
  split at h
  · rename_i hin
    dsimp only at h
    split at h
    · rename_i hpos
      injection h with hdst
      exact ⟨hin.1, hin.2, by omega⟩
    · cases h
  · cases h

/-- Sequential SSA virtual register allocator mirroring `KirFuncBuilder.alloc_val`:
    starts at `next_val = nParams` and returns `nParams + k` on the `k`-th allocation. -/
def allocValSeq (nParams k : Nat) : Nat := nParams + k

theorem allocVal_disjoint_from_params (nParams p k : Nat) (hp : p < nParams) :
    p ≠ allocValSeq nParams k := by
  unfold allocValSeq; omega

theorem allocVal_strict_mono (nParams k1 k2 : Nat) (hlt : k1 < k2) :
    allocValSeq nParams k1 < allocValSeq nParams k2 := by
  unfold allocValSeq; omega

theorem allocVal_injective (nParams k1 k2 : Nat)
    (h : allocValSeq nParams k1 = allocValSeq nParams k2) :
    k1 = k2 := by
  unfold allocValSeq at h; omega

-- =========================================================================
-- 8. Trap-Free Division/Remainder, LL/SC Exclusive Atomics & Bitmask Bijections
--    (`core/kir_builder_math.taut`, `core/exclusive.taut`, `core/ids.taut`, `proofs/p9ir_proofs.taut`)
-- =========================================================================

/-- Guarded unsigned divisor mirroring `KirFuncBuilder.safe_udiv_i64` / `safe_urem_i64`. -/
def safeUdivDenom (b : Nat) : Nat := if b = 0 then 1 else b

def safeUdiv (a b div0Val : Nat) : Nat :=
  if b = 0 then div0Val else a / safeUdivDenom b

def safeUrem (a b div0Val : Nat) : Nat :=
  if b = 0 then div0Val else a % safeUdivDenom b

theorem safeUdivDenom_ne_zero (b : Nat) :
    safeUdivDenom b ≠ 0 := by
  unfold safeUdivDenom; split <;> omega

theorem safeUdiv_zero_returns_fallback (a div0Val : Nat) :
    safeUdiv a 0 div0Val = div0Val := by
  rfl

theorem safeUdiv_nonzero_exact (a b div0Val : Nat) (hb : b ≠ 0) :
    safeUdiv a b div0Val = a / b := by
  unfold safeUdiv safeUdivDenom
  split
  · exfalso; exact hb (by assumption)
  · rfl

theorem safeUrem_zero_returns_fallback (a div0Val : Nat) :
    safeUrem a 0 div0Val = div0Val := by
  rfl

theorem safeUrem_nonzero_lt_denom (a b div0Val : Nat) (hb : b ≠ 0) :
    safeUrem a b div0Val < b := by
  unfold safeUrem safeUdivDenom
  split
  · exfalso; exact hb (by assumption)
  · exact Nat.mod_lt a (by omega)

/-- Signed 64-bit minimum integer (`-2^63`) mirroring `safe_sdiv_i64` / `safe_srem_i64`. -/
def INT64_MIN : Int := -9223372036854775808

/-- Guarded signed divisor mirroring `safe_b` in `KirFuncBuilder.safe_sdiv_i64` / `safe_srem_i64`. -/
def safeSdivDenom (a b : Int) : Int :=
  if b = 0 ∨ (a = INT64_MIN ∧ b = -1) then 1 else b

/-- Guarded signed division model mirroring `KirFuncBuilder.safe_sdiv_i64`. -/
def safeSdiv (a b div0Val ovfVal : Int) : Int :=
  if b = 0 then div0Val
  else if a = INT64_MIN ∧ b = -1 then ovfVal
  else a / safeSdivDenom a b

/-- Every divisor passed to hardware/KIR `sdiv`/`srem` by `safe_sdiv_i64`/`safe_srem_i64`
    is provably non-zero AND never triggers `INT64_MIN / -1` signed overflow traps. -/
theorem safeSdivDenom_trap_free (a b : Int) :
    safeSdivDenom a b ≠ 0 ∧ ¬ (a = INT64_MIN ∧ safeSdivDenom a b = -1) := by
  unfold safeSdivDenom
  split
  · constructor <;> omega
  · rename_i hnot
    constructor
    · intro hz; exact hnot (Or.inl hz)
    · intro hovf; exact hnot (Or.inr hovf)

theorem safeSdiv_zero_fallback (a div0Val ovfVal : Int) :
    safeSdiv a 0 div0Val ovfVal = div0Val := by
  rfl

theorem safeSdiv_ovf_fallback (div0Val ovfVal : Int) :
    safeSdiv INT64_MIN (-1) div0Val ovfVal = ovfVal := by
  unfold safeSdiv INT64_MIN
  split
  · omega
  · split
    · rfl
    · rename_i hnot; exfalso; exact hnot ⟨rfl, rfl⟩

/-- LL/SC Store-Conditional status outcome mirroring `ExclusiveTracker.emit_sc_store`
    (`0` on CAS match `old = exp`, `1` on contention `old ≠ exp`). -/
def scStatus (old exp : Nat) : Nat :=
  if old = exp then 0 else 1

theorem scStatus_zero_iff_eq (old exp : Nat) :
    scStatus old exp = 0 ↔ old = exp := by
  unfold scStatus; split <;> constructor <;> intro h <;> first | assumption | omega | rfl

theorem scStatus_one_iff_ne (old exp : Nat) :
    scStatus old exp = 1 ↔ old ≠ exp := by
  unfold scStatus; split <;> constructor <;> intro h <;> first | assumption | omega | rfl

theorem scStatus_bool_range (old exp : Nat) :
    scStatus old exp = 0 ∨ scStatus old exp = 1 := by
  unfold scStatus; split
  · exact Or.inl rfl
  · exact Or.inr rfl

/-- Arithmetic model of `pack_textflags` (`proofs/p9ir_proofs.taut`:
    `[0] nosplit | [1] rodata | [2] noptr | [3] local_sym | [4] noframe`). -/
def packTextflags (nosplit rodata noptr localSym noframe : Nat) : Nat :=
  nosplit + 2 * rodata + 4 * noptr + 8 * localSym + 16 * noframe

theorem packTextflags_roundtrip
    (nosplit rodata noptr localSym noframe : Nat)
    (h0 : nosplit < 2) (h1 : rodata < 2) (h2 : noptr < 2) (h3 : localSym < 2) (h4 : noframe < 2) :
    let w := packTextflags nosplit rodata noptr localSym noframe
    w % 2 = nosplit ∧
    (w / 2) % 2 = rodata ∧
    (w / 4) % 2 = noptr ∧
    (w / 8) % 2 = localSym ∧
    (w / 16) % 2 = noframe := by
  dsimp only [packTextflags]
  omega

theorem packTextflags_injective
    (a0 b0 c0 d0 e0 a1 b1 c1 d1 e1 : Nat)
    (ha0 : a0 < 2) (hb0 : b0 < 2) (hc0 : c0 < 2) (hd0 : d0 < 2)
    (ha1 : a1 < 2) (hb1 : b1 < 2) (hc1 : c1 < 2) (hd1 : d1 < 2)
    (heq : packTextflags a0 b0 c0 d0 e0 = packTextflags a1 b1 c1 d1 e1) :
    a0 = a1 ∧ b0 = b1 ∧ c0 = c1 ∧ d0 = d1 ∧ e0 = e1 := by
  unfold packTextflags at heq
  omega

-- =========================================================================
-- 9. `DATA`/`GLOBL` Buffer Bounds & Little-Endian Byte-Packing Round-Trips
--    (`core/abi.taut`, `proofs/p9ir_proofs.taut`)
-- =========================================================================

/-- Maximum static `DATA` blob byte capacity mirroring `MAX_DATA_SIZE` / `P9_MAX_DATA_BLOB`. -/
def MAX_DATA_BLOB : Nat := 1048576

/-- Proves `DATA` byte write index `offset + byteI` stays strictly inside `[0, blobLen)`
    whenever `offset ≤ blobLen - width` and `byteI < width` (`proofs/p9ir_proofs.taut`). -/
theorem data_byte_index_safe (offset width byteI blobLen : Nat)
    (hbi : byteI < width)
    (hfit : offset + width ≤ blobLen) :
    offset + byteI < blobLen := by
  omega

theorem data_total_size_covers_entry (declSize offset width : Nat)
    (hpos : 0 < width) :
    offset + width ≤ max declSize (offset + width) ∧ 0 < max declSize (offset + width) := by
  have h1 : offset + width ≤ max declSize (offset + width) := Nat.le_max_right declSize (offset + width)
  omega

/-- Extract the `k`-th little-endian byte (`(v >> (8*k)) & 0xFF`) mirroring `AsmFile.assemble_data_blobs`. -/
def leByte (v k : Nat) : Nat := (v / 256 ^ k) % 256

theorem leByte_lt_256 (v k : Nat) :
    leByte v k < 256 :=
  Nat.mod_lt (v / 256 ^ k) (by decide)

theorem lePack2_roundtrip (v : Nat) :
    leByte v 0 + 256 * leByte v 1 = v % 65536 := by
  unfold leByte
  change (v / 1) % 256 + 256 * ((v / 256) % 256) = v % 65536
  rw [Nat.div_one]
  omega

theorem leByte_div_shift (v : Nat) (k s : Nat) :
    leByte (v / 256 ^ s) k = leByte v (s + k) := by
  unfold leByte
  rw [Nat.div_div_eq_div_mul, ← Nat.pow_add]

theorem lePack4_roundtrip (v : Nat) :
    leByte v 0 + 256 * leByte v 1 + 65536 * leByte v 2 + 16777216 * leByte v 3 =
      v % 4294967296 := by
  have hlo := lePack2_roundtrip v
  have hhi := lePack2_roundtrip (v / 65536)
  have hb2 : leByte (v / 65536) 0 = leByte v 2 := leByte_div_shift v 0 2
  have hb3 : leByte (v / 65536) 1 = leByte v 3 := leByte_div_shift v 1 2
  have hcomb : v % 65536 + 65536 * ((v / 65536) % 65536) = v % 4294967296 := by omega
  omega

theorem lePack8_roundtrip (v : Nat) :
    leByte v 0 + 256 * leByte v 1 + 65536 * leByte v 2 + 16777216 * leByte v 3 +
    4294967296 * leByte v 4 + 1099511627776 * leByte v 5 +
    281474976710656 * leByte v 6 + 72057594037927936 * leByte v 7 =
      v % 18446744073709551616 := by
  have hlo := lePack4_roundtrip v
  have hhi := lePack4_roundtrip (v / 4294967296)
  have hb4 : leByte (v / 4294967296) 0 = leByte v 4 := leByte_div_shift v 0 4
  have hb5 : leByte (v / 4294967296) 1 = leByte v 5 := leByte_div_shift v 1 4
  have hb6 : leByte (v / 4294967296) 2 = leByte v 6 := leByte_div_shift v 2 4
  have hb7 : leByte (v / 4294967296) 3 = leByte v 7 := leByte_div_shift v 3 4
  have hcomb : v % 4294967296 + 4294967296 * ((v / 4294967296) % 4294967296) =
      v % 18446744073709551616 := by omega
  omega

-- =========================================================================
-- 10. Plan 9 Operand Width, Zero/Sign-Extension & Sub-Register Semantics
--     (`amd64`, `arm64`, `riscv64`, `386`, `arm32`)
-- =========================================================================

/-- Zero-extension of low 8 bits (`MOVBU` / `MOVBQZX` / `LBU`). -/
def zext8 (v : Nat) : Nat := v % 256

/-- Zero-extension of low 16 bits (`MOVHU` / `MOVWQZX` / `LHU`). -/
def zext16 (v : Nat) : Nat := v % 65536

/-- Zero-extension of low 32 bits (`MOVWU` / `MOVLQZX` / AMD64 32-bit GPR write). -/
def zext32 (v : Nat) : Nat := v % 4294967296

/-- Two's-complement sign-extension from 8 bits to signed integer (`MOVB` / `MOVBQSX` / `LB`). -/
def sext8 (v : Nat) : Int :=
  let m := v % 256
  if m < 128 then (m : Int) else (m : Int) - 256

/-- Two's-complement sign-extension from 16 bits to signed integer (`MOVH` / `MOVWQSX` / `LH`). -/
def sext16 (v : Nat) : Int :=
  let m := v % 65536
  if m < 32768 then (m : Int) else (m : Int) - 65536

/-- Two's-complement sign-extension from 32 bits to signed integer (`MOVW` / `MOVLQSX` / RV64 `W`-ops). -/
def sext32 (v : Nat) : Int :=
  let m := v % 4294967296
  if m < 2147483648 then (m : Int) else (m : Int) - 4294967296

/-- AMD64 architectural 64-bit GPR write semantics (`MOVQ`/`MOVL`/`MOVW`/`MOVB` low-8 & high-8 `AH..BH`):
    - 8-byte write replaces all 64 bits;
    - 4-byte write zero-extends bits `[0..31]` and clears bits `[32..63]`;
    - 2-byte write preserves upper 48 bits `[16..63]`;
    - 1-byte low write (`AL..R15B`) preserves upper 56 bits `[8..63]`;
    - 1-byte high write (`AH..BH`) preserves low 8 bits `[0..7]` and upper 48 bits `[16..63]`. -/
def amd64SubregWrite64 (oldVal newVal widthBytes : Nat) (isHigh8 : Bool) : Nat :=
  match widthBytes with
  | 8 => newVal % 18446744073709551616
  | 4 => newVal % 4294967296
  | 2 => (oldVal / 65536) * 65536 + newVal % 65536
  | 1 =>
    match isHigh8 with
    | true  => (oldVal / 65536) * 65536 + (newVal % 256) * 256 + oldVal % 256
    | false => (oldVal / 256) * 256 + newVal % 256
  | _ => oldVal

/-- ARM64 architectural GPR write: register 31 (`ZR`) discards writes and always reads `0`. -/
def arm64WriteGpr (regId newVal : Nat) : Nat :=
  if regId = 31 then 0 else newVal % 18446744073709551616

/-- RISC-V 64 architectural GPR write: register 0 (`ZERO`/`X0`) discards writes and always reads `0`. -/
def rv64WriteGpr (regId newVal : Nat) : Nat :=
  if regId = 0 then 0 else newVal % 18446744073709551616

/-- RISC-V 64 32-bit word operation (`ADDW`/`SUBW`/`SLLW`/`ADDIW`) sign-extends low 32 bits to 64 bits. -/
def rv64WordSignExt (v : Nat) : Int := sext32 v

theorem zext8_bounds (v : Nat) : zext8 v < 256 := by
  unfold zext8; omega

theorem zext16_bounds (v : Nat) : zext16 v < 65536 := by
  unfold zext16; omega

theorem zext32_bounds (v : Nat) : zext32 v < 4294967296 := by
  unfold zext32; omega

theorem zext8_idempotent (v : Nat) : zext8 (zext8 v) = zext8 v := by
  unfold zext8; omega

theorem zext16_idempotent (v : Nat) : zext16 (zext16 v) = zext16 v := by
  unfold zext16; omega

theorem zext32_idempotent (v : Nat) : zext32 (zext32 v) = zext32 v := by
  unfold zext32; omega

theorem zext8_then_zext16 (v : Nat) : zext16 (zext8 v) = zext8 v := by
  unfold zext8 zext16; omega

theorem zext16_then_zext32 (v : Nat) : zext32 (zext16 v) = zext16 v := by
  unfold zext16 zext32; omega

theorem zext8_then_zext32 (v : Nat) : zext32 (zext8 v) = zext8 v := by
  unfold zext8 zext32; omega

theorem sext8_bounds (v : Nat) : -128 ≤ sext8 v ∧ sext8 v ≤ 127 := by
  unfold sext8; dsimp only; split <;> omega

theorem sext16_bounds (v : Nat) : -32768 ≤ sext16 v ∧ sext16 v ≤ 32767 := by
  unfold sext16; dsimp only; split <;> omega

theorem sext32_bounds (v : Nat) : -2147483648 ≤ sext32 v ∧ sext32 v ≤ 2147483647 := by
  unfold sext32; dsimp only; split <;> omega

theorem sext8_nonneg_eq_zext8 (v : Nat) (h : v % 256 < 128) :
    sext8 v = (zext8 v : Int) := by
  unfold sext8 zext8; dsimp only; split
  · rfl
  · omega

theorem sext16_nonneg_eq_zext16 (v : Nat) (h : v % 65536 < 32768) :
    sext16 v = (zext16 v : Int) := by
  unfold sext16 zext16; dsimp only; split
  · rfl
  · omega

theorem sext32_nonneg_eq_zext32 (v : Nat) (h : v % 4294967296 < 2147483648) :
    sext32 v = (zext32 v : Int) := by
  unfold sext32 zext32; dsimp only; split
  · rfl
  · omega

theorem sext32_neg_iff_signbit (v : Nat) :
    sext32 v < 0 ↔ 2147483648 ≤ v % 4294967296 := by
  unfold sext32; dsimp only; split <;> constructor <;> intro h <;> omega

theorem amd64_write32_clears_upper32 (oldVal newVal : Nat) :
    amd64SubregWrite64 oldVal newVal 4 false / 4294967296 = 0 := by
  change (newVal % 4294967296) / 4294967296 = 0; omega

theorem amd64_write32_indep_of_old (o1 o2 newVal : Nat) :
    amd64SubregWrite64 o1 newVal 4 false = amd64SubregWrite64 o2 newVal 4 false := by
  rfl

theorem amd64_write16_preserves_upper48 (oldVal newVal : Nat) :
    amd64SubregWrite64 oldVal newVal 2 false / 65536 = oldVal / 65536 ∧
    amd64SubregWrite64 oldVal newVal 2 false % 65536 = newVal % 65536 := by
  change ((oldVal / 65536) * 65536 + newVal % 65536) / 65536 = oldVal / 65536 ∧
         ((oldVal / 65536) * 65536 + newVal % 65536) % 65536 = newVal % 65536
  omega

theorem amd64_write8_low_preserves_upper56 (oldVal newVal : Nat) :
    amd64SubregWrite64 oldVal newVal 1 false / 256 = oldVal / 256 ∧
    amd64SubregWrite64 oldVal newVal 1 false % 256 = newVal % 256 := by
  change ((oldVal / 256) * 256 + newVal % 256) / 256 = oldVal / 256 ∧
         ((oldVal / 256) * 256 + newVal % 256) % 256 = newVal % 256
  omega

theorem amd64_write8_high_preserves_low8_and_upper48 (oldVal newVal : Nat) :
    let w := amd64SubregWrite64 oldVal newVal 1 true
    w % 256 = oldVal % 256 ∧
    (w / 256) % 256 = newVal % 256 ∧
    w / 65536 = oldVal / 65536 := by
  change ((oldVal / 65536) * 65536 + (newVal % 256) * 256 + oldVal % 256) % 256 = oldVal % 256 ∧
         (((oldVal / 65536) * 65536 + (newVal % 256) * 256 + oldVal % 256) / 256) % 256 = newVal % 256 ∧
         ((oldVal / 65536) * 65536 + (newVal % 256) * 256 + oldVal % 256) / 65536 = oldVal / 65536
  omega

theorem arm64_zr_write_discarded (newVal : Nat) :
    arm64WriteGpr 31 newVal = 0 := by
  rfl

theorem rv64_x0_write_discarded (newVal : Nat) :
    rv64WriteGpr 0 newVal = 0 := by
  rfl

theorem rv64_word_op_in_i32_range (v : Nat) :
    -2147483648 ≤ rv64WordSignExt v ∧ rv64WordSignExt v ≤ 2147483647 :=
  sext32_bounds v

-- =========================================================================
-- 11. Multi-Arch Memory Addressing, Alignment & ARM64 Pre/Post-Index + Pair Ops
--     (`core/mod_asm_adapter.taut`, `core/ast.taut`, `arch/*/lower_*.taut`)
-- =========================================================================

/-- Scale factor decoded from 2-bit shift count `sh & 3` mirroring `adapt_operand` (`core/mod_asm_adapter.taut`). -/
def scaleFromShift (sh : Nat) : Nat :=
  match sh % 4 with
  | 0 => 1
  | 1 => 2
  | 2 => 4
  | _ => 8

/-- Inverse shift-count decoder for legal SIB/index scales `{1, 2, 4, 8}`. -/
def shiftFromScale : Nat → Option Nat
  | 1 => some 0
  | 2 => some 1
  | 4 => some 2
  | 8 => some 3
  | _ => none

/-- Scale clamp mirroring `adapt_operand` (`core/mod_asm_adapter.taut`) guaranteeing `scale ≥ 1`. -/
def adaptOperandScaleClamp (rawScale : Int) : Int :=
  if 1 ≤ rawScale then rawScale else 1

/-- Effective memory address `base + index * scale + disp` (`amd64` SIB, `arm64` reg+reg, `386`). -/
def effAddr (base index scale disp : Int) : Int :=
  base + index * scale + disp

/-- Non-negative effective memory address for natural-alignment proofs. -/
def effAddrNat (base index scale disp : Nat) : Nat :=
  base + index * scale + disp

/-- ARM64 pre-indexed load/store (`MOVD.W imm(Rn), Rt`): returns `(effAddr, newBase)`. -/
def arm64PreIndex (base imm : Int) : Int × Int :=
  (base + imm, base + imm)

/-- ARM64 post-indexed load/store (`MOVD.P imm(Rn), Rt`): returns `(effAddr, newBase)`. -/
def arm64PostIndex (base imm : Int) : Int × Int :=
  (base, base + imm)

theorem scaleFromShift_eq_pow2 (sh : Nat) :
    scaleFromShift sh = 2 ^ (sh % 4) := by
  unfold scaleFromShift
  have hlt : sh % 4 < 4 := Nat.mod_lt sh (by decide)
  match h : sh % 4 with
  | 0 => rfl
  | 1 => rfl
  | 2 => rfl
  | 3 => rfl
  | n + 4 => omega

theorem scaleFromShift_valid (sh : Nat) :
    scaleFromShift sh = 1 ∨ scaleFromShift sh = 2 ∨
    scaleFromShift sh = 4 ∨ scaleFromShift sh = 8 := by
  unfold scaleFromShift
  have hlt : sh % 4 < 4 := Nat.mod_lt sh (by decide)
  match h : sh % 4 with
  | 0 => exact Or.inl rfl
  | 1 => exact Or.inr (Or.inl rfl)
  | 2 => exact Or.inr (Or.inr (Or.inl rfl))
  | 3 => exact Or.inr (Or.inr (Or.inr rfl))
  | n + 4 => omega

theorem scaleFromShift_pos_le8 (sh : Nat) :
    1 ≤ scaleFromShift sh ∧ scaleFromShift sh ≤ 8 := by
  have h := scaleFromShift_valid sh
  rcases h with h1 | h2 | h4 | h8 <;> omega

theorem scale_shift_roundtrip (sh : Nat) (h : sh < 4) :
    shiftFromScale (scaleFromShift sh) = some sh := by
  match sh with
  | 0 => rfl
  | 1 => rfl
  | 2 => rfl
  | 3 => rfl
  | n + 4 => omega

theorem shift_scale_roundtrip (s sh : Nat) (h : shiftFromScale s = some sh) :
    scaleFromShift sh = s := by
  unfold shiftFromScale at h
  match s with
  | 1 => injection h with hsh; subst hsh; rfl
  | 2 => injection h with hsh; subst hsh; rfl
  | 4 => injection h with hsh; subst hsh; rfl
  | 8 => injection h with hsh; subst hsh; rfl
  | 0 | 3 | 5 | 6 | 7 | _ + 9 => cases h

theorem adaptOperandScaleClamp_ge_one (rawScale : Int) :
    1 ≤ adaptOperandScaleClamp rawScale := by
  unfold adaptOperandScaleClamp; split <;> omega

theorem effAddr_zero_index (base scale disp : Int) :
    effAddr base 0 scale disp = base + disp := by
  unfold effAddr; omega

theorem effAddr_disp_additive (base idx scale d1 d2 : Int) :
    effAddr base idx scale (d1 + d2) = effAddr base idx scale d1 + d2 := by
  unfold effAddr; omega

theorem effAddr_index_step (base idx scale disp : Int) :
    effAddr base (idx + 1) scale disp = effAddr base idx scale disp + scale := by
  unfold effAddr
  have hmul : (idx + 1) * scale = idx * scale + scale := by
    rw [Int.add_mul, Int.one_mul]
  omega

theorem effAddr_strict_mono_index (base i1 i2 scale disp : Int)
    (hs : 0 < scale) (hlt : i1 < i2) :
    effAddr base i1 scale disp < effAddr base i2 scale disp := by
  unfold effAddr
  have hdiff : 0 < (i2 - i1) * scale := Int.mul_pos (by omega) hs
  have hexp : (i2 - i1) * scale = i2 * scale - i1 * scale := Int.sub_mul i2 i1 scale
  omega

theorem effAddr_stride_disjoint (base i1 i2 scale disp elemWidth : Int)
    (hw : 0 < elemWidth) (hle : elemWidth ≤ scale) (hne : i1 ≠ i2) :
    effAddr base i1 scale disp + elemWidth ≤ effAddr base i2 scale disp ∨
    effAddr base i2 scale disp + elemWidth ≤ effAddr base i1 scale disp := by
  unfold effAddr
  by_cases hlt : i1 < i2
  · left
    have hge : 1 ≤ i2 - i1 := by omega
    have hmul : 1 * scale ≤ (i2 - i1) * scale := Int.mul_le_mul_of_nonneg_right hge (by omega)
    have hexp : (i2 - i1) * scale = i2 * scale - i1 * scale := Int.sub_mul i2 i1 scale
    omega
  · right
    have hge : 1 ≤ i1 - i2 := by omega
    have hmul : 1 * scale ≤ (i1 - i2) * scale := Int.mul_le_mul_of_nonneg_right hge (by omega)
    have hexp : (i1 - i2) * scale = i1 * scale - i2 * scale := Int.sub_mul i1 i2 scale
    omega

theorem effAddrNat_preserves_alignment (base idx scale disp align : Nat)
    (hb : base % align = 0)
    (hs : scale % align = 0)
    (hd : disp % align = 0) :
    effAddrNat base idx scale disp % align = 0 := by
  unfold effAddrNat
  have hmul : (idx * scale) % align = 0 := by
    rw [Nat.mul_mod, hs]
    change (idx % align * 0) % align = 0
    rw [Nat.mul_zero]
    exact Nat.zero_mod align
  have h1 : (base + idx * scale) % align = 0 := by
    rw [Nat.add_mod, hb, hmul]
    exact Nat.zero_mod align
  rw [Nat.add_mod, h1, hd]
  exact Nat.zero_mod align

theorem arm64_preIndex_addr_eq_newBase (base imm : Int) :
    (arm64PreIndex base imm).1 = (arm64PreIndex base imm).2 := by
  rfl

theorem arm64_postIndex_addr_eq_oldBase (base imm : Int) :
    (arm64PostIndex base imm).1 = base := by
  rfl

theorem arm64_pre_post_same_final_base (base imm : Int) :
    (arm64PreIndex base imm).2 = (arm64PostIndex base imm).2 := by
  rfl

theorem arm64_postIndex_roundtrip_undo (base imm : Int) :
    (arm64PostIndex (arm64PostIndex base imm).2 (-imm)).2 = base := by
  dsimp only [arm64PostIndex]; omega

theorem arm64_ldp_stp_pair_disjoint (base disp elemWidth : Int) (hw : 0 < elemWidth) :
    (base + disp) + elemWidth ≤ base + disp + elemWidth ∧
    base + disp < base + disp + elemWidth := by
  omega

theorem arm64_ldp_stp_pair_aligned (addr elemWidth : Nat)
    (h : addr % elemWidth = 0) :
    (addr + elemWidth) % elemWidth = 0 := by
  rw [Nat.add_mod, h, Nat.mod_self]
  exact Nat.zero_mod elemWidth

theorem arm64_ldp_stp_total_span (base disp elemWidth : Int) :
    (base + disp + elemWidth + elemWidth) - (base + disp) = 2 * elemWidth := by
  omega

theorem mem_access_within_region_no_overrun (base addr width regionLen byteI : Nat)
    (hlo : base ≤ addr)
    (hhi : addr + width ≤ base + regionLen)
    (hbi : byteI < width) :
    base ≤ addr + byteI ∧ addr + byteI < base + regionLen := by
  omega

-- =========================================================================
-- 12. Condition-Code Flags (`NZCV`/`EFLAGS`), 14-Condition Complement Involution
--     & IEEE-754 Unordered NaN Semantics (`core/ids.taut`, `arch/arm64/lower_arm64_flags.taut`)
-- =========================================================================

/-- 4-bit condition-flag mask packing mirroring `CondFlagMask` (`core/ids.taut`: `N|Z|C|V`). -/
def condFlagMaskPack (n z c v : Nat) : Nat :=
  n + 2 * z + 4 * c + 8 * v

theorem condFlagMask_lt_16 (n z c v : Nat)
    (hn : n < 2) (hz : z < 2) (hc : c < 2) (hv : v < 2) :
    condFlagMaskPack n z c v < 16 := by
  unfold condFlagMaskPack; omega

theorem condFlagMask_roundtrip (n z c v : Nat)
    (hn : n < 2) (hz : z < 2) (hc : c < 2) (hv : v < 2) :
    let m := condFlagMaskPack n z c v
    m % 2 = n ∧ (m / 2) % 2 = z ∧ (m / 4) % 2 = c ∧ (m / 8) % 2 = v := by
  dsimp only [condFlagMaskPack]; omega

theorem condFlagMask_injective (n0 z0 c0 v0 n1 z1 c1 v1 : Nat)
    (hn0 : n0 < 2) (hz0 : z0 < 2) (hc0 : c0 < 2)
    (hn1 : n1 < 2) (hz1 : z1 < 2) (hc1 : c1 < 2)
    (heq : condFlagMaskPack n0 z0 c0 v0 = condFlagMaskPack n1 z1 c1 v1) :
    n0 = n1 ∧ z0 = z1 ∧ c0 = c1 ∧ v0 = v1 := by
  unfold condFlagMaskPack at heq; omega

/-- Architectural 4-flag state `(N, Z, C, V)` shared by ARM64 `NZCV` and AMD64 `SF/ZF/CF/OF`. -/
structure CondFlags where
  n : Bool
  z : Bool
  c : Bool
  v : Bool
  deriving DecidableEq

/-- All 14 standard architectural branch condition codes (`EQ/NE`, `CS/CC`, `MI/PL`, `VS/VC`, `HI/LS`, `GE/LT`, `GT/LE`). -/
inductive CondCode where
  | eq | ne | cs | cc | mi | pl | vs | vc | hi | ls | ge | lt | gt | le
  deriving DecidableEq

/-- Exact architectural condition-code inversion (flipping LSB of ARM64/AMD64 condition nibble). -/
def invertCond : CondCode → CondCode
  | .eq => .ne | .ne => .eq
  | .cs => .cc | .cc => .cs
  | .mi => .pl | .pl => .mi
  | .vs => .vc | .vc => .vs
  | .hi => .ls | .ls => .hi
  | .ge => .lt | .lt => .ge
  | .gt => .le | .le => .gt

/-- Exact ARM64 `NZCV` condition evaluation mirroring `arch/arm64/lower_arm64_flags.taut`. -/
def evalCond (cond : CondCode) (f : CondFlags) : Bool :=
  match cond with
  | .eq => f.z
  | .ne => !f.z
  | .cs => f.c
  | .cc => !f.c
  | .mi => f.n
  | .pl => !f.n
  | .vs => f.v
  | .vc => !f.v
  | .hi => f.c && !f.z
  | .ls => !f.c || f.z
  | .ge => f.n == f.v
  | .lt => f.n != f.v
  | .gt => !f.z && (f.n == f.v)
  | .le => f.z || (f.n != f.v)

/-- ARM64 `SUBS`/`CMP` carry flag (`C = 1` iff `a ≥ b`, i.e., no unsigned borrow). -/
def arm64SubCarry (a b : Nat) : Bool := decide (b ≤ a)

/-- AMD64 `SUB`/`CMP` borrow/carry flag (`CF = 1` iff `a < b`, i.e., unsigned borrow). -/
def amd64SubBorrow (a b : Nat) : Bool := decide (a < b)

/-- ARM64 `FCMP`/`FCMPS`/`FCMPD` IEEE-754 `NZCV` result table mirroring `arch/arm64/lower_arm64_flags.taut`:
    - Unordered (either operand NaN): `N=0, Z=0, C=1, V=1` (`0011`)
    - Equal (`a == b`): `N=0, Z=1, C=1, V=0` (`0110`)
    - Less (`a < b`): `N=1, Z=0, C=0, V=0` (`1000`)
    - Greater (`a > b`): `N=0, Z=0, C=1, V=0` (`0010`) -/
inductive FcmpRel where
  | unordered
  | equal
  | less
  | greater
  deriving DecidableEq

def arm64FcmpFlags : FcmpRel → CondFlags
  | .unordered => ⟨false, false, true, true⟩
  | .equal     => ⟨false, true, true, false⟩
  | .less      => ⟨true, false, false, false⟩
  | .greater   => ⟨false, false, true, false⟩

theorem invertCond_involutive (c : CondCode) :
    invertCond (invertCond c) = c := by
  cases c <;> rfl

theorem invertCond_ne_self (c : CondCode) :
    invertCond c ≠ c := by
  cases c <;> intro h <;> cases h

theorem evalCond_invert_exact (c : CondCode) (f : CondFlags) :
    evalCond (invertCond c) f = !(evalCond c f) := by
  cases f with
  | mk n z cflag v =>
    cases c <;> cases n <;> cases z <;> cases cflag <;> cases v <;> rfl

theorem evalCond_eq_iff (f : CondFlags) :
    evalCond .eq f = true ↔ f.z = true := by
  exact Iff.rfl

theorem evalCond_ne_iff (f : CondFlags) :
    evalCond .ne f = true ↔ f.z = false := by
  cases f with
  | mk n z c v => cases z <;> constructor <;> intro h <;> first | rfl | cases h

theorem evalCond_hi_implies_cs_and_ne (f : CondFlags) (h : evalCond .hi f = true) :
    evalCond .cs f = true ∧ evalCond .ne f = true := by
  cases f with
  | mk n z c v => cases c <;> cases z <;> first | exact ⟨rfl, rfl⟩ | cases h

theorem evalCond_gt_implies_ge_and_ne (f : CondFlags) (h : evalCond .gt f = true) :
    evalCond .ge f = true ∧ evalCond .ne f = true := by
  cases f with
  | mk n z c v => cases n <;> cases z <;> cases v <;> first | exact ⟨rfl, rfl⟩ | cases h

theorem evalCond_lt_ge_exclusive (f : CondFlags) :
    ¬ (evalCond .lt f = true ∧ evalCond .ge f = true) := by
  cases f with
  | mk n z c v => cases n <;> cases z <;> cases c <;> cases v <;> decide

theorem evalCond_lt_ge_exhaustive (f : CondFlags) :
    evalCond .lt f = true ∨ evalCond .ge f = true := by
  cases f with
  | mk n z c v => cases n <;> cases v <;> first | exact Or.inl rfl | exact Or.inr rfl

theorem evalCond_hi_ls_partition (f : CondFlags) :
    (evalCond .hi f = true ∨ evalCond .ls f = true) ∧
    ¬ (evalCond .hi f = true ∧ evalCond .ls f = true) := by
  cases f with
  | mk n z c v =>
    cases n <;> cases z <;> cases c <;> cases v <;> decide

theorem evalCond_gt_le_partition (f : CondFlags) :
    (evalCond .gt f = true ∨ evalCond .le f = true) ∧
    ¬ (evalCond .gt f = true ∧ evalCond .le f = true) := by
  cases f with
  | mk n z c v =>
    cases n <;> cases z <;> cases c <;> cases v <;> decide

theorem arm64_amd64_carry_borrow_duality (a b : Nat) :
    arm64SubCarry a b = !(amd64SubBorrow a b) := by
  unfold arm64SubCarry amd64SubBorrow
  by_cases h : b ≤ a
  · have hlt : ¬ (a < b) := by omega
    rw [decide_eq_true h, decide_eq_false hlt]; rfl
  · have hlt : a < b := by omega
    rw [decide_eq_false h, decide_eq_true hlt]; rfl

theorem arm64_sub_ge_iff_carry_set (a b : Nat) :
    b ≤ a ↔ arm64SubCarry a b = true := by
  unfold arm64SubCarry
  constructor
  · intro h; exact decide_eq_true h
  · intro h; exact of_decide_eq_true h

theorem amd64_sub_lt_iff_borrow_set (a b : Nat) :
    a < b ↔ amd64SubBorrow a b = true := by
  unfold amd64SubBorrow
  constructor
  · intro h; exact decide_eq_true h
  · intro h; exact of_decide_eq_true h

theorem arm64_fcmp_nan_sets_v_and_c :
    evalCond .vs (arm64FcmpFlags .unordered) = true ∧
    evalCond .cs (arm64FcmpFlags .unordered) = true := by
  exact ⟨rfl, rfl⟩

theorem arm64_fcmp_nan_not_eq_and_ne :
    evalCond .eq (arm64FcmpFlags .unordered) = false ∧
    evalCond .ne (arm64FcmpFlags .unordered) = true := by
  exact ⟨rfl, rfl⟩

theorem arm64_fcmp_nan_lt_false_and_gt_false :
    evalCond .gt (arm64FcmpFlags .unordered) = false ∧
    evalCond .mi (arm64FcmpFlags .unordered) = false ∧
    evalCond .ls (arm64FcmpFlags .unordered) = false := by
  exact ⟨rfl, rfl, rfl⟩

theorem arm64_fcmp_nan_ge_false_and_le_true :
    evalCond .ge (arm64FcmpFlags .unordered) = false ∧
    evalCond .lt (arm64FcmpFlags .unordered) = true ∧
    evalCond .le (arm64FcmpFlags .unordered) = true := by
  exact ⟨rfl, rfl, rfl⟩

theorem arm64_fcmp_eq_sets_eq_ge_le :
    evalCond .eq (arm64FcmpFlags .equal) = true ∧
    evalCond .ge (arm64FcmpFlags .equal) = true ∧
    evalCond .le (arm64FcmpFlags .equal) = true ∧
    evalCond .vc (arm64FcmpFlags .equal) = true := by
  exact ⟨rfl, rfl, rfl, rfl⟩

theorem arm64_fcmp_lt_sets_lt_le_mi :
    evalCond .lt (arm64FcmpFlags .less) = true ∧
    evalCond .le (arm64FcmpFlags .less) = true ∧
    evalCond .mi (arm64FcmpFlags .less) = true ∧
    evalCond .vc (arm64FcmpFlags .less) = true := by
  exact ⟨rfl, rfl, rfl, rfl⟩

theorem arm64_fcmp_gt_sets_gt_ge_hi :
    evalCond .gt (arm64FcmpFlags .greater) = true ∧
    evalCond .ge (arm64FcmpFlags .greater) = true ∧
    evalCond .hi (arm64FcmpFlags .greater) = true ∧
    evalCond .vc (arm64FcmpFlags .greater) = true := by
  exact ⟨rfl, rfl, rfl, rfl⟩

-- =========================================================================
-- 13. Stack-Frame, Callee-Saved ABI Register Preservation & Slot-Sort Soundness
--     (`core/abi.taut`, `core/kir_builder.taut`)
-- =========================================================================

/-- Register-file state update for callee-saved prologue save & epilogue restore. -/
def restoreRegList (orig curr : Nat → Nat) : List Nat → (Nat → Nat)
  | []      => curr
  | r :: rs => fun k => if k = r then orig r else restoreRegList orig curr rs k

/-- Ordered insertion mirroring `sort_slots_by_offset` (`core/abi.taut`). -/
def insertSorted (x : Nat) : List Nat → List Nat
  | []      => [x]
  | y :: ys => if x ≤ y then x :: y :: ys else y :: insertSorted x ys

/-- Insertion sort mirroring `sort_slots_by_offset` (`core/abi.taut`). -/
def insertionSort : List Nat → List Nat
  | []      => []
  | x :: xs => insertSorted x (insertionSort xs)

/-- Sortedness predicate for ascending ABI0 FP slot offsets. -/
def isSorted : List Nat → Bool
  | []           => true
  | [_]          => true
  | x :: y :: ys => decide (x ≤ y) && isSorted (y :: ys)

/-- Exact occurrence count of key `k` in a list (multiset/permutation invariant). -/
def countOcc (k : Nat) : List Nat → Nat
  | []      => 0
  | x :: xs => (if x = k then 1 else 0) + countOcc k xs

theorem abi_prologue_epilogue_sp_roundtrip (a : Arch) (sp frameBytes : Nat)
    (hle : alignUp frameBytes (stackAlignBytes a) ≤ sp) :
    (sp - alignUp frameBytes (stackAlignBytes a)) + alignUp frameBytes (stackAlignBytes a) = sp := by
  omega

theorem abi_prologue_preserves_alignment (a : Arch) (sp frameBytes : Nat)
    (hsp : sp % stackAlignBytes a = 0)
    (hle : alignUp frameBytes (stackAlignBytes a) ≤ sp) :
    (sp - alignUp frameBytes (stackAlignBytes a)) % stackAlignBytes a = 0 :=
  abi_call_preserves_stack_align a sp frameBytes hsp hle

theorem abi_callee_saved_never_arg_reg (a : Arch) (i r : Nat)
    (h : abiInternalReg a i = some r) :
    isCalleeSavedGpr a r = false :=
  (arch_abi_reg_caller_saved a i r h).2

theorem abi_callee_saved_never_ret_reg (a : Arch) :
    isCalleeSavedGpr a (retRegId a) = false := by
  cases a <;> decide

theorem abi_amd64_bp_and_r12_r15_callee_saved (r : Nat)
    (h : r = 5 ∨ (12 ≤ r ∧ r ≤ 15)) :
    isCalleeSavedGpr .amd64 r = true := by
  unfold isCalleeSavedGpr; exact decide_eq_true h

theorem abi_arm64_x19_x28_callee_saved (r : Nat) (h : 19 ≤ r ∧ r ≤ 28) :
    isCalleeSavedGpr .arm64 r = true := by
  unfold isCalleeSavedGpr; exact decide_eq_true h

theorem abi_riscv64_s0_s1_s10_s11_callee_saved (r : Nat)
    (h : r = 8 ∨ r = 9 ∨ r = 26 ∨ r = 27) :
    isCalleeSavedGpr .riscv64 r = true := by
  unfold isCalleeSavedGpr; exact decide_eq_true h

theorem abi_x86_32_only_bp_callee_saved (r : Nat) :
    isCalleeSavedGpr .x86_32 r = true ↔ r = 5 := by
  unfold isCalleeSavedGpr
  constructor
  · intro h; exact of_decide_eq_true h
  · intro h; exact decide_eq_true h

theorem abi_arm32_r4_r11_callee_saved (r : Nat) (h : 4 ≤ r ∧ r ≤ 11) :
    isCalleeSavedGpr .arm32 r = true := by
  unfold isCalleeSavedGpr; exact decide_eq_true h

theorem abi_arm64_frame_record_16_aligned :
    (2 * wordBytes .arm64) % stackAlignBytes .arm64 = 0 := by
  decide

theorem callee_restore_exact (orig curr : Nat → Nat) (rs : List Nat) (r : Nat)
    (hmem : r ∈ rs) :
    restoreRegList orig curr rs r = orig r := by
  induction rs with
  | nil => cases hmem
  | cons x xs ih =>
    unfold restoreRegList
    cases hmem with
    | head =>
      split
      · rfl
      · rename_i hne; exfalso; exact hne rfl
    | tail _ htl =>
      split
      · rename_i heq; subst heq; rfl
      · exact ih htl

theorem callee_restore_preserves_unlisted (orig curr : Nat → Nat) (rs : List Nat) (k : Nat)
    (hnot : k ∉ rs) :
    restoreRegList orig curr rs k = curr k := by
  induction rs with
  | nil => rfl
  | cons x xs ih =>
    unfold restoreRegList
    split
    · rename_i heq; subst heq; exfalso; exact hnot (List.Mem.head xs)
    · exact ih (fun h => hnot (List.Mem.tail x h))

theorem spill_slot_offset_in_frame (a : Arch) (k nSpills : Nat) (hk : k < nSpills) :
    k * wordBytes a + wordBytes a ≤ nSpills * wordBytes a := by
  have hw := arch_word_bytes_valid a
  cases hw with
  | inl h4 => rw [h4]; omega
  | inr h8 => rw [h8]; omega

theorem spill_slots_pairwise_disjoint (a : Arch) (k1 k2 : Nat) (hne : k1 ≠ k2) :
    k1 * wordBytes a + wordBytes a ≤ k2 * wordBytes a ∨
    k2 * wordBytes a + wordBytes a ≤ k1 * wordBytes a := by
  have hw := arch_word_bytes_valid a
  cases hw with
  | inl h4 => rw [h4]; omega
  | inr h8 => rw [h8]; omega

theorem insertionSort_nil : insertionSort [] = [] := rfl

theorem insertSorted_length (x : Nat) (xs : List Nat) :
    (insertSorted x xs).length = xs.length + 1 := by
  induction xs with
  | nil => rfl
  | cons y ys ih =>
    unfold insertSorted
    split
    · rfl
    · dsimp only [List.length]; omega

theorem insertionSort_length (xs : List Nat) :
    (insertionSort xs).length = xs.length := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
    unfold insertionSort
    rw [insertSorted_length, ih]; rfl

theorem insertSorted_head_le (x : Nat) (xs : List Nat) (y : Nat) (ys : List Nat)
    (h : insertSorted x xs = y :: ys) :
    y = x ∨ (match xs with | [] => False | z :: _ => y = z) := by
  cases xs with
  | nil =>
    unfold insertSorted at h; injection h with hy _; exact Or.inl hy.symm
  | cons z zs =>
    unfold insertSorted at h
    split at h
    · injection h with hy _; exact Or.inl hy.symm
    · injection h with hy _; exact Or.inr hy.symm

theorem insertSorted_preserves_sorted (x : Nat) (xs : List Nat)
    (hs : isSorted xs = true) :
    isSorted (insertSorted x xs) = true := by
  induction xs with
  | nil => rfl
  | cons y ys ih =>
    unfold insertSorted
    split
    · rename_i hle
      change (decide (x ≤ y) && isSorted (y :: ys)) = true
      rw [decide_eq_true hle]
      exact hs
    · rename_i hgt
      cases ys with
      | nil =>
        unfold insertSorted isSorted
        have hlt : y ≤ x := by omega
        rw [decide_eq_true hlt]; rfl
      | cons z zs =>
        have hcons : (decide (y ≤ z) && isSorted (z :: zs)) = true := hs
        have hyz : y ≤ z := by
          cases hdz : decide (y ≤ z)
          · rw [hdz] at hcons; cases hcons
          · exact of_decide_eq_true hdz
        have htail : isSorted (z :: zs) = true := by
          rw [decide_eq_true hyz] at hcons; exact hcons
        have hih := ih htail
        unfold insertSorted
        split
        · rename_i hxz
          change (decide (y ≤ x) && (decide (x ≤ z) && isSorted (z :: zs))) = true
          have hyx : y ≤ x := by omega
          rw [decide_eq_true hyx, decide_eq_true hxz]
          exact htail
        · rename_i hgtz
          change (decide (y ≤ z) && isSorted (z :: insertSorted x zs)) = true
          rw [decide_eq_true hyz]
          unfold insertSorted at hih
          split at hih
          · omega
          · exact hih

theorem insertionSort_sorted (xs : List Nat) :
    isSorted (insertionSort xs) = true := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
    unfold insertionSort
    exact insertSorted_preserves_sorted x (insertionSort xs) ih

theorem insertSorted_preserves_count (k x : Nat) (xs : List Nat) :
    countOcc k (insertSorted x xs) = (if x = k then 1 else 0) + countOcc k xs := by
  induction xs with
  | nil => rfl
  | cons y ys ih =>
    unfold insertSorted
    split
    · rfl
    · unfold countOcc
      rw [ih]; omega

theorem insertionSort_preserves_count (k : Nat) (xs : List Nat) :
    countOcc k (insertionSort xs) = countOcc k xs := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
    change countOcc k (insertSorted x (insertionSort xs)) = (if x = k then 1 else 0) + countOcc k xs
    rw [insertSorted_preserves_count, ih]

-- =========================================================================
-- 14. ARM64 `WORD` Inline Decoding Non-Recursion (`b71918d`) & Bitfield Bounds
--     (`arch/arm64/lower_arm64.taut`, `arch/amd64/lower_amd64.taut`, `core/mod_asm_adapter.taut`)
-- =========================================================================

/-- Extract `width`-bit field starting at bit `lo` from 32-bit ARM64 `WORD` encoding. -/
def bitSlice (w lo width : Nat) : Nat := (w / 2 ^ lo) % 2 ^ width

/-- Pack 4 disjoint 5-bit ARM64 R-format register fields (`Rd[4:0] | Rn[9:5] | Ra[14:10] | Rm[20:16]`). -/
def packArm64RRegs (rd rn ra rm : Nat) : Nat :=
  rd + 32 * rn + 1024 * ra + 65536 * rm

/-- Decoded ARM64 `WORD` instruction classes (`b71918d`): crucially NEVER `rawWord`. -/
inductive Arm64DecodedKind where
  | crc32 | sha256 | sha512 | aes | pmull | cas | ldadd | swp | hint | bti | pac | unsupported
  deriving DecidableEq

/-- Top-level ARM64 instruction lowering dispatch class (`rawWord` decodes strictly to `decoded`, never back to `rawWord`). -/
inductive Arm64InstClass where
  | rawWord
  | decoded (k : Arm64DecodedKind)
  | normal
  deriving DecidableEq

/-- Well-founded recursion measure guaranteeing `WORD` inline lowering terminates at depth ≤ 1 (`b71918d`). -/
def arm64LowerRank : Arm64InstClass → Nat
  | .rawWord   => 1
  | .decoded _ => 0
  | .normal    => 0

/-- Deterministic ARM64 32-bit `WORD` opcode classifier mirroring `arch/arm64/lower_arm64.taut`. -/
def decodeArm64Word32 (w : Nat) : Arm64DecodedKind :=
  let top8 := bitSlice w 24 8
  if top8 = 26 then .crc32
  else if top8 = 94 then .sha256
  else if top8 = 206 then .sha512
  else if top8 = 78 then .aes
  else if top8 = 14 then .pmull
  else if top8 = 136 then .cas
  else if top8 = 248 then .ldadd
  else if top8 = 184 then .swp
  else if top8 = 213 then .hint
  else .unsupported

/-- Single-step ARM64 lowering expansion (`rawWord` -> `decoded`, all others fixed). -/
def arm64LowerStep (w : Nat) : Arm64InstClass → Arm64InstClass
  | .rawWord   => .decoded (decodeArm64Word32 w)
  | .decoded k => .decoded k
  | .normal    => .normal

/-- AMD64 REX 4-bit GPR encoding (`REX.{R,X,B}` + 3-bit ModRM/SIB reg field). -/
def amd64RexReg (rexBit low3 : Nat) : Nat := 8 * (rexBit % 2) + (low3 % 8)

/-- AMD64 EVEX 5-bit ZMM register encoding (`EVEX.R'` + `REX.R` + 3-bit reg field). -/
def amd64EvexReg (b2 b1 low3 : Nat) : Nat := 16 * (b2 % 2) + 8 * (b1 % 2) + (low3 % 8)

/-- Closed `kova.asm_parse.AsmArch` adapter mirror (`core/mod_asm_adapter.taut`). -/
inductive KovaAsmArch where
  | aarch64 | x86_64 | x86_32 | riscv64 | arm32 | wasm
  deriving DecidableEq

def archToKovaAsmArch : Arch → KovaAsmArch
  | .arm64   => .aarch64
  | .amd64   => .x86_64
  | .x86_32  => .x86_32
  | .riscv64 => .riscv64
  | .arm32   => .arm32
  | .wasm    => .wasm

def kovaAsmArchToArch : KovaAsmArch → Arch
  | .aarch64 => .arm64
  | .x86_64  => .amd64
  | .x86_32  => .x86_32
  | .riscv64 => .riscv64
  | .arm32   => .arm32
  | .wasm    => .wasm

/-- Closed `DataValKind` adapter mirror (`core/mod_asm_adapter.taut`). -/
inductive P9DataValKind where
  | intVal | strVal | symRef | floatVal
  deriving DecidableEq

def adaptDataValKind (vk : Nat) : P9DataValKind :=
  if vk = 1 then .strVal
  else if vk = 2 then .symRef
  else if vk = 3 then .floatVal
  else .intVal

def dataValKindCode : P9DataValKind → Nat
  | .intVal   => 0
  | .strVal   => 1
  | .symRef   => 2
  | .floatVal => 3

theorem bitSlice_lt_pow2 (w lo width : Nat) :
    bitSlice w lo width < 2 ^ width := by
  unfold bitSlice
  have hpos : 0 < 2 ^ width := Nat.two_pow_pos width
  exact Nat.mod_lt (w / 2 ^ lo) hpos

theorem arm64_rd_lt_32 (w : Nat) : bitSlice w 0 5 < 32 :=
  bitSlice_lt_pow2 w 0 5

theorem arm64_rn_lt_32 (w : Nat) : bitSlice w 5 5 < 32 :=
  bitSlice_lt_pow2 w 5 5

theorem arm64_ra_lt_32 (w : Nat) : bitSlice w 10 5 < 32 :=
  bitSlice_lt_pow2 w 10 5

theorem arm64_rm_lt_32 (w : Nat) : bitSlice w 16 5 < 32 :=
  bitSlice_lt_pow2 w 16 5

theorem arm64_word_decode_never_rawWord (w : Nat) :
    arm64LowerStep w .rawWord ≠ .rawWord := by
  intro h; cases h

theorem arm64_word_decode_rank_strictly_decreases (w : Nat) :
    arm64LowerRank (arm64LowerStep w .rawWord) < arm64LowerRank .rawWord := by
  change 0 < 1; decide

theorem arm64_word_lowering_depth_le_one (w : Nat) (c : Arm64InstClass) :
    arm64LowerRank (arm64LowerStep w c) = 0 := by
  cases c <;> rfl

theorem arm64_word_lowering_idempotent_after_one_step (w : Nat) (c : Arm64InstClass) :
    arm64LowerStep w (arm64LowerStep w c) = arm64LowerStep w c := by
  cases c <;> rfl

theorem arm64_word_operands_roundtrip (rd rn ra rm : Nat)
    (hd : rd < 32) (hn : rn < 32) (ha : ra < 32) (hm : rm < 32) :
    let w := packArm64RRegs rd rn ra rm
    bitSlice w 0 5 = rd ∧
    bitSlice w 5 5 = rn ∧
    bitSlice w 10 5 = ra ∧
    bitSlice w 16 5 = rm := by
  dsimp only [packArm64RRegs, bitSlice]
  omega

theorem arm64_word_operands_injective (d0 n0 a0 m0 d1 n1 a1 m1 : Nat)
    (hd0 : d0 < 32) (hn0 : n0 < 32) (ha0 : a0 < 32)
    (hd1 : d1 < 32) (hn1 : n1 < 32) (ha1 : a1 < 32)
    (heq : packArm64RRegs d0 n0 a0 m0 = packArm64RRegs d1 n1 a1 m1) :
    d0 = d1 ∧ n0 = n1 ∧ a0 = a1 ∧ m0 = m1 := by
  unfold packArm64RRegs at heq; omega

theorem amd64_rex_reg_lt_16 (rexBit low3 : Nat) :
    amd64RexReg rexBit low3 < 16 := by
  unfold amd64RexReg; omega

theorem amd64_rex_reg_roundtrip (r : Nat) (hr : r < 16) :
    amd64RexReg (r / 8) (r % 8) = r := by
  unfold amd64RexReg; omega

theorem amd64_rex_reg_injective (b0 l0 b1 l1 : Nat)
    (hb0 : b0 < 2) (hl0 : l0 < 8) (hb1 : b1 < 2) (hl1 : l1 < 8)
    (h : amd64RexReg b0 l0 = amd64RexReg b1 l1) :
    b0 = b1 ∧ l0 = l1 := by
  unfold amd64RexReg at h; omega

theorem amd64_evex_reg_lt_32 (b2 b1 low3 : Nat) :
    amd64EvexReg b2 b1 low3 < 32 := by
  unfold amd64EvexReg; omega

theorem amd64_evex_reg_roundtrip (r : Nat) (hr : r < 32) :
    amd64EvexReg (r / 16) ((r / 8) % 2) (r % 8) = r := by
  unfold amd64EvexReg; omega

theorem kova_asm_arch_bridge_bijection (a : Arch) :
    kovaAsmArchToArch (archToKovaAsmArch a) = a := by
  cases a <;> rfl

theorem adapt_data_val_kind_bijection (k : P9DataValKind) :
    adaptDataValKind (dataValKindCode k) = k := by
  cases k <;> rfl

-- =========================================================================
-- 15. `A-11 v2` `TargetCaps` (`OPT-06`), `DEF-296` Independent Bitmanip
--     & `DEF-295` Single-Rounding FMA Soundness (`core/target_caps.taut`)
-- =========================================================================

/-- Exact `taut_kit.kova_sdk.FEAT_*` bitmasks mirrored in `core/target_caps.taut`. -/
def P9_FEAT_FMA    : Nat := 1024        -- 2^10
def P9_FEAT_BMI1   : Nat := 2048        -- 2^11 (`DEF-296` independent)
def P9_FEAT_BMI2   : Nat := 2097152     -- 2^21
def P9_FEAT_POPCNT : Nat := 8589934592  -- 2^33 (`DEF-296` independent)
def P9_FEAT_LZCNT  : Nat := 17179869184 -- 2^34 (`DEF-296` independent)

/-- Closed `taut_kit.kova_sdk.TargetCapArch` mirror (`core/target_caps.taut`). -/
inductive P9TargetCapArch where
  | aarch64 | x86_64 | x86_32 | riscv64 | arm32 | wasm32
  deriving DecidableEq

def archToCapArch : Arch → P9TargetCapArch
  | .arm64   => .aarch64
  | .amd64   => .x86_64
  | .x86_32  => .x86_32
  | .riscv64 => .riscv64
  | .arm32   => .arm32
  | .wasm    => .wasm32

def capArchToArch : P9TargetCapArch → Arch
  | .aarch64 => .arm64
  | .x86_64  => .amd64
  | .x86_32  => .x86_32
  | .riscv64 => .riscv64
  | .arm32   => .arm32
  | .wasm32  => .wasm

/-- Closed 4-way IEEE-754 `FpContractMode` (`DEF-295`, `core/target_caps.taut`). -/
inductive P9FpContractMode where
  | strictSingleRoundingFma
  | contractAllowed
  | finiteOnly
  | errorBound
  deriving DecidableEq

def fpContractModeTag : P9FpContractMode → Nat
  | .strictSingleRoundingFma => 0
  | .contractAllowed         => 1
  | .finiteOnly              => 2
  | .errorBound              => 3

/-- Closed 3-axis capability-implies-lowering decision (`OPT-06`). -/
inductive P9LoweringPath where
  | native
  | legalizeKir
  | rejectUnsupported
  deriving DecidableEq

/-- Exact mirror of `p9_x64_bitmanip_req_feat_code` (`core/target_caps.taut`). -/
def p9X64BitmanipReqFeatCode (opKind : Nat) : Nat :=
  if opKind = 0 then P9_FEAT_POPCNT
  else if opKind = 1 then P9_FEAT_BMI1
  else if opKind = 2 then P9_FEAT_LZCNT
  else if opKind = 3 then P9_FEAT_BMI2
  else if opKind = 4 then P9_FEAT_FMA
  else 0

/-- Exact mirror of `p9_caps_x64_bitmanip_native` (`core/target_caps.taut`, `DEF-296`). -/
def p9CapsX64BitmanipNative (hasPopcnt hasBmi1 hasLzcnt : Bool) (opKind : Nat) : Bool :=
  if opKind = 0 then hasPopcnt
  else if opKind = 1 then hasBmi1
  else if opKind = 2 then hasLzcnt
  else false

/-- Exact mirror of `p9_caps_should_expand_bitmanip` (`core/target_caps.taut`). -/
def p9CapsShouldExpandBitmanip (expandNonTv respectCaps hasHw : Bool) : Bool :=
  expandNonTv || (respectCaps && !hasHw)

/-- Exact mirror of `p9_caps_fma_contraction_allowed` (`core/target_caps.taut`, `DEF-295`). -/
def p9CapsFmaContractionAllowed (mode : P9FpContractMode) (hasHwFma : Bool) : Bool :=
  decide (fpContractModeTag mode = 1) && hasHwFma

/-- Exact mirror of `p9_caps_fma_requires_single_rounding` (`core/target_caps.taut`, `DEF-295`). -/
def p9CapsFmaRequiresSingleRounding (mode : P9FpContractMode) : Bool :=
  decide (fpContractModeTag mode = 0)

/-- Exact mirror of `p9_caps_select_lowering_path` (`core/target_caps.taut`). -/
def p9CapsSelectLoweringPath (hasIsa hasBackend legalizable : Bool) : P9LoweringPath :=
  if hasIsa && hasBackend then .native
  else if legalizable then .legalizeKir
  else .rejectUnsupported

/-- Bit-membership predicate on Kova `TargetCaps.feat_lo` masks. -/
def featHasBit (mask bitIdx : Nat) : Bool := (mask / 2 ^ bitIdx) % 2 == 1

/-- Canonical x86-64 microarchitecture feature masks (`v1` baseline, `v2` +POPCNT only, `v3` +POPCNT+BMI1+BMI2+LZCNT+FMA). -/
def x86_64V1Mask : Nat := 0
def x86_64V2Mask : Nat := P9_FEAT_POPCNT
def x86_64V3Mask : Nat := P9_FEAT_FMA + P9_FEAT_BMI1 + P9_FEAT_BMI2 + P9_FEAT_POPCNT + P9_FEAT_LZCNT

theorem target_cap_arch_bridge_roundtrip (a : Arch) :
    capArchToArch (archToCapArch a) = a := by
  cases a <;> rfl

theorem target_cap_arch_bridge_injective (a b : Arch)
    (h : archToCapArch a = archToCapArch b) :
    a = b := by
  cases a <;> cases b <;> first | rfl | cases h

theorem p9_feat_bits_exact_powers_of_two :
    P9_FEAT_FMA = 2 ^ 10 ∧
    P9_FEAT_BMI1 = 2 ^ 11 ∧
    P9_FEAT_BMI2 = 2 ^ 21 ∧
    P9_FEAT_POPCNT = 2 ^ 33 ∧
    P9_FEAT_LZCNT = 2 ^ 34 := by
  decide

theorem p9_def296_feat_bits_pairwise_distinct :
    P9_FEAT_POPCNT ≠ P9_FEAT_BMI1 ∧
    P9_FEAT_POPCNT ≠ P9_FEAT_LZCNT ∧
    P9_FEAT_BMI1 ≠ P9_FEAT_LZCNT ∧
    P9_FEAT_FMA ≠ P9_FEAT_POPCNT ∧
    P9_FEAT_FMA ≠ P9_FEAT_BMI1 ∧
    P9_FEAT_FMA ≠ P9_FEAT_LZCNT := by
  decide

theorem p9_x64_bitmanip_req_feat_code_exact :
    p9X64BitmanipReqFeatCode 0 = P9_FEAT_POPCNT ∧
    p9X64BitmanipReqFeatCode 1 = P9_FEAT_BMI1 ∧
    p9X64BitmanipReqFeatCode 2 = P9_FEAT_LZCNT ∧
    p9X64BitmanipReqFeatCode 3 = P9_FEAT_BMI2 ∧
    p9X64BitmanipReqFeatCode 4 = P9_FEAT_FMA := by
  decide

theorem p9_x64_bitmanip_req_feat_code_unknown_zero (k : Nat) (hk : 5 ≤ k) :
    p9X64BitmanipReqFeatCode k = 0 := by
  unfold p9X64BitmanipReqFeatCode
  split
  · omega
  · split
    · omega
    · split
      · omega
      · split
        · omega
        · split
          · omega
          · rfl

theorem p9_def296_popcnt_independent_of_bmi1_lzcnt (p b1 b2 l1 l2 : Bool) :
    p9CapsX64BitmanipNative p b1 l1 0 = p ∧
    p9CapsX64BitmanipNative p b1 l1 0 = p9CapsX64BitmanipNative p b2 l2 0 := by
  exact ⟨rfl, rfl⟩

theorem p9_def296_bmi1_independent_of_popcnt_lzcnt (p1 p2 b l1 l2 : Bool) :
    p9CapsX64BitmanipNative p1 b l1 1 = b ∧
    p9CapsX64BitmanipNative p1 b l1 1 = p9CapsX64BitmanipNative p2 b l2 1 := by
  exact ⟨rfl, rfl⟩

theorem p9_def296_lzcnt_independent_of_popcnt_bmi1 (p1 p2 b1 b2 l : Bool) :
    p9CapsX64BitmanipNative p1 b1 l 2 = l ∧
    p9CapsX64BitmanipNative p1 b1 l 2 = p9CapsX64BitmanipNative p2 b2 l 2 := by
  exact ⟨rfl, rfl⟩

theorem p9_def296_unknown_op_fails_closed (p b l : Bool) (k : Nat) (hk : 3 ≤ k) :
    p9CapsX64BitmanipNative p b l k = false := by
  unfold p9CapsX64BitmanipNative
  split
  · omega
  · split
    · omega
    · split
      · omega
      · rfl

theorem p9_def296_v1_has_none_of_popcnt_bmi1_lzcnt :
    featHasBit x86_64V1Mask 33 = false ∧
    featHasBit x86_64V1Mask 11 = false ∧
    featHasBit x86_64V1Mask 34 = false ∧
    featHasBit x86_64V1Mask 10 = false := by
  decide

theorem p9_def296_v2_has_popcnt_only_not_bmi1_lzcnt :
    featHasBit x86_64V2Mask 33 = true ∧
    featHasBit x86_64V2Mask 11 = false ∧
    featHasBit x86_64V2Mask 34 = false ∧
    featHasBit x86_64V2Mask 10 = false := by
  decide

theorem p9_def296_v3_has_all_three_and_fma :
    featHasBit x86_64V3Mask 33 = true ∧
    featHasBit x86_64V3Mask 11 = true ∧
    featHasBit x86_64V3Mask 34 = true ∧
    featHasBit x86_64V3Mask 21 = true ∧
    featHasBit x86_64V3Mask 10 = true := by
  decide

theorem p9_def296_single_bit_mask_isolation :
    (featHasBit P9_FEAT_POPCNT 33 = true ∧ featHasBit P9_FEAT_POPCNT 11 = false ∧ featHasBit P9_FEAT_POPCNT 34 = false) ∧
    (featHasBit P9_FEAT_BMI1 11 = true ∧ featHasBit P9_FEAT_BMI1 33 = false ∧ featHasBit P9_FEAT_BMI1 34 = false) ∧
    (featHasBit P9_FEAT_LZCNT 34 = true ∧ featHasBit P9_FEAT_LZCNT 33 = false ∧ featHasBit P9_FEAT_LZCNT 11 = false) := by
  decide

theorem p9_should_expand_tv_always_expands (respectCaps hasHw : Bool) :
    p9CapsShouldExpandBitmanip true respectCaps hasHw = true := by
  rfl

theorem p9_should_expand_legacy_compat (hasHw : Bool) :
    p9CapsShouldExpandBitmanip false false hasHw = false := by
  rfl

theorem p9_should_expand_caps_enforced_iff_no_hw (hasHw : Bool) :
    p9CapsShouldExpandBitmanip false true hasHw = !hasHw := by
  cases hasHw <;> rfl

theorem p9_def295_strict_forbids_contraction (hasHwFma : Bool) :
    p9CapsFmaContractionAllowed .strictSingleRoundingFma hasHwFma = false := by
  cases hasHwFma <;> rfl

theorem p9_def295_finite_only_forbids_contraction (hasHwFma : Bool) :
    p9CapsFmaContractionAllowed .finiteOnly hasHwFma = false := by
  cases hasHwFma <;> rfl

theorem p9_def295_error_bound_forbids_contraction (hasHwFma : Bool) :
    p9CapsFmaContractionAllowed .errorBound hasHwFma = false := by
  cases hasHwFma <;> rfl

theorem p9_def295_contract_allowed_requires_hw_fma :
    p9CapsFmaContractionAllowed .contractAllowed false = false ∧
    p9CapsFmaContractionAllowed .contractAllowed true = true := by
  exact ⟨rfl, rfl⟩

theorem p9_def295_contraction_iff_dual_gate (m : P9FpContractMode) (hw : Bool) :
    p9CapsFmaContractionAllowed m hw = true ↔ (m = .contractAllowed ∧ hw = true) := by
  cases m <;> cases hw <;> decide

theorem p9_def295_single_rounding_iff_strict (m : P9FpContractMode) :
    p9CapsFmaRequiresSingleRounding m = true ↔ m = .strictSingleRoundingFma := by
  cases m <;> decide

theorem p9_select_lowering_path_native_iff (isa backend legal : Bool) :
    p9CapsSelectLoweringPath isa backend legal = .native ↔ (isa = true ∧ backend = true) := by
  cases isa <;> cases backend <;> cases legal <;> decide

theorem p9_select_lowering_path_legalize_iff (isa backend legal : Bool) :
    p9CapsSelectLoweringPath isa backend legal = .legalizeKir ↔
      (¬ (isa = true ∧ backend = true) ∧ legal = true) := by
  cases isa <;> cases backend <;> cases legal <;> decide

theorem p9_select_lowering_path_reject_iff (isa backend legal : Bool) :
    p9CapsSelectLoweringPath isa backend legal = .rejectUnsupported ↔
      (¬ (isa = true ∧ backend = true) ∧ legal = false) := by
  cases isa <;> cases backend <;> cases legal <;> decide

-- =========================================================================
-- 16. `.kbc` v2 Proof-Carrying `FACT` (`KirFact`/`KbcFact`) Soundness,
--     Arithmetic Fact Semantics & SHA-256 Tamper Rejection (`OPT-10`)
--     (`core/kbc_facts_emit.taut`, `core/kbc_emit.taut`)
-- =========================================================================

/-- Closed `.kbc` v2 `ProofFactKind` wire enum mirroring `taut_kit.kova_sdk.ProofFactKind` (`1..7`). -/
inductive KbcProofFactKind where
  | intRange
  | noSignedOverflow
  | nonZero
  | aligned
  | disjointRegion
  | finiteFloat
  | errorBoundUlp
  deriving DecidableEq

def kbcFactKindTag : KbcProofFactKind → Nat
  | .intRange         => 1
  | .noSignedOverflow => 2
  | .nonZero          => 3
  | .aligned          => 4
  | .disjointRegion   => 5
  | .finiteFloat      => 6
  | .errorBoundUlp    => 7

def kbcFactKindFromTag : Nat → Option KbcProofFactKind
  | 1 => some .intRange
  | 2 => some .noSignedOverflow
  | 3 => some .nonZero
  | 4 => some .aligned
  | 5 => some .disjointRegion
  | 6 => some .finiteFloat
  | 7 => some .errorBoundUlp
  | _ => none

/-- Closed `.kbc` v2 `KbcFactTargetKind` wire enum (`0..3`). -/
inductive KbcFactTargetKind where
  | ssaValue | inst | memRegionPair | func
  deriving DecidableEq

def kbcFactTargetTag : KbcFactTargetKind → Nat
  | .ssaValue      => 0
  | .inst          => 1
  | .memRegionPair => 2
  | .func          => 3

def kbcFactTargetFromTag : Nat → Option KbcFactTargetKind
  | 0 => some .ssaValue
  | 1 => some .inst
  | 2 => some .memRegionPair
  | 3 => some .func
  | _ => none

/-- Closed `.kbc` v2 `KbcFactEvidenceKind` wire enum (`0..3`). -/
inductive KbcFactEvidenceKind where
  | l0Interval | smtZ3 | lean4Metatheory | comptimeCheck
  deriving DecidableEq

def kbcFactEvidenceTag : KbcFactEvidenceKind → Nat
  | .l0Interval      => 0
  | .smtZ3           => 1
  | .lean4Metatheory => 2
  | .comptimeCheck   => 3

def kbcFactEvidenceFromTag : Nat → Option KbcFactEvidenceKind
  | 0 => some .l0Interval
  | 1 => some .smtZ3
  | 2 => some .lean4Metatheory
  | 3 => some .comptimeCheck
  | _ => none

/-- Exact mirror of `kbc_header_valid_versioned` (`taut_kit/kova_sdk/kernels.taut`). -/
def kbcHeaderValidVersioned (ver flags : Nat) : Bool :=
  let simdOk := ((flags / 32) % 2 == 0) || (flags % 2 == 1)
  if ver = 1 then
    decide (flags ≤ 127) && ((flags / 128) % 2 == 0) && simdOk
  else if ver = 2 then
    decide (flags ≤ 255) && simdOk
  else
    false

/-- Exact mirror of `p9_kbc_emit_version_valid` (`core/kbc_facts_emit.taut`). -/
def p9KbcEmitVersionValid (emitFacts : Bool) (ver flags : Nat) : Bool :=
  let simdOk := ((flags / 32) % 2 == 0) || (flags % 2 == 1)
  if emitFacts then
    decide (ver = 2 ∧ flags ≤ 255) && simdOk
  else
    decide (ver = 1 ∧ flags ≤ 127) && ((flags / 128) % 2 == 0) && simdOk

/-- Exact mirrors of `@verify.checkfree` fact kernels in `core/kbc_facts_emit.taut`. -/
def p9ZextRangeHi (srcTyTag : Nat) : Int :=
  if srcTyTag = 1 then 1
  else if srcTyTag = 2 then 255
  else if srcTyTag = 3 then 65535
  else if srcTyTag = 4 then 4294967295
  else -1

def p9SextRangeLo (srcTyTag : Nat) : Int :=
  if srcTyTag = 2 then -128
  else if srcTyTag = 3 then -32768
  else if srcTyTag = 4 then -2147483648
  else 1

def p9SextRangeHi (srcTyTag : Nat) : Int :=
  if srcTyTag = 2 then 127
  else if srcTyTag = 3 then 32767
  else if srcTyTag = 4 then 2147483647
  else 0

def p9AndMaskRangeValid (mask : Int) : Bool :=
  decide (0 ≤ mask ∧ mask ≤ 4294967295)

def p9FpOffsetFactValid (off : Int) : Bool :=
  decide (0 ≤ off ∧ off ≤ (MAX_FP_OFFSET : Int))

def p9NonzeroRangeValid (lo hi : Int) : Bool :=
  decide (lo ≤ hi ∧ (1 ≤ lo ∨ hi ≤ -1))

def p9DisjointSlotPairValid (r0 r1 : Int) : Bool :=
  decide (0 ≤ r0 ∧ 0 ≤ r1 ∧ r0 ≠ r1)

def p9F64BitsAreFinite (bits : Nat) : Bool :=
  (bits / 4503599627370496) % 2048 != 2047

def p9NarrowI32AddSubNoSignedOverflow (lo hi : Int) : Bool :=
  decide (-2147483648 ≤ lo ∧ hi ≤ 2147483647 ∧ lo ≤ hi)

/-- Exact mirror of `kbc_fact_bounds_valid` (`taut_kit/kova_sdk/kbc_facts.taut`). -/
def kbcFactBoundsValid (kindTag : Nat) (v0 v1 : Int) : Bool :=
  if kindTag = 1 then decide (v0 ≤ v1)
  else if kindTag = 2 then true
  else if kindTag = 3 then true
  else if kindTag = 4 then decide (1 ≤ v0 ∧ v0 ≤ 4096)
  else if kindTag = 5 then decide (0 ≤ v0 ∧ 0 ≤ v1 ∧ v0 ≠ v1)
  else if kindTag = 6 then true
  else if kindTag = 7 then decide (0 ≤ v0)
  else false

/-- `DEF-295`: `FiniteFloat` and `ErrorBoundUlp` facts NEVER authorize FMA contraction. -/
def kbcFactAuthorizesFmaContraction (_ : KbcProofFactKind) : Bool := false

/-- Fail-closed memory fact invalidation rule mirroring `kbc_mem_fact_invalidated_by_write`. -/
def kbcMemFactInvalidatedByWrite (factReg writeReg : Int) (disjointProven : Bool) : Bool :=
  if factReg < 0 ∨ writeReg < 0 then true
  else if factReg = writeReg then true
  else !disjointProven

/-- Integer interval intersection `[max lo1 lo2, min hi1 hi2]`. -/
def intRangeIntersect (lo1 hi1 lo2 hi2 : Int) : Int × Int :=
  (max lo1 lo2, min hi1 hi2)

/-- Sealed `.kbc` v2 `FACT` certificate record for tamper-rejection soundness. -/
def KBC_FACT_MAGIC : Nat := 1413693766 -- "FACT" little-endian u32

structure KbcFactCert where
  magic        : Nat
  fnIdx        : Nat
  kindTag      : Nat
  val0         : Int
  val1         : Int
  sealedDigest : Nat
  deriving DecidableEq

/-- Verifies magic header, fact-kind bounds, and SHA-256 certificate digest binding all payload fields. -/
def verifyFactCert (hashFn : Nat → Nat → Int → Int → Nat) (c : KbcFactCert) : Bool :=
  decide (c.magic = KBC_FACT_MAGIC) &&
  kbcFactBoundsValid c.kindTag c.val0 c.val1 &&
  decide (c.sealedDigest = hashFn c.fnIdx c.kindTag c.val0 c.val1)

theorem kbc_fact_kind_tag_roundtrip (k : KbcProofFactKind) :
    kbcFactKindFromTag (kbcFactKindTag k) = some k := by
  cases k <;> rfl

theorem kbc_fact_kind_tag_injective (a b : KbcProofFactKind)
    (h : kbcFactKindTag a = kbcFactKindTag b) :
    a = b := by
  cases a <;> cases b <;> first | rfl | cases h

theorem kbc_fact_target_tag_roundtrip (t : KbcFactTargetKind) :
    kbcFactTargetFromTag (kbcFactTargetTag t) = some t := by
  cases t <;> rfl

theorem kbc_fact_evidence_tag_roundtrip (e : KbcFactEvidenceKind) :
    kbcFactEvidenceFromTag (kbcFactEvidenceTag e) = some e := by
  cases e <;> rfl

theorem kbc_v1_rejects_has_facts_flag (flags : Nat) (h : 128 ≤ flags) :
    kbcHeaderValidVersioned 1 flags = false := by
  unfold kbcHeaderValidVersioned
  dsimp only
  have hgt : ¬ (flags ≤ 127) := by omega
  rw [decide_eq_false hgt]; rfl

theorem kbc_v2_accepts_has_facts_flag :
    kbcHeaderValidVersioned 2 128 = true ∧
    kbcHeaderValidVersioned 2 129 = true ∧
    kbcHeaderValidVersioned 2 161 = true := by
  decide

theorem kbc_v0_and_v3_rejected (ver flags : Nat) (h : ver = 0 ∨ 3 ≤ ver) :
    kbcHeaderValidVersioned ver flags = false := by
  unfold kbcHeaderValidVersioned
  dsimp only
  split
  · omega
  · split
    · omega
    · rfl

theorem kbc_simd_flag_requires_v128_flag (ver : Nat) :
    kbcHeaderValidVersioned ver 32 = false ∧
    kbcHeaderValidVersioned ver 160 = false := by
  unfold kbcHeaderValidVersioned
  dsimp only
  constructor
  · split
    · decide
    · split
      · decide
      · rfl
  · split
    · decide
    · split
      · decide
      · rfl

theorem p9_kbc_emit_default_is_v1_no_facts (ver flags : Nat)
    (h : p9KbcEmitVersionValid false ver flags = true) :
    ver = 1 ∧ flags ≤ 127 ∧ (flags / 128) % 2 = 0 := by
  have h1 : (decide (ver = 1 ∧ flags ≤ 127) && ((flags / 128) % 2 == 0) &&
             (((flags / 32) % 2 == 0) || (flags % 2 == 1))) = true := h
  cases hd : decide (ver = 1 ∧ flags ≤ 127)
  · rw [hd] at h1; cases h1
  · have hpair := of_decide_eq_true hd
    exact ⟨hpair.1, hpair.2, by omega⟩

theorem p9_kbc_emit_optin_is_v2 (ver flags : Nat)
    (h : p9KbcEmitVersionValid true ver flags = true) :
    ver = 2 ∧ flags ≤ 255 := by
  have h1 : (decide (ver = 2 ∧ flags ≤ 255) &&
             (((flags / 32) % 2 == 0) || (flags % 2 == 1))) = true := h
  cases hd : decide (ver = 2 ∧ flags ≤ 255)
  · rw [hd] at h1; cases h1
  · exact of_decide_eq_true hd

theorem p9_kbc_emit_v1_v2_disjoint (ver flags : Nat) :
    ¬ (p9KbcEmitVersionValid false ver flags = true ∧
       p9KbcEmitVersionValid true ver flags = true) := by
  intro h
  have h1 := (p9_kbc_emit_default_is_v1_no_facts ver flags h.1).1
  have h2 := (p9_kbc_emit_optin_is_v2 ver flags h.2).1
  omega

theorem p9_zext_range_hi_covers_zext8 (v : Nat) :
    0 ≤ (zext8 v : Int) ∧ (zext8 v : Int) ≤ p9ZextRangeHi 2 := by
  have hb := zext8_bounds v
  change 0 ≤ (zext8 v : Int) ∧ (zext8 v : Int) ≤ 255; omega

theorem p9_zext_range_hi_covers_zext16 (v : Nat) :
    0 ≤ (zext16 v : Int) ∧ (zext16 v : Int) ≤ p9ZextRangeHi 3 := by
  have hb := zext16_bounds v
  change 0 ≤ (zext16 v : Int) ∧ (zext16 v : Int) ≤ 65535; omega

theorem p9_zext_range_hi_covers_zext32 (v : Nat) :
    0 ≤ (zext32 v : Int) ∧ (zext32 v : Int) ≤ p9ZextRangeHi 4 := by
  have hb := zext32_bounds v
  change 0 ≤ (zext32 v : Int) ∧ (zext32 v : Int) ≤ 4294967295; omega

theorem p9_sext_range_covers_sext8 (v : Nat) :
    p9SextRangeLo 2 ≤ sext8 v ∧ sext8 v ≤ p9SextRangeHi 2 := by
  have hb := sext8_bounds v
  change -128 ≤ sext8 v ∧ sext8 v ≤ 127; omega

theorem p9_sext_range_covers_sext16 (v : Nat) :
    p9SextRangeLo 3 ≤ sext16 v ∧ sext16 v ≤ p9SextRangeHi 3 := by
  have hb := sext16_bounds v
  change -32768 ≤ sext16 v ∧ sext16 v ≤ 32767; omega

theorem p9_sext_range_covers_sext32 (v : Nat) :
    p9SextRangeLo 4 ≤ sext32 v ∧ sext32 v ≤ p9SextRangeHi 4 := by
  have hb := sext32_bounds v
  change -2147483648 ≤ sext32 v ∧ sext32 v ≤ 2147483647; omega

theorem p9_and_mask_range_nonneg_and_u32_bounded (mask : Int)
    (h : p9AndMaskRangeValid mask = true) :
    0 ≤ mask ∧ mask ≤ 4294967295 :=
  of_decide_eq_true h

theorem p9_fp_offset_fact_within_max_frame (off : Int)
    (h : p9FpOffsetFactValid off = true) :
    0 ≤ off ∧ off ≤ (MAX_FP_OFFSET : Int) :=
  of_decide_eq_true h

theorem p9_nonzero_range_excludes_zero (lo hi x : Int)
    (hv : p9NonzeroRangeValid lo hi = true) (hlo : lo ≤ x) (hhi : x ≤ hi) :
    x ≠ 0 := by
  have h := of_decide_eq_true hv
  omega

theorem p9_nonzero_range_rejects_straddling_zero (lo hi : Int)
    (hlo : lo ≤ 0) (hhi : 0 ≤ hi) :
    p9NonzeroRangeValid lo hi = false := by
  unfold p9NonzeroRangeValid
  exact decide_eq_false (by omega)

theorem p9_nonzero_range_rejects_inverted (lo hi : Int) (hinv : hi < lo) :
    p9NonzeroRangeValid lo hi = false := by
  unfold p9NonzeroRangeValid
  exact decide_eq_false (by omega)

theorem intRange_intersect_sound (lo1 hi1 lo2 hi2 x : Int)
    (h1 : lo1 ≤ x ∧ x ≤ hi1) (h2 : lo2 ≤ x ∧ x ≤ hi2) :
    (intRangeIntersect lo1 hi1 lo2 hi2).1 ≤ x ∧
    x ≤ (intRangeIntersect lo1 hi1 lo2 hi2).2 := by
  unfold intRangeIntersect
  dsimp only
  omega

theorem intRange_subsumption_trans (lo1 hi1 lo2 hi2 x : Int)
    (hsub : lo2 ≤ lo1 ∧ hi1 ≤ hi2) (hx : lo1 ≤ x ∧ x ≤ hi1) :
    lo2 ≤ x ∧ x ≤ hi2 := by
  omega

theorem p9_narrow_i32_add_no_signed_overflow (lo hi x y : Int)
    (hv : p9NarrowI32AddSubNoSignedOverflow lo hi = true)
    (hx : lo ≤ x ∧ x ≤ hi) (hy : lo ≤ y ∧ y ≤ hi) :
    INT64_MIN ≤ x + y ∧ x + y ≤ 9223372036854775807 := by
  have h := of_decide_eq_true hv
  unfold INT64_MIN; omega

theorem p9_narrow_i32_sub_no_signed_overflow (lo hi x y : Int)
    (hv : p9NarrowI32AddSubNoSignedOverflow lo hi = true)
    (hx : lo ≤ x ∧ x ≤ hi) (hy : lo ≤ y ∧ y ≤ hi) :
    INT64_MIN ≤ x - y ∧ x - y ≤ 9223372036854775807 := by
  have h := of_decide_eq_true hv
  unfold INT64_MIN; omega

theorem p9_narrow_i32_mul_no_signed_overflow (x y : Int)
    (hx : -2147483648 ≤ x ∧ x ≤ 2147483647)
    (hy : -2147483648 ≤ y ∧ y ≤ 2147483647) :
    INT64_MIN ≤ x * y ∧ x * y ≤ 9223372036854775807 := by
  unfold INT64_MIN
  by_cases hx0 : 0 ≤ x
  · by_cases hy0 : 0 ≤ y
    · have h1 : 0 * y ≤ x * y := Int.mul_le_mul_of_nonneg_right hx0 hy0
      have h2 : x * y ≤ 2147483647 * y := Int.mul_le_mul_of_nonneg_right hx.2 hy0
      have h3 : 2147483647 * y ≤ 2147483647 * 2147483647 := Int.mul_le_mul_of_nonneg_left hy.2 (by omega)
      omega
    · have hny : 0 ≤ -y := by omega
      have h1 : 0 * (-y) ≤ x * (-y) := Int.mul_le_mul_of_nonneg_right hx0 hny
      have h2 : x * (-y) ≤ 2147483647 * (-y) := Int.mul_le_mul_of_nonneg_right hx.2 hny
      have h3 : 2147483647 * (-y) ≤ 2147483647 * 2147483648 := Int.mul_le_mul_of_nonneg_left (by omega) (by omega)
      have hneg : x * (-y) = -(x * y) := Int.mul_neg x y
      omega
  · have hnx : 0 ≤ -x := by omega
    by_cases hy0 : 0 ≤ y
    · have h1 : 0 * y ≤ (-x) * y := Int.mul_le_mul_of_nonneg_right hnx hy0
      have h2 : (-x) * y ≤ 2147483648 * y := Int.mul_le_mul_of_nonneg_right (by omega) hy0
      have h3 : 2147483648 * y ≤ 2147483648 * 2147483647 := Int.mul_le_mul_of_nonneg_left hy.2 (by omega)
      have hneg : (-x) * y = -(x * y) := Int.neg_mul x y
      omega
    · have hny : 0 ≤ -y := by omega
      have h1 : 0 * (-y) ≤ (-x) * (-y) := Int.mul_le_mul_of_nonneg_right hnx hny
      have h2 : (-x) * (-y) ≤ 2147483648 * (-y) := Int.mul_le_mul_of_nonneg_right (by omega) hny
      have h3 : 2147483648 * (-y) ≤ 2147483648 * 2147483648 := Int.mul_le_mul_of_nonneg_left (by omega) (by omega)
      have hneg : (-x) * (-y) = x * y := Int.neg_mul_neg x y
      omega

theorem p9_f64_finite_rejects_inf_and_nan :
    p9F64BitsAreFinite 9218868437227405312 = false ∧   -- +Inf (0x7FF0000000000000)
    p9F64BitsAreFinite 18442240474082181120 = false ∧  -- -Inf (0xFFF0000000000000)
    p9F64BitsAreFinite 9221120237041090560 = false :=  -- qNaN (0x7FF8000000000000)
  by decide

theorem p9_f64_finite_accepts_zero_and_one :
    p9F64BitsAreFinite 0 = true ∧                      -- +0.0
    p9F64BitsAreFinite 4607182418800017408 = true ∧    -- +1.0 (0x3FF0000000000000)
    p9F64BitsAreFinite 13830554455654793216 = true :=  -- -1.0 (0xBFF0000000000000)
  by decide

theorem kbc_finite_float_and_ulp_never_contract_fma (k : KbcProofFactKind) :
    kbcFactAuthorizesFmaContraction k = false := by
  rfl

theorem p9_disjoint_slot_pair_irreflexive (r : Int) :
    p9DisjointSlotPairValid r r = false := by
  unfold p9DisjointSlotPairValid
  exact decide_eq_false (by omega)

theorem p9_disjoint_slot_pair_symmetric (r0 r1 : Int) :
    p9DisjointSlotPairValid r0 r1 = p9DisjointSlotPairValid r1 r0 := by
  unfold p9DisjointSlotPairValid
  by_cases h : 0 ≤ r0 ∧ 0 ≤ r1 ∧ r0 ≠ r1
  · have hs : 0 ≤ r1 ∧ 0 ≤ r0 ∧ r1 ≠ r0 := by omega
    rw [decide_eq_true h, decide_eq_true hs]
  · have hns : ¬ (0 ≤ r1 ∧ 0 ≤ r0 ∧ r1 ≠ r0) := by omega
    rw [decide_eq_false h, decide_eq_false hns]

theorem kbc_fact_bounds_reject_inverted_and_self_disjoint (r : Int) :
    kbcFactBoundsValid 1 10 5 = false ∧
    kbcFactBoundsValid 4 0 0 = false ∧
    kbcFactBoundsValid 5 r r = false ∧
    kbcFactBoundsValid 7 (-1) 0 = false ∧
    kbcFactBoundsValid 99 0 0 = false := by
  constructor
  · decide
  constructor
  · decide
  constructor
  · change decide (0 ≤ r ∧ 0 ≤ r ∧ r ≠ r) = false
    exact decide_eq_false (by omega)
  constructor
  · decide
  · decide

theorem kbc_mem_fact_unknown_write_invalidates (factReg writeReg : Int) (disjoint : Bool)
    (h : factReg < 0 ∨ writeReg < 0 ∨ factReg = writeReg ∨ disjoint = false) :
    kbcMemFactInvalidatedByWrite factReg writeReg disjoint = true := by
  unfold kbcMemFactInvalidatedByWrite
  split
  · rfl
  · split
    · rfl
    · rename_i hnot1 hnot2
      cases disjoint
      · rfl
      · exfalso
        rcases h with h1 | h2 | h3 | h4
        · exact hnot1 (Or.inl h1)
        · exact hnot1 (Or.inr h2)
        · exact hnot2 h3
        · cases h4

theorem kbc_fact_cert_valid_roundtrip
    (hashFn : Nat → Nat → Int → Int → Nat)
    (fnIdx kindTag : Nat) (val0 val1 : Int)
    (hb : kbcFactBoundsValid kindTag val0 val1 = true) :
    verifyFactCert hashFn
      { magic := KBC_FACT_MAGIC
        fnIdx := fnIdx
        kindTag := kindTag
        val0 := val0
        val1 := val1
        sealedDigest := hashFn fnIdx kindTag val0 val1 } = true := by
  unfold verifyFactCert
  dsimp only
  rw [decide_eq_true rfl, hb, decide_eq_true rfl]
  rfl

theorem kbc_fact_cert_tamper_rejected
    (hashFn : Nat → Nat → Int → Int → Nat) (c : KbcFactCert)
    (htamper : c.magic ≠ KBC_FACT_MAGIC ∨
               kbcFactBoundsValid c.kindTag c.val0 c.val1 = false ∨
               c.sealedDigest ≠ hashFn c.fnIdx c.kindTag c.val0 c.val1) :
    verifyFactCert hashFn c = false := by
  unfold verifyFactCert
  rcases htamper with hbadm | hbadb | hbadd
  · rw [decide_eq_false hbadm]; rfl
  · rw [hbadb]; cases decide (c.magic = KBC_FACT_MAGIC) <;> rfl
  · rw [decide_eq_false hbadd]
    cases decide (c.magic = KBC_FACT_MAGIC) <;> cases kbcFactBoundsValid c.kindTag c.val0 c.val1 <;> rfl


-- Machine-checked `#print axioms` audit for all 275 theorems (0 custom axioms, 0 sorry)
#print axioms arch_tag_roundtrip
#print axioms arch_tag_injective
#print axioms arch_word_bytes_valid
#print axioms arch_stack_align_pow2
#print axioms arch_stack_align_pos
#print axioms arch_stack_align_divides_word
#print axioms arch_arg_reg_bounds
#print axioms arch_caller_callee_disjoint
#print axioms arch_ret_reg_valid
#print axioms arch_ret_reg_eq_slot0
#print axioms amd64AbiReg_in_bounds
#print axioms x86_32_abiReg_in_bounds
#print axioms arch_abi_reg_in_bounds
#print axioms arch_abi_reg_spill_none
#print axioms arch_abi_reg_caller_saved
#print axioms amd64AbiReg_injective
#print axioms arch_abi_reg_injective
#print axioms amd64_raw_arg_pos_roundtrip
#print axioms x86_32_raw_arg_pos_roundtrip
#print axioms arch_abi_arg_pos_roundtrip
#print axioms arch_x86_32_no_amd64_high_regs
#print axioms arch_distinct_abi_profiles
#print axioms alignUp_ge
#print axioms alignUp_mod_zero
#print axioms alignUp_fixed_of_mod_zero
#print axioms alignUp_idempotent
#print axioms alignUp_monotone
#print axioms alignUp_pos_of_pos
#print axioms slotAlloc_aligned
#print axioms slotAlloc_monotone
#print axioms layoutSlots_monotone
#print axioms layoutSlots_in_bounds
#print axioms layoutSlots_all_aligned
#print axioms layoutSlots_pairwise_disjoint
#print axioms abi0_params_rets_disjoint
#print axioms fpFrameBytes_invariants
#print axioms sub_aligned_mod_zero
#print axioms abi_call_preserves_stack_align
#print axioms abi_call_monotonic_stack_growth
#print axioms pseudoAddr_roundtrip
#print axioms pseudoOff_roundtrip
#print axioms pseudoAddr_injective
#print axioms fp_to_sp_left_inv
#print axioms fp_to_sp_right_inv
#print axioms fp_to_sp_injective
#print axioms fp_sp_retaddr_regions_disjoint
#print axioms fp_slot_valid_no_overflow
#print axioms pcRelTargetIdx_in_bounds
#print axioms pcRelTargetIdx_zero_self
#print axioms pcRelTargetIdx_oob_neg
#print axioms pcRelTargetIdx_oob_pos
#print axioms fallthroughTargetIdx_bounds
#print axioms endBlockTargetIdx_empty_none
#print axioms endBlockTargetIdx_nonempty
#print axioms resolveBranchTarget_preserves_bounds
#print axioms shiftClamp64_lt_64
#print axioms shiftClamp32_lt_32
#print axioms packP9RegMeta_roundtrip
#print axioms packP9RegMeta_injective
#print axioms packOpSpecMeta_roundtrip
#print axioms packOpSpecMeta_injective
#print axioms kirTy_tag_roundtrip
#print axioms kirTy_tag_injective
#print axioms kirTy_tag_lt_10
#print axioms kirTy_nonvoid_width_pos
#print axioms kirTy_width_valid_set
#print axioms kirTy_const_int_exact
#print axioms kbcBinOp_injective
#print axioms kbcBinOp_wrap_iff
#print axioms kbcIcmpPred_injective
#print axioms kbcFcmpPred_injective
#print axioms kbcMemOrder_injective
#print axioms kbcMemOrder_strict_chain
#print axioms kbcAtomicRmw_injective
#print axioms arch_kova_target_iff_64bit
#print axioms kbc_fn_idx_extern_in_bounds
#print axioms kbc_fn_idx_def_in_bounds
#print axioms kbc_fn_idx_extern_def_disjoint
#print axioms kbc_fn_idx_def_injective
#print axioms mapKbcId_neg_none
#print axioms mapKbcId_oob_none
#print axioms mapKbcId_some_in_bounds
#print axioms allocVal_disjoint_from_params
#print axioms allocVal_strict_mono
#print axioms allocVal_injective
#print axioms safeUdivDenom_ne_zero
#print axioms safeUdiv_zero_returns_fallback
#print axioms safeUdiv_nonzero_exact
#print axioms safeUrem_zero_returns_fallback
#print axioms safeUrem_nonzero_lt_denom
#print axioms safeSdivDenom_trap_free
#print axioms safeSdiv_zero_fallback
#print axioms safeSdiv_ovf_fallback
#print axioms scStatus_zero_iff_eq
#print axioms scStatus_one_iff_ne
#print axioms scStatus_bool_range
#print axioms packTextflags_roundtrip
#print axioms packTextflags_injective
#print axioms data_byte_index_safe
#print axioms data_total_size_covers_entry
#print axioms leByte_lt_256
#print axioms lePack2_roundtrip
#print axioms leByte_div_shift
#print axioms lePack4_roundtrip
#print axioms lePack8_roundtrip
#print axioms zext8_bounds
#print axioms zext16_bounds
#print axioms zext32_bounds
#print axioms zext8_idempotent
#print axioms zext16_idempotent
#print axioms zext32_idempotent
#print axioms zext8_then_zext16
#print axioms zext16_then_zext32
#print axioms zext8_then_zext32
#print axioms sext8_bounds
#print axioms sext16_bounds
#print axioms sext32_bounds
#print axioms sext8_nonneg_eq_zext8
#print axioms sext16_nonneg_eq_zext16
#print axioms sext32_nonneg_eq_zext32
#print axioms sext32_neg_iff_signbit
#print axioms amd64_write32_clears_upper32
#print axioms amd64_write32_indep_of_old
#print axioms amd64_write16_preserves_upper48
#print axioms amd64_write8_low_preserves_upper56
#print axioms amd64_write8_high_preserves_low8_and_upper48
#print axioms arm64_zr_write_discarded
#print axioms rv64_x0_write_discarded
#print axioms rv64_word_op_in_i32_range
#print axioms scaleFromShift_eq_pow2
#print axioms scaleFromShift_valid
#print axioms scaleFromShift_pos_le8
#print axioms scale_shift_roundtrip
#print axioms shift_scale_roundtrip
#print axioms adaptOperandScaleClamp_ge_one
#print axioms effAddr_zero_index
#print axioms effAddr_disp_additive
#print axioms effAddr_index_step
#print axioms effAddr_strict_mono_index
#print axioms effAddr_stride_disjoint
#print axioms effAddrNat_preserves_alignment
#print axioms arm64_preIndex_addr_eq_newBase
#print axioms arm64_postIndex_addr_eq_oldBase
#print axioms arm64_pre_post_same_final_base
#print axioms arm64_postIndex_roundtrip_undo
#print axioms arm64_ldp_stp_pair_disjoint
#print axioms arm64_ldp_stp_pair_aligned
#print axioms arm64_ldp_stp_total_span
#print axioms mem_access_within_region_no_overrun
#print axioms condFlagMask_lt_16
#print axioms condFlagMask_roundtrip
#print axioms condFlagMask_injective
#print axioms invertCond_involutive
#print axioms invertCond_ne_self
#print axioms evalCond_invert_exact
#print axioms evalCond_eq_iff
#print axioms evalCond_ne_iff
#print axioms evalCond_hi_implies_cs_and_ne
#print axioms evalCond_gt_implies_ge_and_ne
#print axioms evalCond_lt_ge_exclusive
#print axioms evalCond_lt_ge_exhaustive
#print axioms evalCond_hi_ls_partition
#print axioms evalCond_gt_le_partition
#print axioms arm64_amd64_carry_borrow_duality
#print axioms arm64_sub_ge_iff_carry_set
#print axioms amd64_sub_lt_iff_borrow_set
#print axioms arm64_fcmp_nan_sets_v_and_c
#print axioms arm64_fcmp_nan_not_eq_and_ne
#print axioms arm64_fcmp_nan_lt_false_and_gt_false
#print axioms arm64_fcmp_nan_ge_false_and_le_true
#print axioms arm64_fcmp_eq_sets_eq_ge_le
#print axioms arm64_fcmp_lt_sets_lt_le_mi
#print axioms arm64_fcmp_gt_sets_gt_ge_hi
#print axioms abi_prologue_epilogue_sp_roundtrip
#print axioms abi_prologue_preserves_alignment
#print axioms abi_callee_saved_never_arg_reg
#print axioms abi_callee_saved_never_ret_reg
#print axioms abi_amd64_bp_and_r12_r15_callee_saved
#print axioms abi_arm64_x19_x28_callee_saved
#print axioms abi_riscv64_s0_s1_s10_s11_callee_saved
#print axioms abi_x86_32_only_bp_callee_saved
#print axioms abi_arm32_r4_r11_callee_saved
#print axioms abi_arm64_frame_record_16_aligned
#print axioms callee_restore_exact
#print axioms callee_restore_preserves_unlisted
#print axioms spill_slot_offset_in_frame
#print axioms spill_slots_pairwise_disjoint
#print axioms insertionSort_nil
#print axioms insertSorted_length
#print axioms insertionSort_length
#print axioms insertSorted_head_le
#print axioms insertSorted_preserves_sorted
#print axioms insertionSort_sorted
#print axioms insertSorted_preserves_count
#print axioms insertionSort_preserves_count
#print axioms bitSlice_lt_pow2
#print axioms arm64_rd_lt_32
#print axioms arm64_rn_lt_32
#print axioms arm64_ra_lt_32
#print axioms arm64_rm_lt_32
#print axioms arm64_word_decode_never_rawWord
#print axioms arm64_word_decode_rank_strictly_decreases
#print axioms arm64_word_lowering_depth_le_one
#print axioms arm64_word_lowering_idempotent_after_one_step
#print axioms arm64_word_operands_roundtrip
#print axioms arm64_word_operands_injective
#print axioms amd64_rex_reg_lt_16
#print axioms amd64_rex_reg_roundtrip
#print axioms amd64_rex_reg_injective
#print axioms amd64_evex_reg_lt_32
#print axioms amd64_evex_reg_roundtrip
#print axioms kova_asm_arch_bridge_bijection
#print axioms adapt_data_val_kind_bijection
#print axioms target_cap_arch_bridge_roundtrip
#print axioms target_cap_arch_bridge_injective
#print axioms p9_feat_bits_exact_powers_of_two
#print axioms p9_def296_feat_bits_pairwise_distinct
#print axioms p9_x64_bitmanip_req_feat_code_exact
#print axioms p9_x64_bitmanip_req_feat_code_unknown_zero
#print axioms p9_def296_popcnt_independent_of_bmi1_lzcnt
#print axioms p9_def296_bmi1_independent_of_popcnt_lzcnt
#print axioms p9_def296_lzcnt_independent_of_popcnt_bmi1
#print axioms p9_def296_unknown_op_fails_closed
#print axioms p9_def296_v1_has_none_of_popcnt_bmi1_lzcnt
#print axioms p9_def296_v2_has_popcnt_only_not_bmi1_lzcnt
#print axioms p9_def296_v3_has_all_three_and_fma
#print axioms p9_def296_single_bit_mask_isolation
#print axioms p9_should_expand_tv_always_expands
#print axioms p9_should_expand_legacy_compat
#print axioms p9_should_expand_caps_enforced_iff_no_hw
#print axioms p9_def295_strict_forbids_contraction
#print axioms p9_def295_finite_only_forbids_contraction
#print axioms p9_def295_error_bound_forbids_contraction
#print axioms p9_def295_contract_allowed_requires_hw_fma
#print axioms p9_def295_contraction_iff_dual_gate
#print axioms p9_def295_single_rounding_iff_strict
#print axioms p9_select_lowering_path_native_iff
#print axioms p9_select_lowering_path_legalize_iff
#print axioms p9_select_lowering_path_reject_iff
#print axioms kbc_fact_kind_tag_roundtrip
#print axioms kbc_fact_kind_tag_injective
#print axioms kbc_fact_target_tag_roundtrip
#print axioms kbc_fact_evidence_tag_roundtrip
#print axioms kbc_v1_rejects_has_facts_flag
#print axioms kbc_v2_accepts_has_facts_flag
#print axioms kbc_v0_and_v3_rejected
#print axioms kbc_simd_flag_requires_v128_flag
#print axioms p9_kbc_emit_default_is_v1_no_facts
#print axioms p9_kbc_emit_optin_is_v2
#print axioms p9_kbc_emit_v1_v2_disjoint
#print axioms p9_zext_range_hi_covers_zext8
#print axioms p9_zext_range_hi_covers_zext16
#print axioms p9_zext_range_hi_covers_zext32
#print axioms p9_sext_range_covers_sext8
#print axioms p9_sext_range_covers_sext16
#print axioms p9_sext_range_covers_sext32
#print axioms p9_and_mask_range_nonneg_and_u32_bounded
#print axioms p9_fp_offset_fact_within_max_frame
#print axioms p9_nonzero_range_excludes_zero
#print axioms p9_nonzero_range_rejects_straddling_zero
#print axioms p9_nonzero_range_rejects_inverted
#print axioms intRange_intersect_sound
#print axioms intRange_subsumption_trans
#print axioms p9_narrow_i32_add_no_signed_overflow
#print axioms p9_narrow_i32_sub_no_signed_overflow
#print axioms p9_narrow_i32_mul_no_signed_overflow
#print axioms p9_f64_finite_rejects_inf_and_nan
#print axioms p9_f64_finite_accepts_zero_and_one
#print axioms kbc_finite_float_and_ulp_never_contract_fma
#print axioms p9_disjoint_slot_pair_irreflexive
#print axioms p9_disjoint_slot_pair_symmetric
#print axioms kbc_fact_bounds_reject_inverted_and_self_disjoint
#print axioms kbc_mem_fact_unknown_write_invalidates
#print axioms kbc_fact_cert_valid_roundtrip
#print axioms kbc_fact_cert_tamper_rejected

end P9IrMetatheory
