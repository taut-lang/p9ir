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

end P9IrMetatheory
