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
17. **Plan 9 Operand-Order Reversal & Non-Commutative Lowering Semantics (`amd64`/`arm64`/`arm`)**:
    - 2-op/3-op destination index bounds, wrapping `ADDQ`/`MULQ`/`SUBQ` algebra, `SUB` reversal & anti-symmetry, `MADD`/`MSUB` exact ordering, AMD64 vs ARM64 `CMP` polarity, and swapped-operand negative controls.
18. **32-Bit Zero-Extension (`amd64`/`arm64`) vs Sign-Extension (`riscv64`) & Sub-Register Semantics**:
    - `ADDL`/`SUBL`/`IMULL`/`XORL AX,AX` full-64 zeroing, low-8/high-8 disjointness, ARM64 `W`-write vs `ZR`, RV64 `W`-op sign extension, and missing-zext32 negative controls.
19. **Condition-Code Flag Polarity (`JEQ`/`JLT`/`JHI`/`JLO`), `TESTQ`/`BTQ` & Signed-vs-Unsigned Jump Separation**:
    - Exact 10-jump complement involution, `EFLAGS` exact equivalence to signed/unsigned 64-bit relations, `TESTQ` `CF=OF=0` invariants, `BTQ`/`BTSQ`/`BTRQ`/`BTCQ` bit operations, and signed-vs-unsigned jump divergence witnesses.
20. **Multi-Arch Shifted/Rotated Operand Decoding, ARM32 Barrel Shifter & Bitfields**:
    - Poison-free shift-range bounds, ARM32 saturating `SLL`/`SRL` & barrel carry-out, ARM64 `UBFX`/`BFI` bounds, `w`-bit `rotrNat`/`rotlNat` exact inverse, BMI2 `BZHIQ`, `REV16`/`REV32` byte-swap involutions, `RCLQ` mod-65 period, and negative controls.
21. **`CALL`/`RET`/`JMP` Control-Flow Conservation & Wasm Structured Depth**:
    - 6-arch `CALL`+`RET` SP/PC/depth conservation, tail-call `JMP` frame preservation, KIR terminator well-formedness, Wasm `Block`/`Loop`/`If`/`Else`/`End`/`Br` depth balance, and negative controls.
22. **Plan 9 `TEXT` Directives, Virtual `SP` vs Hardware `SP`, `NOSPLIT`/`NOFRAME` & `DATA`/`GLOBL` Span Disjointness**:
    - `NOSPLIT` (`StackLimit = 792`) single-frame & chain bounds, `NOFRAME` precondition, virtual↔hardware `SP` bijection, 3-way stack partition & `SB` isolation, `DATA`/`GLOBL` span disjointness & write commutativity, and negative controls.
23. **Vector (`SSE2`/`AVX2`/`AVX-512`/`NEON`/`SVE`/`RVV`/`WasmSIMD128`), Crypto (`VPTERNLOG`/`SHA3`) & Extended `TargetCaps`**:
    - 128/256/512-bit lane geometry, AVX-512 `K0..K7` zeroing/merging masks, `VPTERNLOG` `0x96`/`0xE8`/`0xCA` == `VEOR3`/`MAJ`/`CH`, extended ISA feature bit isolation, `DEF-295` single-vs-double rounding witness, and capability negative controls.
24. **Multi-Arch Atomic Operations (`LOCK`/`LSE`/`LL-SC`/`RV64A`) & Memory-Ordering Lattice Soundness**:
    - `CAS`/`XADD`/`XCHG`/`LL-SC` state-transition exactness, `KirMemOrder` partial order & join lattice, and failed-CAS / incomparable-order negative controls.
25. **Extended `.kbc v2 FACT` Soundness (`NonNull`, `Aligned`, `IntRange`, `NoSignedOverflow`) & KBC Wire Bijections**:
    - `NonNull` & `Aligned` transfer soundness, interval add/sub & narrow-i32 `NoSignedOverflow`, KBC `u16`-pair / header / `FACT`-wire roundtrip bijections, and tamper/overflow negative controls.
26. **Multi-Arch Raw Machine-Code Encode/Decode Bijections (`arm64`/`amd64`/`arm32`)**:
    - x86 ModRM/REX/EVEX bitfield pack/unpack bijections & reg-only decoder bounds, ARM32 4-bit register/cond packing, AArch64 `ADD #imm12` & `NOP`/`UDF #0` exactness, raw byte-stream length cap, and negative controls.
27. **Plan 9 ABI, 5-Arch Register-File, Clamped Stack-Frame & `Vec8` Invariants**:
    - Clamped local virtual-SP buffer bounds (`[129, 1048704]`), 5-arch slot counts, AMD64 `32x8` flat vector indexing bijection, `Vec8` array get/with laws, Wasm branch-depth & `vsp` stack safety, x87 circular stack mod-8 roundtrip, SVE VL=128 lane counts, and negative controls.
28. **Relocation Safety, Static Object Layout & Darwin `libc_*` SysV/ARM64 Argument Mapping**:
    - 4/8-byte relocation containment & pairwise disjointness, power-of-2 alignment rounding laws, SysV AMD64 6-arg & Darwin ARM64 8-arg register injectivity & SP/BP/LR isolation, and negative controls.
29. **`.kbc v2 FACT` Join Lattice, Memory-Version Invalidation & Section Header Bijection**:
    - Interval `IntRange` join lattice soundness/preservation (`NonNegative`, `NarrowI32`, `U32`, `NonZero`), `NonNull` & `Aligned` join soundness, memory-version aliasing invalidation vs disjoint preservation, section header bijection, and negative controls.
30. **IEEE-754 Bit-Exact Lowering (`F32`/`F64` Bitfields, Sign Ops, NaN/±0.0, Unordered Flags & `trunc_sat`)**:
    - `F64` (1/11/52) & `F32` (1/8/23) bitfield bijections, exhaustive 3-way `Finite`/`Inf`/`NaN` partition, `FABS`/`FNEG`/`FCOPYSIGN` algebraic involutions, ARM64 `FMAXD` vs AMD64 `MAXSD` NaN & `±0.0` divergence, `FCMPD`/`UCOMISD` unordered flag codes, `trunc_sat` clamping laws, and negative controls.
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

-- =========================================================================
-- 17. Plan 9 Operand-Order Reversal & Non-Commutative Lowering Semantics
--     (`arch/amd64/lower_amd64.taut`, `arch/arm64/lower_arm64.taut`, `arch/arm/lower_arm.taut`)
-- =========================================================================

/-- 32-bit and 64-bit unsigned moduli for Plan 9 modular arithmetic models. -/
def U32_MOD : Nat := 4294967296
def U64_MOD : Nat := 18446744073709551616
def I64_SIGN_BIT : Nat := 9223372036854775808

/-- Plan 9 destination operand index (`nops - 1` for 2..=6-operand ops; mirrors `p9_plan9_dst_operand_idx`). -/
def p9DstOperandIdx (nops : Nat) : Option Nat :=
  if 2 ≤ nops ∧ nops ≤ 6 then some (nops - 1) else none

/-- Plan 9 2-op wrapping 64-bit `ADDQ src, dst` -> `dst = (dst + src) mod 2^64`. -/
def p9EvalAddWrap64 (dst src : Nat) : Nat := (dst + src) % U64_MOD

/-- Plan 9 2-op wrapping 64-bit `MULQ src, dst` -> `dst = (dst * src) mod 2^64`. -/
def p9EvalMulWrap64 (dst src : Nat) : Nat := (dst * src) % U64_MOD

/-- Plan 9 2-op wrapping 64-bit `SUBQ src, dst` -> `dst = (dst - src) mod 2^64`. -/
def p9EvalSubWrap64 (dst src : Nat) : Nat :=
  (dst % U64_MOD + (U64_MOD - src % U64_MOD)) % U64_MOD

/-- Plan 9 3-op `SUB src1, src2, dst` -> `dst = src2 - src1` (exact operand-order reversal). -/
def p9EvalSub3 (src1 src2 : Int) : Int := src2 - src1

/-- ARM64 Plan 9 `MADD Rm, Ra, Rn, Rd` -> `Rd = Ra + Rn * Rm` (`Arm64MaddOrder`). -/
def p9EvalMadd (rm rn ra : Int) : Int := ra + rn * rm

/-- ARM64 Plan 9 `MSUB Rm, Ra, Rn, Rd` -> `Rd = Ra - Rn * Rm`. -/
def p9EvalMsub (rm rn ra : Int) : Int := ra - rn * rm

/-- AMD64 Plan 9 `CMPQ op0, op1` computes `op0 - op1` (opposite of AT&T `cmp src, dst`). -/
def amd64Plan9Cmp (op0 op1 : Int) : Int := op0 - op1

/-- ARM64 Plan 9 `CMP src, Rn` computes `Rn - src`. -/
def arm64Plan9Cmp (src rn : Int) : Int := rn - src

theorem p9_dst_operand_idx_2op :
    p9DstOperandIdx 2 = some 1 := rfl

theorem p9_dst_operand_idx_3op :
    p9DstOperandIdx 3 = some 2 := rfl

theorem p9_dst_operand_idx_bounds (n idx : Nat) (h : p9DstOperandIdx n = some idx) :
    idx < n ∧ 1 ≤ idx ∧ idx ≤ 5 := by
  unfold p9DstOperandIdx at h
  split at h
  · rename_i hcond; injection h with hi; omega
  · cases h

theorem p9_dst_operand_idx_invalid_none (n : Nat) (h : n < 2 ∨ 6 < n) :
    p9DstOperandIdx n = none := by
  unfold p9DstOperandIdx
  split
  · rename_i hcond; omega
  · rfl

theorem p9_addWrap64_comm (a b : Nat) :
    p9EvalAddWrap64 a b = p9EvalAddWrap64 b a := by
  unfold p9EvalAddWrap64; rw [Nat.add_comm]

theorem p9_mulWrap64_comm (a b : Nat) :
    p9EvalMulWrap64 a b = p9EvalMulWrap64 b a := by
  unfold p9EvalMulWrap64; rw [Nat.mul_comm]

theorem p9_addWrap64_assoc (a b c : Nat) :
    p9EvalAddWrap64 (p9EvalAddWrap64 a b) c = p9EvalAddWrap64 a (p9EvalAddWrap64 b c) := by
  unfold p9EvalAddWrap64 U64_MOD; omega

theorem p9_addWrap64_zero_right (a : Nat) (ha : a < U64_MOD) :
    p9EvalAddWrap64 a 0 = a := by
  unfold U64_MOD at ha
  unfold p9EvalAddWrap64 U64_MOD; omega

theorem p9_subWrap64_self_zero (a : Nat) :
    p9EvalSubWrap64 a a = 0 := by
  unfold p9EvalSubWrap64 U64_MOD; omega

theorem p9_subWrap64_zero_right (a : Nat) (ha : a < U64_MOD) :
    p9EvalSubWrap64 a 0 = a := by
  unfold U64_MOD at ha
  unfold p9EvalSubWrap64 U64_MOD; omega

theorem p9_subWrap64_addWrap64_cancel (a b : Nat) :
    p9EvalAddWrap64 (p9EvalSubWrap64 a b) b = a % U64_MOD := by
  unfold p9EvalAddWrap64 p9EvalSubWrap64 U64_MOD; omega

theorem p9_addWrap64_subWrap64_cancel (a b : Nat) :
    p9EvalSubWrap64 (p9EvalAddWrap64 a b) b = a % U64_MOD := by
  unfold p9EvalAddWrap64 p9EvalSubWrap64 U64_MOD; omega

theorem p9_sub3_exact_reversal (src1 src2 : Int) :
    p9EvalSub3 src1 src2 = src2 - src1 := rfl

theorem p9_sub3_antisym (a b : Int) :
    p9EvalSub3 a b = -(p9EvalSub3 b a) := by
  unfold p9EvalSub3; omega

theorem p9_sub3_zero_src1 (dst : Int) :
    p9EvalSub3 0 dst = dst := by
  unfold p9EvalSub3; omega

theorem p9_madd_zero_ra_eq_mul (rm rn : Int) :
    p9EvalMadd rm rn 0 = rn * rm := by
  unfold p9EvalMadd; omega

theorem p9_madd_msub_sum (rm rn ra : Int) :
    p9EvalMadd rm rn ra + p9EvalMsub rm rn ra = 2 * ra := by
  unfold p9EvalMadd p9EvalMsub; omega

theorem p9_madd_msub_diff (rm rn ra : Int) :
    p9EvalMadd rm rn ra - p9EvalMsub rm rn ra = 2 * (rn * rm) := by
  unfold p9EvalMadd p9EvalMsub; omega

theorem p9_amd64_vs_arm64_cmp_polarity (a b : Int) :
    amd64Plan9Cmp a b = -(arm64Plan9Cmp a b) := by
  unfold amd64Plan9Cmp arm64Plan9Cmp; omega

theorem p9_amd64_cmp_zero_iff_eq (a b : Int) :
    amd64Plan9Cmp a b = 0 ↔ a = b := by
  unfold amd64Plan9Cmp; omega

theorem p9_arm64_cmp_zero_iff_eq (a b : Int) :
    arm64Plan9Cmp a b = 0 ↔ a = b := by
  unfold arm64Plan9Cmp; omega

/-- Negative control: swapping operand order on non-commutative `SUBQ` diverges. -/
theorem p9_negctrl_sub_order_not_comm :
    p9EvalSubWrap64 10 3 ≠ p9EvalSubWrap64 3 10 := by
  decide

/-- Negative control: swapping Plan 9 3-op `SUB src1, src2, dst` operands diverges. -/
theorem p9_negctrl_sub3_swapped_diverges :
    p9EvalSub3 3 10 ≠ p9EvalSub3 10 3 := by
  decide

/-- Negative control: swapping Plan 9 `CMPQ` operands flips comparison sign polarity. -/
theorem p9_negctrl_cmp_swapped_flips_sign :
    amd64Plan9Cmp 2 5 < 0 ∧ 0 < amd64Plan9Cmp 5 2 := by
  decide

/-- Negative control: swapping `Ra` and `Rm` in ARM64 `MADD` diverges. -/
theorem p9_negctrl_madd_arg_swap_diverges :
    p9EvalMadd 2 3 10 ≠ p9EvalMadd 10 3 2 := by
  decide

-- =========================================================================
-- 18. 32-Bit Zero-Extension (`amd64`/`arm64`) vs Sign-Extension (`riscv64`)
--     & Sub-Register Write Semantics
-- =========================================================================

/-- AMD64 32-bit `ADDL` writes `(a + b) mod 2^32` and unconditionally zeroes bits `[32..63]`. -/
def amd64Op32Add (oldVal a b : Nat) : Nat :=
  amd64SubregWrite64 oldVal (a + b) 4 false

/-- AMD64 32-bit `SUBL` writes `(a - b) mod 2^32` and unconditionally zeroes bits `[32..63]`. -/
def amd64Op32Sub (oldVal a b : Nat) : Nat :=
  amd64SubregWrite64 oldVal (a % U32_MOD + (U32_MOD - b % U32_MOD)) 4 false

/-- AMD64 32-bit `IMULL` writes `(a * b) mod 2^32` and unconditionally zeroes bits `[32..63]`. -/
def amd64Op32Mul (oldVal a b : Nat) : Nat :=
  amd64SubregWrite64 oldVal (a * b) 4 false

/-- AMD64 canonical zeroing idiom `XORL AX, AX` zeroes the entire 64-bit register `RAX`. -/
def amd64Op32XorSelf (oldVal : Nat) : Nat :=
  amd64SubregWrite64 oldVal 0 4 false

/-- ARM64 32-bit `W`-register write (`MOVW`/`ADDW`/`SUBW`): zero-extends `[0..31]`, discards `ZR`. -/
def arm64Op32Write (regId newVal : Nat) : Nat :=
  if regId = 31 then 0 else newVal % U32_MOD

/-- RISC-V 64 32-bit `W`-op (`ADDW`/`SUBW`/`ADDIW`) sign-extends bit 31 across `[32..63]` as unsigned 64-bit word. -/
def rv64Op32ToU64 (v : Nat) : Nat :=
  let m := v % U32_MOD
  if m < 2147483648 then m else (U64_MOD - U32_MOD) + m

/-- Deliberately buggy 32-bit write model that preserves stale upper 32 bits (negative control). -/
def buggyWrite32PreserveUpper (oldVal newVal : Nat) : Nat :=
  (oldVal / U32_MOD) * U32_MOD + newVal % U32_MOD

/-- Mirror of `p9_zext32_upper_zero` (`core/kernels/opt_kernels.taut`). -/
def p9Zext32UpperZero (v : Nat) : Bool := decide (v < U32_MOD)

theorem amd64_addl_clears_upper32 (oldVal a b : Nat) :
    amd64Op32Add oldVal a b / U32_MOD = 0 := by
  change ((a + b) % 4294967296) / 4294967296 = 0; omega

theorem amd64_addl_lt_u32 (oldVal a b : Nat) :
    amd64Op32Add oldVal a b < U32_MOD := by
  change (a + b) % 4294967296 < 4294967296; omega

theorem amd64_addl_indep_of_old (o1 o2 a b : Nat) :
    amd64Op32Add o1 a b = amd64Op32Add o2 a b := rfl

theorem amd64_addl_comm (oldVal a b : Nat) :
    amd64Op32Add oldVal a b = amd64Op32Add oldVal b a := by
  change (a + b) % 4294967296 = (b + a) % 4294967296; rw [Nat.add_comm]

theorem amd64_subl_clears_upper32 (oldVal a b : Nat) :
    amd64Op32Sub oldVal a b / U32_MOD = 0 := by
  change ((a % 4294967296 + (4294967296 - b % 4294967296)) % 4294967296) / 4294967296 = 0; omega

theorem amd64_subl_self_zero (oldVal a : Nat) :
    amd64Op32Sub oldVal a a = 0 := by
  change (a % 4294967296 + (4294967296 - a % 4294967296)) % 4294967296 = 0; omega

theorem amd64_subl_addl_cancel (o1 o2 a b : Nat) :
    amd64Op32Add o2 (amd64Op32Sub o1 a b) b = a % U32_MOD := by
  change (((a % 4294967296 + (4294967296 - b % 4294967296)) % 4294967296) + b) % 4294967296 = a % 4294967296; omega

theorem amd64_mull_clears_upper32 (oldVal a b : Nat) :
    amd64Op32Mul oldVal a b / U32_MOD = 0 := by
  change ((a * b) % 4294967296) / 4294967296 = 0; omega

theorem amd64_xorl_self_clears_full_64 (oldVal : Nat) :
    amd64Op32XorSelf oldVal = 0 := rfl

theorem amd64_write64_replaces_all (o1 o2 v : Nat) :
    amd64SubregWrite64 o1 v 8 false = amd64SubregWrite64 o2 v 8 false := rfl

theorem amd64_write64_lt_u64 (oldVal v : Nat) :
    amd64SubregWrite64 oldVal v 8 false < U64_MOD := by
  change v % 18446744073709551616 < 18446744073709551616; omega

theorem amd64_write8_low_then_high_disjoint (oldVal lo hi : Nat) :
    let w1 := amd64SubregWrite64 oldVal lo 1 false
    let w2 := amd64SubregWrite64 w1 hi 1 true
    w2 % 256 = lo % 256 ∧
    (w2 / 256) % 256 = hi % 256 ∧
    w2 / 65536 = oldVal / 65536 := by
  dsimp only
  have h1 := amd64_write8_low_preserves_upper56 oldVal lo
  have h2 := amd64_write8_high_preserves_low8_and_upper48 (amd64SubregWrite64 oldVal lo 1 false) hi
  have hdiv1 : amd64SubregWrite64 oldVal lo 1 false / 65536 = (amd64SubregWrite64 oldVal lo 1 false / 256) / 256 := by
    rw [Nat.div_div_eq_div_mul]
  have hdiv2 : oldVal / 65536 = (oldVal / 256) / 256 := by
    rw [Nat.div_div_eq_div_mul]
  have hhi : amd64SubregWrite64 oldVal lo 1 false / 65536 = oldVal / 65536 := by
    rw [hdiv1, h1.1, ← hdiv2]
  exact ⟨by rw [h2.1, h1.2], h2.2.1, by rw [h2.2.2, hhi]⟩

theorem amd64_write16_twice_last_wins (oldVal v1 v2 : Nat) :
    amd64SubregWrite64 (amd64SubregWrite64 oldVal v1 2 false) v2 2 false =
      amd64SubregWrite64 oldVal v2 2 false := by
  change (((oldVal / 65536) * 65536 + v1 % 65536) / 65536) * 65536 + v2 % 65536 =
         (oldVal / 65536) * 65536 + v2 % 65536
  omega

theorem arm64_write32_clears_upper32 (r v : Nat) :
    arm64Op32Write r v / U32_MOD = 0 := by
  unfold arm64Op32Write U32_MOD; split <;> omega

theorem arm64_write32_zr_always_zero (v : Nat) :
    arm64Op32Write 31 v = 0 := rfl

theorem arm64_write32_non_zr_eq_zext32 (r v : Nat) (hne : r ≠ 31) :
    arm64Op32Write r v = zext32 v := by
  unfold arm64Op32Write zext32 U32_MOD
  split
  · exfalso; exact hne (by assumption)
  · rfl

theorem rv64_op32_nonneg_eq_zext32 (v : Nat) (h : v % U32_MOD < 2147483648) :
    rv64Op32ToU64 v = zext32 v := by
  unfold U32_MOD at h
  unfold rv64Op32ToU64 zext32 U32_MOD
  dsimp only
  split
  · rfl
  · omega

theorem rv64_op32_neg_sets_upper32_ones (v : Nat) (h : 2147483648 ≤ v % U32_MOD) :
    rv64Op32ToU64 v / U32_MOD = 4294967295 := by
  unfold U32_MOD at h
  unfold rv64Op32ToU64 U32_MOD U64_MOD
  dsimp only
  split
  · omega
  · omega

theorem rv64_op32_preserves_low32 (v : Nat) :
    rv64Op32ToU64 v % U32_MOD = v % U32_MOD := by
  unfold rv64Op32ToU64 U32_MOD U64_MOD
  dsimp only
  split <;> omega

theorem rv64_op32_lt_u64 (v : Nat) :
    rv64Op32ToU64 v < U64_MOD := by
  unfold rv64Op32ToU64 U32_MOD U64_MOD
  dsimp only
  split <;> omega

theorem p9_zext32_upper_zero_iff (v : Nat) :
    p9Zext32UpperZero v = true ↔ v / U32_MOD = 0 := by
  unfold p9Zext32UpperZero U32_MOD
  constructor
  · intro h; have hlt := of_decide_eq_true h; omega
  · intro h; exact decide_eq_true (by omega)

theorem sext32_low32_roundtrip (v : Nat) :
    (sext32 v + (U32_MOD : Int)).toNat % U32_MOD = v % U32_MOD := by
  unfold sext32 U32_MOD
  dsimp only
  split <;> omega

/-- Negative control: omitting 32-bit zero-extension on AMD64 leaks stale upper 32 bits. -/
theorem p9_negctrl_missing_zext32_leaks_upper :
    buggyWrite32PreserveUpper U32_MOD 7 ≠ amd64SubregWrite64 U32_MOD 7 4 false := by
  decide

/-- Negative control: AMD64 32-bit zero-ext diverges from RISC-V 64 32-bit sign-ext when bit 31 = 1. -/
theorem p9_negctrl_amd64_vs_rv64_op32_diverge_on_signbit :
    amd64SubregWrite64 0 2147483648 4 false ≠ rv64Op32ToU64 2147483648 := by
  decide

/-- Negative control: 16-bit AMD64 partial write preserves upper 48 bits (does NOT zero-extend like 32-bit). -/
theorem p9_negctrl_amd64_write16_keeps_stale_upper :
    amd64SubregWrite64 131072 5 2 false ≠ 5 := by
  decide

-- =========================================================================
-- 19. Condition-Code Flag Polarity (`JEQ`/`JLT`/`JHI`/`JLO`), `TESTQ`/`BTQ`
--     & Signed-vs-Unsigned Jump Separation (`arch/amd64/lower_amd64.taut`)
-- =========================================================================

/-- Two's-complement 64-bit signed interpretation of unsigned 64-bit word. -/
def signed64 (u : Nat) : Int :=
  let m := u % U64_MOD
  if m < I64_SIGN_BIT then (m : Int) else (m : Int) - (U64_MOD : Int)

/-- Plan 9 AMD64/386 conditional jump mnemonics (signed vs unsigned). -/
inductive P9JumpKind where
  | jeq | jne | jlt | jle | jgt | jge | jhi | jhs | jlo | jls
  deriving DecidableEq

/-- Exact complement of every Plan 9 conditional jump mnemonic. -/
def invertJump : P9JumpKind → P9JumpKind
  | .jeq => .jne | .jne => .jeq
  | .jlt => .jge | .jge => .jlt
  | .jle => .jgt | .jgt => .jle
  | .jhi => .jls | .jls => .jhi
  | .jhs => .jlo | .jlo => .jhs

/-- Exact AMD64 `EFLAGS` evaluation (where `f.c` is x86 borrow `CF = 1` iff `a <u b`). -/
def evalAmd64Jump (jk : P9JumpKind) (f : CondFlags) : Bool :=
  match jk with
  | .jeq => f.z
  | .jne => !f.z
  | .jlo => f.c
  | .jhs => !f.c
  | .jls => f.c || f.z
  | .jhi => !f.c && !f.z
  | .jlt => f.n != f.v
  | .jge => f.n == f.v
  | .jle => f.z || (f.n != f.v)
  | .jgt => !f.z && (f.n == f.v)

/-- Exact AMD64 `CMPQ a, b` (`a - b`) flag computation (`SF`, `ZF`, `CF`, `OF`). -/
def amd64CmpFlags64 (a b : Nat) : CondFlags :=
  let ua := a % U64_MOD
  let ub := b % U64_MOD
  let diff := (ua + (U64_MOD - ub)) % U64_MOD
  let sf := decide (I64_SIGN_BIT ≤ diff)
  let slt := decide (signed64 a < signed64 b)
  { n := sf
    z := decide (ua = ub)
    c := decide (ua < ub)
    v := sf != slt }

/-- Exact AMD64 `TESTQ a, a` flag computation (`CF = 0`, `OF = 0`). -/
def amd64TestFlags64 (a : Nat) : CondFlags :=
  { n := decide (I64_SIGN_BIT ≤ a % U64_MOD)
    z := decide (a % U64_MOD = 0)
    c := false
    v := false }

/-- Single-bit read/set/reset/complement models for AMD64 `BTQ`/`BTSQ`/`BTRQ`/`BTCQ`. -/
def bitGet64 (x idx : Nat) : Bool :=
  (x / 2 ^ (idx % 64)) % 2 == 1

def bitSet64 (x idx : Nat) : Nat :=
  let k := idx % 64
  if bitGet64 x k then x else x + 2 ^ k

def bitReset64 (x idx : Nat) : Nat :=
  let k := idx % 64
  if bitGet64 x k then x - 2 ^ k else x

def bitComp64 (x idx : Nat) : Nat :=
  let k := idx % 64
  if bitGet64 x k then x - 2 ^ k else x + 2 ^ k

theorem invertJump_involutive (j : P9JumpKind) :
    invertJump (invertJump j) = j := by
  cases j <;> rfl

theorem invertJump_ne_self (j : P9JumpKind) :
    invertJump j ≠ j := by
  cases j <;> intro h <;> cases h

theorem evalAmd64Jump_invert_exact (j : P9JumpKind) (f : CondFlags) :
    evalAmd64Jump (invertJump j) f = !(evalAmd64Jump j f) := by
  cases f with
  | mk n z c v =>
    cases j <;> cases n <;> cases z <;> cases c <;> cases v <;> rfl

theorem signed64_bounds (u : Nat) :
    INT64_MIN ≤ signed64 u ∧ signed64 u ≤ 9223372036854775807 := by
  unfold signed64 INT64_MIN I64_SIGN_BIT U64_MOD
  dsimp only; split <;> omega

theorem signed64_nonneg_iff (u : Nat) :
    0 ≤ signed64 u ↔ u % U64_MOD < I64_SIGN_BIT := by
  unfold signed64 I64_SIGN_BIT U64_MOD
  dsimp only; split <;> omega

theorem signed64_eq_iff_u64_eq (a b : Nat) :
    signed64 a = signed64 b ↔ a % U64_MOD = b % U64_MOD := by
  unfold signed64 I64_SIGN_BIT U64_MOD
  dsimp only; split <;> split <;> omega

theorem amd64_jeq_iff_eq (a b : Nat) :
    evalAmd64Jump .jeq (amd64CmpFlags64 a b) = true ↔ a % U64_MOD = b % U64_MOD := by
  unfold evalAmd64Jump amd64CmpFlags64
  dsimp only
  constructor
  · intro h; exact of_decide_eq_true h
  · intro h; exact decide_eq_true h

theorem amd64_jne_iff_ne (a b : Nat) :
    evalAmd64Jump .jne (amd64CmpFlags64 a b) = true ↔ a % U64_MOD ≠ b % U64_MOD := by
  unfold evalAmd64Jump amd64CmpFlags64
  dsimp only
  by_cases h : a % U64_MOD = b % U64_MOD
  · rw [decide_eq_true h]; constructor <;> intro hc <;> first | cases hc | exact (hc h).elim
  · rw [decide_eq_false h]; constructor <;> intro _ <;> first | exact h | rfl

theorem amd64_jlo_iff_ult (a b : Nat) :
    evalAmd64Jump .jlo (amd64CmpFlags64 a b) = true ↔ a % U64_MOD < b % U64_MOD := by
  unfold evalAmd64Jump amd64CmpFlags64
  dsimp only
  constructor
  · intro h; exact of_decide_eq_true h
  · intro h; exact decide_eq_true h

theorem amd64_jhs_iff_uge (a b : Nat) :
    evalAmd64Jump .jhs (amd64CmpFlags64 a b) = true ↔ b % U64_MOD ≤ a % U64_MOD := by
  unfold evalAmd64Jump amd64CmpFlags64
  dsimp only
  by_cases h : a % U64_MOD < b % U64_MOD
  · rw [decide_eq_true h]; constructor <;> intro hc <;> first | cases hc | omega
  · rw [decide_eq_false h]; constructor <;> intro _ <;> first | omega | rfl

theorem amd64_jhi_iff_ugt (a b : Nat) :
    evalAmd64Jump .jhi (amd64CmpFlags64 a b) = true ↔ b % U64_MOD < a % U64_MOD := by
  unfold evalAmd64Jump amd64CmpFlags64
  dsimp only
  by_cases hlt : a % U64_MOD < b % U64_MOD
  · rw [decide_eq_true hlt]; constructor <;> intro hc <;> first | cases hc | omega
  · by_cases heq : a % U64_MOD = b % U64_MOD
    · rw [decide_eq_false hlt, decide_eq_true heq]; constructor <;> intro hc <;> first | cases hc | omega
    · rw [decide_eq_false hlt, decide_eq_false heq]; constructor <;> intro _ <;> first | omega | rfl

theorem amd64_jls_iff_ule (a b : Nat) :
    evalAmd64Jump .jls (amd64CmpFlags64 a b) = true ↔ a % U64_MOD ≤ b % U64_MOD := by
  unfold evalAmd64Jump amd64CmpFlags64
  dsimp only
  by_cases hlt : a % U64_MOD < b % U64_MOD
  · rw [decide_eq_true hlt]; constructor <;> intro _ <;> first | omega | rfl
  · by_cases heq : a % U64_MOD = b % U64_MOD
    · rw [decide_eq_false hlt, decide_eq_true heq]; constructor <;> intro _ <;> first | omega | rfl
    · rw [decide_eq_false hlt, decide_eq_false heq]; constructor <;> intro hc <;> first | cases hc | omega

theorem amd64_jlt_iff_slt (a b : Nat) :
    evalAmd64Jump .jlt (amd64CmpFlags64 a b) = true ↔ signed64 a < signed64 b := by
  unfold evalAmd64Jump amd64CmpFlags64
  dsimp only
  cases hsf : decide (I64_SIGN_BIT ≤ (a % U64_MOD + (U64_MOD - b % U64_MOD)) % U64_MOD) <;>
  cases hslt : decide (signed64 a < signed64 b)
  · constructor <;> intro h
    · cases h
    · exfalso; exact (of_decide_eq_false hslt) h
  · constructor <;> intro _
    · exact of_decide_eq_true hslt
    · rfl
  · constructor <;> intro h
    · cases h
    · exfalso; exact (of_decide_eq_false hslt) h
  · constructor <;> intro _
    · exact of_decide_eq_true hslt
    · rfl

theorem amd64_jge_iff_sge (a b : Nat) :
    evalAmd64Jump .jge (amd64CmpFlags64 a b) = true ↔ signed64 b ≤ signed64 a := by
  have hinv : evalAmd64Jump .jge (amd64CmpFlags64 a b) = !(evalAmd64Jump .jlt (amd64CmpFlags64 a b)) :=
    evalAmd64Jump_invert_exact .jlt (amd64CmpFlags64 a b)
  have hlt := amd64_jlt_iff_slt a b
  cases hj : evalAmd64Jump .jlt (amd64CmpFlags64 a b)
  · rw [hj] at hinv
    have hnot : ¬ (signed64 a < signed64 b) := by
      intro h; have ht := hlt.mpr h; rw [hj] at ht; cases ht
    constructor
    · intro _; omega
    · intro _; exact hinv
  · rw [hj] at hinv
    have hs : signed64 a < signed64 b := hlt.mp hj
    constructor
    · intro hg; rw [hinv] at hg; cases hg
    · intro hge; omega

theorem amd64_jgt_iff_sgt (a b : Nat) :
    evalAmd64Jump .jgt (amd64CmpFlags64 a b) = true ↔ signed64 b < signed64 a := by
  have hge := amd64_jge_iff_sge a b
  have heq := amd64_jeq_iff_eq a b
  have hseq := signed64_eq_iff_u64_eq a b
  change (!((amd64CmpFlags64 a b).z) && ((amd64CmpFlags64 a b).n == (amd64CmpFlags64 a b).v)) = true ↔
         signed64 b < signed64 a
  cases hz : (amd64CmpFlags64 a b).z <;> cases hnv : ((amd64CmpFlags64 a b).n == (amd64CmpFlags64 a b).v)
  · have hnotge : ¬ (signed64 b ≤ signed64 a) := by
      intro h; have ht := hge.mpr h; change ((amd64CmpFlags64 a b).n == (amd64CmpFlags64 a b).v) = true at ht
      rw [hnv] at ht; cases ht
    constructor <;> intro h <;> first | cases h | omega
  · have hle : signed64 b ≤ signed64 a := hge.mp hnv
    have hne : signed64 a ≠ signed64 b := by
      intro h; have h1 := hseq.mp h; have h2 := heq.mpr h1; change (amd64CmpFlags64 a b).z = true at h2
      rw [hz] at h2; cases h2
    constructor <;> intro _ <;> first | omega | rfl
  · have h1 : a % U64_MOD = b % U64_MOD := heq.mp hz
    have h2 : signed64 a = signed64 b := hseq.mpr h1
    constructor <;> intro h <;> first | cases h | omega
  · have h1 : a % U64_MOD = b % U64_MOD := heq.mp hz
    have h2 : signed64 a = signed64 b := hseq.mpr h1
    constructor <;> intro h <;> first | cases h | omega

theorem amd64_jle_iff_sle (a b : Nat) :
    evalAmd64Jump .jle (amd64CmpFlags64 a b) = true ↔ signed64 a ≤ signed64 b := by
  have hinv : evalAmd64Jump .jle (amd64CmpFlags64 a b) = !(evalAmd64Jump .jgt (amd64CmpFlags64 a b)) :=
    evalAmd64Jump_invert_exact .jgt (amd64CmpFlags64 a b)
  have hgt := amd64_jgt_iff_sgt a b
  cases hj : evalAmd64Jump .jgt (amd64CmpFlags64 a b)
  · rw [hj] at hinv
    have hnot : ¬ (signed64 b < signed64 a) := by
      intro h; have ht := hgt.mpr h; rw [hj] at ht; cases ht
    constructor
    · intro _; omega
    · intro _; exact hinv
  · rw [hj] at hinv
    have hs : signed64 b < signed64 a := hgt.mp hj
    constructor
    · intro hle; rw [hinv] at hle; cases hle
    · intro hle; omega

theorem amd64_test_clears_cf_of (a : Nat) :
    (amd64TestFlags64 a).c = false ∧ (amd64TestFlags64 a).v = false :=
  ⟨rfl, rfl⟩

theorem amd64_test_jlt_iff_neg (a : Nat) :
    evalAmd64Jump .jlt (amd64TestFlags64 a) = true ↔ signed64 a < 0 := by
  unfold evalAmd64Jump amd64TestFlags64 signed64 I64_SIGN_BIT U64_MOD
  dsimp only
  by_cases h : 9223372036854775808 ≤ a % 18446744073709551616
  · rw [decide_eq_true h]
    split
    · omega
    · constructor <;> intro _ <;> first | omega | rfl
  · rw [decide_eq_false h]
    split
    · constructor <;> intro hc <;> first | cases hc | omega
    · omega

theorem amd64_test_jgt_iff_pos (a : Nat) :
    evalAmd64Jump .jgt (amd64TestFlags64 a) = true ↔ 0 < signed64 a := by
  unfold evalAmd64Jump amd64TestFlags64 signed64 I64_SIGN_BIT U64_MOD
  dsimp only
  by_cases hz : a % 18446744073709551616 = 0
  · rw [decide_eq_true hz]
    split <;> constructor <;> intro hc <;> first | cases hc | omega
  · by_cases hn : 9223372036854775808 ≤ a % 18446744073709551616
    · rw [decide_eq_false hz, decide_eq_true hn]
      split <;> constructor <;> intro hc <;> first | cases hc | omega
    · rw [decide_eq_false hz, decide_eq_false hn]
      split
      · constructor <;> intro _ <;> first | omega | rfl
      · omega

theorem amd64_test_jeq_iff_zero (a : Nat) :
    evalAmd64Jump .jeq (amd64TestFlags64 a) = true ↔ a % U64_MOD = 0 := by
  unfold evalAmd64Jump amd64TestFlags64
  dsimp only
  constructor
  · intro h; exact of_decide_eq_true h
  · intro h; exact decide_eq_true h

theorem bit_add_pow_flips (x k : Nat) (h0 : (x / 2 ^ k) % 2 = 0) :
    ((x + 2 ^ k) / 2 ^ k) % 2 = 1 := by
  have hpos : 0 < 2 ^ k := Nat.two_pow_pos k
  have hdiv : (x + 2 ^ k) / 2 ^ k = x / 2 ^ k + 1 := by
    rw [Nat.add_div_right x hpos]
  rw [hdiv]; omega

theorem bit_sub_pow_flips (x k : Nat) (h1 : (x / 2 ^ k) % 2 = 1) :
    ((x - 2 ^ k) / 2 ^ k) % 2 = 0 := by
  have hpos : 0 < 2 ^ k := Nat.two_pow_pos k
  have hne : x / 2 ^ k ≠ 0 := by
    intro hz; rw [hz] at h1; cases h1
  have hq : 1 ≤ x / 2 ^ k := Nat.pos_of_ne_zero hne
  have hge : 2 ^ k ≤ x := by
    have hdm := Nat.div_add_mod x (2 ^ k)
    have hm : 2 ^ k * 1 ≤ 2 ^ k * (x / 2 ^ k) := Nat.mul_le_mul_left (2 ^ k) hq
    omega
  have hdiv : (x - 2 ^ k + 2 ^ k) / 2 ^ k = (x - 2 ^ k) / 2 ^ k + 1 :=
    Nat.add_div_right (x - 2 ^ k) hpos
  rw [Nat.sub_add_cancel hge] at hdiv
  omega

theorem amd64_bt_set_reads_true (x i : Nat) :
    bitGet64 (bitSet64 x i) i = true := by
  unfold bitSet64 bitGet64
  dsimp only
  have hmod : (i % 64) % 64 = i % 64 := Nat.mod_mod_of_dvd i (by decide : 64 ∣ 64)
  rw [hmod]
  cases hb : ((x / 2 ^ (i % 64)) % 2 == 1)
  · have h0 : (x / 2 ^ (i % 64)) % 2 = 0 := by
      have hne : (x / 2 ^ (i % 64)) % 2 ≠ 1 := by
        intro heq; rw [heq] at hb; cases hb
      omega
    change (((x + 2 ^ (i % 64)) / 2 ^ (i % 64)) % 2 == 1) = true
    rw [bit_add_pow_flips x (i % 64) h0]; rfl
  · change ((x / 2 ^ (i % 64)) % 2 == 1) = true
    exact hb

theorem amd64_bt_reset_reads_false (x i : Nat) :
    bitGet64 (bitReset64 x i) i = false := by
  unfold bitReset64 bitGet64
  dsimp only
  have hmod : (i % 64) % 64 = i % 64 := Nat.mod_mod_of_dvd i (by decide : 64 ∣ 64)
  rw [hmod]
  cases hb : ((x / 2 ^ (i % 64)) % 2 == 1)
  · change ((x / 2 ^ (i % 64)) % 2 == 1) = false
    exact hb
  · have h1 : (x / 2 ^ (i % 64)) % 2 = 1 := by
      cases hval : (x / 2 ^ (i % 64)) % 2
      · rw [hval] at hb; cases hb
      · rename_i m
        have hlt : (x / 2 ^ (i % 64)) % 2 < 2 := Nat.mod_lt _ (by decide)
        omega
    change (((x - 2 ^ (i % 64)) / 2 ^ (i % 64)) % 2 == 1) = false
    rw [bit_sub_pow_flips x (i % 64) h1]; rfl

theorem amd64_bt_comp_flips (x i : Nat) :
    bitGet64 (bitComp64 x i) i = !(bitGet64 x i) := by
  unfold bitComp64 bitGet64
  dsimp only
  have hmod : (i % 64) % 64 = i % 64 := Nat.mod_mod_of_dvd i (by decide : 64 ∣ 64)
  rw [hmod]
  cases hb : ((x / 2 ^ (i % 64)) % 2 == 1)
  · have h0 : (x / 2 ^ (i % 64)) % 2 = 0 := by
      have hne : (x / 2 ^ (i % 64)) % 2 ≠ 1 := by
        intro heq; rw [heq] at hb; cases hb
      omega
    change (((x + 2 ^ (i % 64)) / 2 ^ (i % 64)) % 2 == 1) = !false
    rw [bit_add_pow_flips x (i % 64) h0]; rfl
  · have h1 : (x / 2 ^ (i % 64)) % 2 = 1 := by
      cases hval : (x / 2 ^ (i % 64)) % 2
      · rw [hval] at hb; cases hb
      · rename_i m
        have hlt : (x / 2 ^ (i % 64)) % 2 < 2 := Nat.mod_lt _ (by decide)
        omega
    change (((x - 2 ^ (i % 64)) / 2 ^ (i % 64)) % 2 == 1) = !true
    rw [bit_sub_pow_flips x (i % 64) h1]; rfl

/-- Negative control: signed `JLT` vs unsigned `JLO` diverge on `0xFFFFFFFFFFFFFFFF` (`-1`) vs `0`. -/
theorem p9_negctrl_signed_vs_unsigned_jlt_jlo_diverge :
    evalAmd64Jump .jlt (amd64CmpFlags64 18446744073709551615 0) = true ∧
    evalAmd64Jump .jlo (amd64CmpFlags64 18446744073709551615 0) = false := by
  decide

/-- Negative control: signed `JGT` vs unsigned `JHI` diverge on `0xFFFFFFFFFFFFFFFF` (`-1`) vs `0`. -/
theorem p9_negctrl_signed_vs_unsigned_jgt_jhi_diverge :
    evalAmd64Jump .jgt (amd64CmpFlags64 18446744073709551615 0) = false ∧
    evalAmd64Jump .jhi (amd64CmpFlags64 18446744073709551615 0) = true := by
  decide

-- =========================================================================
-- 20. Multi-Arch Shifted/Rotated Operand Decoding, ARM32 Barrel Shifter
--     & Bitfield Extraction/Insertion (`arch/{arm,arm64,amd64,riscv64}/`)
-- =========================================================================

/-- Mirror of `p9_shift_range_valid` (`core/kernels/opt_kernels.taut`). -/
def p9ShiftRangeValid (bw sh : Nat) : Bool :=
  decide ((bw = 32 ∧ sh < 32) ∨ (bw = 64 ∧ sh < 64))

/-- ARM32 saturating register left shift (`SLL Rs, Rn, Rd`: `Rs[7:0] ≥ 32 => 0`). -/
def arm32SllSat (x sh : Nat) : Nat :=
  let s := sh % 256
  if 32 ≤ s then 0 else ((x % U32_MOD) * 2 ^ s) % U32_MOD

/-- ARM32 saturating logical right shift (`SRL Rs, Rn, Rd`: `Rs[7:0] ≥ 32 => 0`). -/
def arm32SrlSat (x sh : Nat) : Nat :=
  let s := sh % 256
  if 32 ≤ s then 0 else (x % U32_MOD) / 2 ^ s

/-- ARM32 barrel shifter carry-out for `LSL #sh` (`sh = 0` preserves `cin`, `1..32` yields bit `32 - sh`). -/
def arm32BarrelLslCarry (x sh : Nat) (cin : Bool) : Bool :=
  if sh = 0 then cin
  else if sh ≤ 32 then ((x % U32_MOD) / 2 ^ (32 - sh)) % 2 == 1
  else false

/-- ARM32 barrel shifter carry-out for `LSR #sh` (`sh = 0` preserves `cin`, `1..32` yields bit `sh - 1`). -/
def arm32BarrelLsrCarry (x sh : Nat) (cin : Bool) : Bool :=
  if sh = 0 then cin
  else if sh ≤ 32 then ((x % U32_MOD) / 2 ^ (sh - 1)) % 2 == 1
  else false

/-- ARM32 barrel shifter carry-out for `ROR #sh` (`sh = 0` preserves `cin`). -/
def arm32BarrelRorCarry (x sh : Nat) (cin : Bool) : Bool :=
  if sh = 0 then cin
  else ((x % U32_MOD) / 2 ^ ((sh - 1) % 32)) % 2 == 1

/-- ARM64 `UBFX` / `UBFXW` unsigned bitfield extraction. -/
def ubfx (x lsb width : Nat) : Nat := bitSlice x lsb width

/-- ARM64 `BFI` / `BFXIL` / `SBFIZ` / `UBFX` bitfield parameter validity (`width > 0 ∧ lsb + width ≤ bw`). -/
def bfiValid (bw lsb width : Nat) : Bool :=
  decide (0 < width ∧ lsb + width ≤ bw)

/-- Exact `w`-bit right rotation (`ROR` / `RORX` / `EXTR x, x, k` / `I64Rotr`). -/
def rotrNat (w x k : Nat) : Nat :=
  let s := k % w
  let m := x % 2 ^ w
  (m / 2 ^ s) + (m % 2 ^ s) * 2 ^ (w - s)

/-- Exact `w`-bit left rotation (`ROL` / `I64Rotl`). -/
def rotlNat (w x k : Nat) : Nat :=
  let s := k % w
  if s = 0 then x % 2 ^ w else rotrNat w x (w - s)

/-- AMD64 BMI2 `BZHIQ` zero-high-bits starting at bit `n[7:0]`. -/
def bzhi64 (x n : Nat) : Nat :=
  let k := n % 256
  if 64 ≤ k then x % U64_MOD else (x % U64_MOD) % 2 ^ k

/-- Byte-swap 16-bit (`REV16` / `ROLW $8`) and 32-bit (`REV` / `BSWAPL`). -/
def revBytes2 (v : Nat) : Nat :=
  leByte v 1 + 256 * leByte v 0

def revBytes4 (v : Nat) : Nat :=
  leByte v 3 + 256 * leByte v 2 + 65536 * leByte v 1 + 16777216 * leByte v 0

/-- AMD64 64-bit `RCLQ` / `RCRQ` 65-bit rotate-through-carry periodicity (`cnt mod 65`). -/
def rclPeriod65 (cnt : Nat) : Nat := cnt % 65

theorem p9_shift_range_valid_32_iff (sh : Nat) :
    p9ShiftRangeValid 32 sh = true ↔ sh < 32 := by
  unfold p9ShiftRangeValid
  constructor
  · intro h; have hp := of_decide_eq_true h; omega
  · intro h; exact decide_eq_true (Or.inl ⟨rfl, h⟩)

theorem p9_shift_range_valid_64_iff (sh : Nat) :
    p9ShiftRangeValid 64 sh = true ↔ sh < 64 := by
  unfold p9ShiftRangeValid
  constructor
  · intro h; have hp := of_decide_eq_true h; omega
  · intro h; exact decide_eq_true (Or.inr ⟨rfl, h⟩)

theorem p9_shift_range_valid_bad_width_false (bw sh : Nat) (h32 : bw ≠ 32) (h64 : bw ≠ 64) :
    p9ShiftRangeValid bw sh = false := by
  unfold p9ShiftRangeValid
  exact decide_eq_false (by omega)

theorem arm32_sll_sat_ge32_zero (x sh : Nat) (h : 32 ≤ sh % 256) :
    arm32SllSat x sh = 0 := by
  unfold arm32SllSat; dsimp only
  split
  · rfl
  · omega

theorem arm32_srl_sat_ge32_zero (x sh : Nat) (h : 32 ≤ sh % 256) :
    arm32SrlSat x sh = 0 := by
  unfold arm32SrlSat; dsimp only
  split
  · rfl
  · omega

theorem arm32_sll_sat_zero_id (x : Nat) :
    arm32SllSat x 0 = x % U32_MOD := by
  change ((x % 4294967296) * 1) % 4294967296 = x % 4294967296; omega

theorem arm32_srl_sat_zero_id (x : Nat) :
    arm32SrlSat x 0 = x % U32_MOD := by
  change (x % 4294967296) / 1 = x % 4294967296; omega

theorem arm32_sll_sat_lt_u32 (x sh : Nat) :
    arm32SllSat x sh < U32_MOD := by
  unfold arm32SllSat U32_MOD; dsimp only
  split <;> omega

theorem arm32_srl_sat_lt_u32 (x sh : Nat) :
    arm32SrlSat x sh < U32_MOD := by
  unfold arm32SrlSat U32_MOD; dsimp only
  split
  · decide
  · have hlt : x % 4294967296 < 4294967296 := Nat.mod_lt x (by decide)
    have hle : (x % 4294967296) / 2 ^ (sh % 256) ≤ x % 4294967296 := Nat.div_le_self _ _
    omega

theorem arm32_barrel_lsl_carry_zero_preserves_cin (x : Nat) (cin : Bool) :
    arm32BarrelLslCarry x 0 cin = cin := rfl

theorem arm32_barrel_lsr_carry_zero_preserves_cin (x : Nat) (cin : Bool) :
    arm32BarrelLsrCarry x 0 cin = cin := rfl

theorem arm32_barrel_ror_carry_zero_preserves_cin (x : Nat) (cin : Bool) :
    arm32BarrelRorCarry x 0 cin = cin := rfl

theorem arm32_barrel_lsl_carry_gt32_false (x sh : Nat) (cin : Bool) (h : 32 < sh) :
    arm32BarrelLslCarry x sh cin = false := by
  unfold arm32BarrelLslCarry
  split
  · omega
  · split
    · omega
    · rfl

theorem arm32_barrel_lsr_carry_gt32_false (x sh : Nat) (cin : Bool) (h : 32 < sh) :
    arm32BarrelLsrCarry x sh cin = false := by
  unfold arm32BarrelLsrCarry
  split
  · omega
  · split
    · omega
    · rfl

theorem arm64_ubfx_lt_pow2 (x lsb width : Nat) :
    ubfx x lsb width < 2 ^ width :=
  bitSlice_lt_pow2 x lsb width

theorem arm64_bfi_valid_bounds (bw lsb width : Nat) (h : bfiValid bw lsb width = true) :
    0 < width ∧ lsb + width ≤ bw :=
  of_decide_eq_true h

theorem arm64_bfi_zero_width_rejected (bw lsb : Nat) :
    bfiValid bw lsb 0 = false := by
  unfold bfiValid; exact decide_eq_false (by omega)

theorem arm64_bfi_overflow_rejected (bw lsb width : Nat) (h : bw < lsb + width) :
    bfiValid bw lsb width = false := by
  unfold bfiValid; exact decide_eq_false (by omega)

theorem rotrNat_zero_id (w x : Nat) (_hw : 0 < w) :
    rotrNat w x 0 = x % 2 ^ w := by
  unfold rotrNat
  dsimp only
  rw [Nat.zero_mod, Nat.pow_zero, Nat.div_one, Nat.mod_one, Nat.zero_mul, Nat.add_zero]

theorem rotrNat_lt_pow2 (w x k : Nat) (hw : 0 < w) :
    rotrNat w x k < 2 ^ w := by
  unfold rotrNat
  dsimp only
  have hs : k % w < w := Nat.mod_lt k hw
  have hsplit : w = k % w + (w - k % w) := by omega
  have hpow : 2 ^ w = 2 ^ (k % w) * 2 ^ (w - k % w) := by
    conv => lhs; rw [hsplit]
    exact Nat.pow_add 2 (k % w) (w - k % w)
  have hp1 : 0 < 2 ^ (k % w) := Nat.two_pow_pos (k % w)
  have hp2 : 0 < 2 ^ (w - k % w) := Nat.two_pow_pos (w - k % w)
  have hm : x % 2 ^ w < 2 ^ (k % w) * 2 ^ (w - k % w) := by
    rw [← hpow]; exact Nat.mod_lt x (Nat.two_pow_pos w)
  have hdiv : (x % 2 ^ w) / 2 ^ (k % w) < 2 ^ (w - k % w) := by
    exact Nat.div_lt_of_lt_mul hm
  have hrem : (x % 2 ^ w) % 2 ^ (k % w) < 2 ^ (k % w) := Nat.mod_lt _ hp1
  have hle : (x % 2 ^ w) % 2 ^ (k % w) + 1 ≤ 2 ^ (k % w) := by omega
  have hmul : ((x % 2 ^ w) % 2 ^ (k % w) + 1) * 2 ^ (w - k % w) ≤ 2 ^ (k % w) * 2 ^ (w - k % w) :=
    Nat.mul_le_mul_right (2 ^ (w - k % w)) hle
  rw [Nat.add_mul, Nat.one_mul, ← hpow] at hmul
  have hlt1 : (x % 2 ^ w) / 2 ^ (k % w) + (x % 2 ^ w) % 2 ^ (k % w) * 2 ^ (w - k % w) <
      (x % 2 ^ w) % 2 ^ (k % w) * 2 ^ (w - k % w) + 2 ^ (w - k % w) := by omega
  exact Nat.lt_of_lt_of_le hlt1 hmul

theorem rotrNat_rotlNat_cancel (w x k : Nat) (hw : 0 < w) :
    rotrNat w (rotlNat w x k) k = x % 2 ^ w := by
  unfold rotlNat
  dsimp only
  split
  · rename_i hs0
    unfold rotrNat; dsimp only
    rw [hs0, Nat.pow_zero, Nat.div_one, Nat.mod_one, Nat.zero_mul, Nat.add_zero,
        Nat.mod_eq_of_lt (Nat.mod_lt x (Nat.two_pow_pos w))]
  · rename_i hsne
    have hlt : k % w < w := Nat.mod_lt k hw
    have hpos_s : 0 < k % w := by omega
    have hws_lt : w - k % w < w := by omega
    have hrotr_lt : rotrNat w x (w - k % w) < 2 ^ w := rotrNat_lt_pow2 w x (w - k % w) hw
    have hmod_id : rotrNat w x (w - k % w) % 2 ^ w = rotrNat w x (w - k % w) := Nat.mod_eq_of_lt hrotr_lt
    change (rotrNat w x (w - k % w) % 2 ^ w) / 2 ^ (k % w) +
           (rotrNat w x (w - k % w) % 2 ^ w) % 2 ^ (k % w) * 2 ^ (w - k % w) = x % 2 ^ w
    rw [hmod_id]
    unfold rotrNat
    dsimp only
    have hws_mod : (w - k % w) % w = w - k % w := Nat.mod_eq_of_lt hws_lt
    rw [hws_mod]
    have hsub_sub : w - (w - k % w) = k % w := by omega
    rw [hsub_sub]
    have hdiv_lt : (x % 2 ^ w) / 2 ^ (w - k % w) < 2 ^ (k % w) := by
      have hpow : 2 ^ w = 2 ^ (w - k % w) * 2 ^ (k % w) := by
        have hsum : w = (w - k % w) + k % w := by omega
        conv => lhs; rw [hsum]
        exact Nat.pow_add 2 (w - k % w) (k % w)
      have hm : x % 2 ^ w < 2 ^ (w - k % w) * 2 ^ (k % w) := by
        rw [← hpow]; exact Nat.mod_lt x (Nat.two_pow_pos w)
      exact Nat.div_lt_of_lt_mul hm
    have hq_eq : ((x % 2 ^ w) / 2 ^ (w - k % w) + ((x % 2 ^ w) % 2 ^ (w - k % w)) * 2 ^ (k % w)) / 2 ^ (k % w) =
        (x % 2 ^ w) % 2 ^ (w - k % w) := by
      rw [Nat.add_mul_div_right _ _ (Nat.two_pow_pos (k % w)), Nat.div_eq_of_lt hdiv_lt, Nat.zero_add]
    have hr_eq : ((x % 2 ^ w) / 2 ^ (w - k % w) + ((x % 2 ^ w) % 2 ^ (w - k % w)) * 2 ^ (k % w)) % 2 ^ (k % w) =
        (x % 2 ^ w) / 2 ^ (w - k % w) := by
      rw [Nat.add_mul_mod_self_right, Nat.mod_eq_of_lt hdiv_lt]
    rw [hq_eq, hr_eq, Nat.mul_comm ((x % 2 ^ w) / 2 ^ (w - k % w)) (2 ^ (w - k % w)), Nat.add_comm]
    exact Nat.div_add_mod (x % 2 ^ w) (2 ^ (w - k % w))

theorem bmi2_bzhi64_ge64_preserves (x n : Nat) (h : 64 ≤ n % 256) :
    bzhi64 x n = x % U64_MOD := by
  unfold bzhi64; dsimp only
  split
  · rfl
  · omega

theorem bmi2_bzhi64_lt64_bounded (x n : Nat) (h : n % 256 < 64) :
    bzhi64 x n < 2 ^ (n % 256) := by
  unfold bzhi64; dsimp only
  split
  · omega
  · exact Nat.mod_lt _ (Nat.two_pow_pos (n % 256))

theorem bmi2_bzhi64_zero_is_zero (x : Nat) :
    bzhi64 x 0 = 0 := by
  change (x % 18446744073709551616) % 1 = 0; omega

theorem revBytes2_involutive (v : Nat) :
    revBytes2 (revBytes2 v) = v % 65536 := by
  have hb0 : leByte v 0 < 256 := leByte_lt_256 v 0
  have hb1 : leByte v 1 < 256 := leByte_lt_256 v 1
  have hr0 : leByte (revBytes2 v) 0 = leByte v 1 := by
    change ((leByte v 1 + 256 * leByte v 0) / 1) % 256 = leByte v 1
    rw [Nat.div_one]; omega
  have hr1 : leByte (revBytes2 v) 1 = leByte v 0 := by
    change ((leByte v 1 + 256 * leByte v 0) / 256) % 256 = leByte v 0
    omega
  change leByte (revBytes2 v) 1 + 256 * leByte (revBytes2 v) 0 = v % 65536
  rw [hr1, hr0]
  exact lePack2_roundtrip v

theorem revBytes4_involutive (v : Nat) :
    revBytes4 (revBytes4 v) = v % U32_MOD := by
  have hb0 : leByte v 0 < 256 := leByte_lt_256 v 0
  have hb1 : leByte v 1 < 256 := leByte_lt_256 v 1
  have hb2 : leByte v 2 < 256 := leByte_lt_256 v 2
  have hb3 : leByte v 3 < 256 := leByte_lt_256 v 3
  have hr0 : leByte (revBytes4 v) 0 = leByte v 3 := by
    change ((leByte v 3 + 256 * leByte v 2 + 65536 * leByte v 1 + 16777216 * leByte v 0) / 1) % 256 = leByte v 3
    rw [Nat.div_one]; omega
  have hr1 : leByte (revBytes4 v) 1 = leByte v 2 := by
    change ((leByte v 3 + 256 * leByte v 2 + 65536 * leByte v 1 + 16777216 * leByte v 0) / 256) % 256 = leByte v 2
    omega
  have hr2 : leByte (revBytes4 v) 2 = leByte v 1 := by
    change ((leByte v 3 + 256 * leByte v 2 + 65536 * leByte v 1 + 16777216 * leByte v 0) / 65536) % 256 = leByte v 1
    omega
  have hr3 : leByte (revBytes4 v) 3 = leByte v 0 := by
    change ((leByte v 3 + 256 * leByte v 2 + 65536 * leByte v 1 + 16777216 * leByte v 0) / 16777216) % 256 = leByte v 0
    omega
  change leByte (revBytes4 v) 3 + 256 * leByte (revBytes4 v) 2 + 65536 * leByte (revBytes4 v) 1 +
         16777216 * leByte (revBytes4 v) 0 = v % 4294967296
  rw [hr3, hr2, hr1, hr0]
  exact lePack4_roundtrip v

theorem amd64_rcl_period65_lt_65 (cnt : Nat) :
    rclPeriod65 cnt < 65 :=
  Nat.mod_lt cnt (by decide)

/-- Negative control: ARM32 saturating `SLL $32` yields `0`, diverging from `% 32` masked shift (`1`). -/
theorem p9_negctrl_arm32_sat_shift_differs_from_masked :
    arm32SllSat 1 32 ≠ (1 * 2 ^ (32 % 32)) % U32_MOD ∧
    p9ShiftRangeValid 64 64 = false ∧
    p9ShiftRangeValid 32 32 = false := by
  decide

-- =========================================================================
-- 21. `CALL`/`RET`/`JMP` Control-Flow Conservation & Wasm Structured Depth
--     (`core/branch_cfg.taut`, `core/darwin_libc.taut`, `arch/wasm/lower_wasm.taut`)
-- =========================================================================

/-- Abstract interprocedural call-stack machine state across all 6 architectures. -/
structure CallState where
  sp       : Nat
  pc       : Nat
  depth    : Nat
  retStack : List Nat
  deriving DecidableEq

/-- Returns `true` iff `CALL` pushes return address on the stack (`amd64`/`x86_32`), vs link register (`LR`/`RA`). -/
def archCallPushesStack : Arch → Bool
  | .amd64 | .x86_32 => true
  | .arm64 | .riscv64 | .arm32 | .wasm => false

/-- Architectural `CALL` / `BL` step. -/
def archStepCall (a : Arch) (st : CallState) (calleePc : Nat) : CallState :=
  { sp := if archCallPushesStack a then st.sp - wordBytes a else st.sp
    pc := calleePc
    depth := st.depth + 1
    retStack := (st.pc + 1) :: st.retStack }

/-- Architectural `RET` step (fails closed with `none` on empty return stack). -/
def archStepRet (a : Arch) (st : CallState) : Option CallState :=
  match st.retStack with
  | [] => none
  | retPc :: rest =>
    some { sp := if archCallPushesStack a then st.sp + wordBytes a else st.sp
           pc := retPc
           depth := st.depth - 1
           retStack := rest }

/-- Tail-call `JMP` / `B` / Darwin `tailcall` step: updates `pc` only, preserving `sp`/`depth`/`retStack`. -/
def archStepTailJmp (st : CallState) (targetPc : Nat) : CallState :=
  { st with pc := targetPc }

/-- Deliberately buggy tail-call lowering that pushes a return frame (negative control). -/
def buggyTailJmpPush (a : Arch) (st : CallState) (targetPc : Nat) : CallState :=
  archStepCall a st targetPc

/-- Closed KIR block terminator enum mirroring `core/kir_ir.taut`. -/
inductive KirTermKind where
  | unterminated | jmp | br | ret | tailcall | trap
  deriving DecidableEq

/-- Well-formedness of a KIR basic-block terminator against `nBlocks`. -/
def kirTermValid (nBlocks : Nat) (k : KirTermKind) (b0 b1 : Nat) : Bool :=
  match k with
  | .unterminated => false
  | .jmp          => decide (b0 < nBlocks)
  | .br           => decide (b0 < nBlocks ∧ b1 < nBlocks)
  | .ret          => true
  | .tailcall     => true
  | .trap         => true

/-- Wasm structured control-flow stack operations (`arch/wasm/lower_wasm.taut`). -/
inductive WasmCtrlOp where
  | enterBlock | enterLoop | enterIf | elseOp | endOp | brOp (target : Nat)
  deriving DecidableEq

/-- Wasm structured control nesting-depth transition (fails closed on underflow / OOB `br`). -/
def wasmCtrlStep (depth : Nat) : WasmCtrlOp → Option Nat
  | .enterBlock | .enterLoop | .enterIf => some (depth + 1)
  | .elseOp => if 0 < depth then some depth else none
  | .endOp  => if 0 < depth then some (depth - 1) else none
  | .brOp target => if target < depth then some depth else none

theorem call_ret_roundtrip_sp_pc_depth (a : Arch) (st : CallState) (callee : Nat)
    (hsp : wordBytes a ≤ st.sp) :
    archStepRet a (archStepCall a st callee) = some { st with pc := st.pc + 1 } := by
  cases st with
  | mk sp pc depth retStack =>
    have hd : depth + 1 - 1 = depth := by omega
    cases a
    · change some (CallState.mk sp (pc + 1) (depth + 1 - 1) retStack) = some (CallState.mk sp (pc + 1) depth retStack)
      rw [hd]
    · unfold wordBytes at hsp; dsimp only at hsp
      have h1 : sp - 8 + 8 = sp := by omega
      change some (CallState.mk (sp - 8 + 8) (pc + 1) (depth + 1 - 1) retStack) = some (CallState.mk sp (pc + 1) depth retStack)
      rw [h1, hd]
    · unfold wordBytes at hsp; dsimp only at hsp
      have h1 : sp - 4 + 4 = sp := by omega
      change some (CallState.mk (sp - 4 + 4) (pc + 1) (depth + 1 - 1) retStack) = some (CallState.mk sp (pc + 1) depth retStack)
      rw [h1, hd]
    · change some (CallState.mk sp (pc + 1) (depth + 1 - 1) retStack) = some (CallState.mk sp (pc + 1) depth retStack)
      rw [hd]
    · change some (CallState.mk sp (pc + 1) (depth + 1 - 1) retStack) = some (CallState.mk sp (pc + 1) depth retStack)
      rw [hd]
    · change some (CallState.mk sp (pc + 1) (depth + 1 - 1) retStack) = some (CallState.mk sp (pc + 1) depth retStack)
      rw [hd]

theorem call_increments_depth (a : Arch) (st : CallState) (callee : Nat) :
    (archStepCall a st callee).depth = st.depth + 1 := rfl

theorem call_stack_arch_decrements_sp (a : Arch) (st : CallState) (callee : Nat)
    (hstk : a = .amd64 ∨ a = .x86_32) (hsp : wordBytes a ≤ st.sp) :
    (archStepCall a st callee).sp < st.sp := by
  rcases hstk with rfl | rfl
  · change 8 ≤ st.sp at hsp; change st.sp - 8 < st.sp; omega
  · change 4 ≤ st.sp at hsp; change st.sp - 4 < st.sp; omega

theorem call_lr_arch_preserves_sp (a : Arch) (st : CallState) (callee : Nat)
    (hlr : a = .arm64 ∨ a = .riscv64 ∨ a = .arm32 ∨ a = .wasm) :
    (archStepCall a st callee).sp = st.sp := by
  rcases hlr with rfl | rfl | rfl | rfl <;> rfl

theorem ret_empty_stack_fails_closed (a : Arch) (s p d : Nat) :
    archStepRet a { sp := s, pc := p, depth := d, retStack := [] } = none := rfl

theorem tailjmp_preserves_sp_depth_retstack (st : CallState) (tgt : Nat) :
    (archStepTailJmp st tgt).sp = st.sp ∧
    (archStepTailJmp st tgt).depth = st.depth ∧
    (archStepTailJmp st tgt).retStack = st.retStack :=
  ⟨rfl, rfl, rfl⟩

theorem tailjmp_sets_target_pc (st : CallState) (tgt : Nat) :
    (archStepTailJmp st tgt).pc = tgt := rfl

theorem tailjmp_followed_by_ret_returns_to_original_caller (a : Arch) (st : CallState) (callee tailTgt : Nat)
    (hsp : wordBytes a ≤ st.sp) :
    archStepRet a (archStepTailJmp (archStepCall a st callee) tailTgt) = some { st with pc := st.pc + 1 } :=
  call_ret_roundtrip_sp_pc_depth a st tailTgt hsp

theorem nested_two_calls_ret_ret_roundtrip (a : Arch) (st : CallState) (c1 c2 : Nat)
    (hsp : 2 * wordBytes a ≤ st.sp) :
    let s1 := archStepCall a st c1
    let s2 := archStepCall a s1 c2
    (match archStepRet a s2 with
     | some s1' => archStepRet a s1'
     | none => none) = some { st with pc := st.pc + 1 } := by
  dsimp only
  have hsp1 : wordBytes a ≤ (archStepCall a st c1).sp := by
    cases a
    · change 2 * 8 ≤ st.sp at hsp; change 8 ≤ st.sp; omega
    · change 2 * 8 ≤ st.sp at hsp; change 8 ≤ st.sp - 8; omega
    · change 2 * 4 ≤ st.sp at hsp; change 4 ≤ st.sp - 4; omega
    · change 2 * 8 ≤ st.sp at hsp; change 8 ≤ st.sp; omega
    · change 2 * 4 ≤ st.sp at hsp; change 4 ≤ st.sp; omega
    · change 2 * 8 ≤ st.sp at hsp; change 8 ≤ st.sp; omega
  have hstep1 := call_ret_roundtrip_sp_pc_depth a (archStepCall a st c1) c2 hsp1
  rw [hstep1]
  have hsp0 : wordBytes a ≤ st.sp := by
    have hwb := arch_word_bytes_valid a
    rcases hwb with h4 | h8 <;> omega
  exact call_ret_roundtrip_sp_pc_depth a st (c1 + 1) hsp0

theorem kirTerm_unterminated_invalid (nb b0 b1 : Nat) :
    kirTermValid nb .unterminated b0 b1 = false := rfl

theorem kirTerm_jmp_valid_iff (nb b0 b1 : Nat) :
    kirTermValid nb .jmp b0 b1 = true ↔ b0 < nb := by
  unfold kirTermValid
  constructor
  · intro h; exact of_decide_eq_true h
  · intro h; exact decide_eq_true h

theorem kirTerm_br_valid_iff (nb b0 b1 : Nat) :
    kirTermValid nb .br b0 b1 = true ↔ b0 < nb ∧ b1 < nb := by
  unfold kirTermValid
  constructor
  · intro h; exact of_decide_eq_true h
  · intro h; exact decide_eq_true h

theorem kirTerm_ret_always_valid (nb b0 b1 : Nat) :
    kirTermValid nb .ret b0 b1 = true := rfl

theorem kirTerm_tailcall_always_valid (nb b0 b1 : Nat) :
    kirTermValid nb .tailcall b0 b1 = true := rfl

theorem kirTerm_trap_always_valid (nb b0 b1 : Nat) :
    kirTermValid nb .trap b0 b1 = true := rfl

theorem kirTerm_jmp_oob_rejected (nb b0 b1 : Nat) (h : nb ≤ b0) :
    kirTermValid nb .jmp b0 b1 = false := by
  unfold kirTermValid; exact decide_eq_false (by omega)

theorem kirTerm_br_oob_rejected (nb b0 b1 : Nat) (h : nb ≤ b0 ∨ nb ≤ b1) :
    kirTermValid nb .br b0 b1 = false := by
  unfold kirTermValid; exact decide_eq_false (by omega)

theorem wasm_enter_end_balanced (d : Nat) :
    (match wasmCtrlStep d .enterBlock with | some d1 => wasmCtrlStep d1 .endOp | none => none) = some d := by
  change (if 0 < d + 1 then some (d + 1 - 1) else none) = some d
  split
  · exact congrArg some (by omega)
  · omega

theorem wasm_loop_end_balanced (d : Nat) :
    (match wasmCtrlStep d .enterLoop with | some d1 => wasmCtrlStep d1 .endOp | none => none) = some d := by
  change (if 0 < d + 1 then some (d + 1 - 1) else none) = some d
  split
  · exact congrArg some (by omega)
  · omega

theorem wasm_if_else_end_balanced (d : Nat) :
    (match wasmCtrlStep d .enterIf with
     | some d1 => match wasmCtrlStep d1 .elseOp with
       | some d2 => wasmCtrlStep d2 .endOp
       | none => none
     | none => none) = some d := by
  have h1 : wasmCtrlStep (d + 1) .elseOp = some (d + 1) := by
    change (if 0 < d + 1 then some (d + 1) else none) = some (d + 1)
    split
    · rfl
    · omega
  change (match wasmCtrlStep (d + 1) .elseOp with | some d2 => wasmCtrlStep d2 .endOp | none => none) = some d
  rw [h1]
  change (if 0 < d + 1 then some (d + 1 - 1) else none) = some d
  split
  · exact congrArg some (by omega)
  · omega

theorem wasm_br_valid_iff_lt_depth (d target : Nat) :
    wasmCtrlStep d (.brOp target) = some d ↔ target < d := by
  change (if target < d then some d else none) = some d ↔ target < d
  split
  · rename_i hlt; exact ⟨fun _ => hlt, fun _ => rfl⟩
  · rename_i hge
    constructor
    · intro h; cases h
    · intro h; exfalso; exact hge h

theorem wasm_end_at_zero_fails_closed :
    wasmCtrlStep 0 .endOp = none := rfl

theorem wasm_else_at_zero_fails_closed :
    wasmCtrlStep 0 .elseOp = none := rfl

theorem wasm_br_oob_fails_closed (d target : Nat) (h : d ≤ target) :
    wasmCtrlStep d (.brOp target) = none := by
  change (if target < d then some d else none) = none
  split
  · omega
  · rfl

/-- Negative control: erroneously pushing a return frame on `JMP` tailcall corrupts `SP` and call depth. -/
theorem p9_negctrl_buggy_tailjmp_corrupts_sp_and_depth :
    let st : CallState := { sp := 128, pc := 10, depth := 1, retStack := [5] }
    (buggyTailJmpPush .amd64 st 42).sp ≠ st.sp ∧
    (buggyTailJmpPush .amd64 st 42).depth ≠ st.depth := by
  decide

/-- Negative control: an unbalanced `CALL` without matching `RET` strictly increases call depth. -/
theorem p9_negctrl_unbalanced_call_leaks_depth (a : Arch) (st : CallState) (callee : Nat) :
    (archStepCall a st callee).depth ≠ st.depth := by
  unfold archStepCall; dsimp only; omega

-- =========================================================================
-- 22. Plan 9 `TEXT` Directives, Virtual `SP` vs Hardware `SP`, `NOSPLIT`/`NOFRAME`
--     & `DATA`/`GLOBL` Span Disjointness (`core/abi.taut`, `core/kernels/opt_kernels.taut`)
-- =========================================================================

/-- Go runtime `NOSPLIT` single-frame ceiling (`StackLimit = 792`, mirrors `P9_NOSPLIT_STACK_LIMIT`). -/
def GO_NOSPLIT_LIMIT : Nat := 792
def GO_STACK_SMALL : Nat := 128

/-- Mirror of `p9_nosplit_frame_ok` (`core/kernels/opt_kernels.taut`). -/
def nosplitFrameOk (frameBytes : Nat) : Bool := decide (frameBytes ≤ GO_NOSPLIT_LIMIT)

/-- Mirror of `p9_noframe_valid` (`core/kernels/opt_kernels.taut`). -/
def noframeValid (frameBytes : Nat) (isLeaf : Bool) : Bool :=
  decide (frameBytes = 0) && isLeaf

/-- Total hardware stack frame allocation for `TEXT ·f(SB), flags, $frameBytes-argSize`. -/
def hwFrameSize (a : Arch) (frameBytes : Nat) (isNoframe : Bool) : Nat :=
  if isNoframe then 0 else alignUp (frameBytes + wordBytes a) (stackAlignBytes a)

/-- Bijection between Plan 9 virtual `SP` local offset `sym-k(SP)` and hardware `SP` offset. -/
def p9VirtSpLocalToHw (hwFrame localNegOff : Nat) : Nat := hwFrame - localNegOff
def p9HwToVirtSpLocal (hwFrame hwOff : Nat) : Nat := hwFrame - hwOff

/-- Mirror of `p9_data_spans_disjoint` (`core/kernels/opt_kernels.taut`). -/
def dataSpansDisjoint (o1 w1 o2 w2 : Nat) : Bool :=
  decide (o1 + w1 ≤ o2 ∨ o2 + w2 ≤ o1)

/-- Mirror of `p9_data_within_globl` (`core/kernels/opt_kernels.taut`). -/
def dataWithinGlobl (off width globlSize : Nat) : Bool :=
  decide (0 < width ∧ off + width ≤ globlSize)

/-- Byte-level memory write of span `[off, off + width)` with value `val`. -/
def memWriteSpan (mem : Nat → Nat) (off width val : Nat) : Nat → Nat :=
  fun i => if decide (off ≤ i ∧ i < off + width) then val else mem i

/-- Checked signed frame offset admissibility (rejecting negative offsets). -/
def validTextFrameOff (off : Int) : Bool :=
  decide (0 ≤ off ∧ off ≤ (MAX_FP_OFFSET : Int))

theorem p9_nosplit_frame_ok_iff (f : Nat) :
    nosplitFrameOk f = true ↔ f ≤ GO_NOSPLIT_LIMIT := by
  unfold nosplitFrameOk
  constructor
  · intro h; exact of_decide_eq_true h
  · intro h; exact decide_eq_true h

theorem p9_nosplit_zero_frame_ok :
    nosplitFrameOk 0 = true := by
  decide

theorem p9_nosplit_stack_small_ok :
    nosplitFrameOk GO_STACK_SMALL = true := by
  decide

theorem p9_nosplit_chain_sum_safe (f1 f2 : Nat) (h : f1 + f2 ≤ GO_NOSPLIT_LIMIT) :
    nosplitFrameOk f1 = true ∧ nosplitFrameOk f2 = true ∧ nosplitFrameOk (f1 + f2) = true := by
  unfold nosplitFrameOk
  exact ⟨decide_eq_true (by omega), decide_eq_true (by omega), decide_eq_true h⟩

theorem p9_noframe_valid_iff (f : Nat) (leaf : Bool) :
    noframeValid f leaf = true ↔ f = 0 ∧ leaf = true := by
  unfold noframeValid
  cases leaf
  · constructor
    · intro h
      cases hd : decide (f = 0)
      · rw [hd] at h; cases h
      · rw [hd] at h; cases h
    · intro h; have h2 := h.2; cases h2
  · constructor
    · intro h
      cases hd : decide (f = 0)
      · rw [hd] at h; cases h
      · exact ⟨of_decide_eq_true hd, rfl⟩
    · intro h; rw [decide_eq_true h.1]; rfl

theorem p9_hwFrameSize_noframe_zero (a : Arch) (f : Nat) :
    hwFrameSize a f true = 0 := rfl

theorem p9_hwFrameSize_aligned (a : Arch) (f : Nat) (nf : Bool) :
    hwFrameSize a f nf % stackAlignBytes a = 0 := by
  cases nf
  · exact alignUp_mod_zero (f + wordBytes a) (stackAlignBytes a) (arch_stack_align_pos a)
  · exact Nat.zero_mod (stackAlignBytes a)

theorem p9_hwFrameSize_covers_frame_and_lr (a : Arch) (f : Nat) :
    f + wordBytes a ≤ hwFrameSize a f false :=
  alignUp_ge (f + wordBytes a) (stackAlignBytes a)

theorem p9_virt_sp_hw_sp_left_inv (hwFrame localNegOff : Nat) (h : localNegOff ≤ hwFrame) :
    p9HwToVirtSpLocal hwFrame (p9VirtSpLocalToHw hwFrame localNegOff) = localNegOff := by
  unfold p9HwToVirtSpLocal p9VirtSpLocalToHw; omega

theorem p9_virt_sp_hw_sp_right_inv (hwFrame hwOff : Nat) (h : hwOff ≤ hwFrame) :
    p9VirtSpLocalToHw hwFrame (p9HwToVirtSpLocal hwFrame hwOff) = hwOff := by
  unfold p9VirtSpLocalToHw p9HwToVirtSpLocal; omega

/-- Strict 3-way stack-frame partition: outgoing call args `[0, outArgs)`, local vars `[outArgs, hwFrame)`,
    and caller `FP` args `[hwFrame, hwFrame + argSize)` never overlap. -/
theorem p9_outarg_local_fp_three_way_disjoint (outArgs hwFrame argOff localOff fpOff : Nat)
    (h1 : argOff < outArgs) (h2 : outArgs ≤ localOff) (h3 : localOff < hwFrame) :
    argOff < localOff ∧ localOff < hwFrame + fpOff ∧ argOff < hwFrame + fpOff := by
  omega

/-- Static `SB` symbol segment below the stack guard is strictly disjoint from every stack address. -/
theorem p9_sb_static_disjoint_from_stack (sbBase sbOff sbLen spLow stackOff : Nat)
    (hin : sbOff < sbLen) (hsep : sbBase + sbLen ≤ spLow) :
    sbBase + sbOff < spLow + stackOff := by
  omega

theorem p9_data_spans_disjoint_symm (o1 w1 o2 w2 : Nat) :
    dataSpansDisjoint o1 w1 o2 w2 = dataSpansDisjoint o2 w2 o1 w1 := by
  unfold dataSpansDisjoint
  by_cases h : o1 + w1 ≤ o2 ∨ o2 + w2 ≤ o1
  · have hs : o2 + w2 ≤ o1 ∨ o1 + w1 ≤ o2 := by omega
    rw [decide_eq_true h, decide_eq_true hs]
  · have hns : ¬ (o2 + w2 ≤ o1 ∨ o1 + w1 ≤ o2) := by omega
    rw [decide_eq_false h, decide_eq_false hns]

theorem p9_data_spans_disjoint_irrefl (o w : Nat) (hw : 0 < w) :
    dataSpansDisjoint o w o w = false := by
  unfold dataSpansDisjoint; exact decide_eq_false (by omega)

theorem p9_data_spans_adjacent_disjoint (o w w2 : Nat) :
    dataSpansDisjoint o w (o + w) w2 = true := by
  unfold dataSpansDisjoint; exact decide_eq_true (Or.inl (Nat.le_refl _))

theorem p9_data_spans_disjoint_no_shared_byte (o1 w1 o2 w2 i : Nat)
    (h : dataSpansDisjoint o1 w1 o2 w2 = true) :
    ¬ (o1 ≤ i ∧ i < o1 + w1 ∧ o2 ≤ i ∧ i < o2 + w2) := by
  have hd := of_decide_eq_true h
  intro hc; omega

/-- Non-overlapping `DATA` initialization entries commute pointwise in any order. -/
theorem p9_data_disjoint_writes_commute (m : Nat → Nat) (o1 w1 v1 o2 w2 v2 i : Nat)
    (h : dataSpansDisjoint o1 w1 o2 w2 = true) :
    memWriteSpan (memWriteSpan m o1 w1 v1) o2 w2 v2 i =
      memWriteSpan (memWriteSpan m o2 w2 v2) o1 w1 v1 i := by
  have hno := p9_data_spans_disjoint_no_shared_byte o1 w1 o2 w2 i h
  change (if decide (o2 ≤ i ∧ i < o2 + w2) = true then v2 else if decide (o1 ≤ i ∧ i < o1 + w1) = true then v1 else m i) =
         (if decide (o1 ≤ i ∧ i < o1 + w1) = true then v1 else if decide (o2 ≤ i ∧ i < o2 + w2) = true then v2 else m i)
  cases h1 : decide (o1 ≤ i ∧ i < o1 + w1) <;> cases h2 : decide (o2 ≤ i ∧ i < o2 + w2)
  · rfl
  · rfl
  · rfl
  · exfalso
    have hp1 := of_decide_eq_true h1
    have hp2 := of_decide_eq_true h2
    exact hno ⟨hp1.1, hp1.2, hp2.1, hp2.2⟩

theorem p9_data_within_globl_byte_in_bounds (off w g bi : Nat)
    (h : dataWithinGlobl off w g = true) (hbi : bi < w) :
    off + bi < g := by
  have hg := of_decide_eq_true h; omega

theorem p9_data_unwritten_byte_stays_zero (off w v i : Nat)
    (hout : i < off ∨ off + w ≤ i) :
    memWriteSpan (fun _ => 0) off w v i = 0 := by
  change (if decide (off ≤ i ∧ i < off + w) = true then v else 0) = 0
  have hf : decide (off ≤ i ∧ i < off + w) = false := decide_eq_false (by omega)
  rw [hf]; rfl

theorem p9_textflag_rodata_noptr_orthogonal (ns ro np loc nf : Nat)
    (h0 : ns < 2) (h1 : ro < 2) (h2 : np < 2) (h3 : loc < 2) (h4 : nf < 2) :
    (packTextflags ns ro np loc nf / 2) % 2 = ro ∧
    (packTextflags ns ro np loc nf / 4) % 2 = np := by
  have hrt := packTextflags_roundtrip ns ro np loc nf h0 h1 h2 h3 h4
  exact ⟨hrt.2.1, hrt.2.2.1⟩

theorem p9_textflag_nosplit_noframe_orthogonal (ns ro np loc nf : Nat)
    (h0 : ns < 2) (h1 : ro < 2) (h2 : np < 2) (h3 : loc < 2) (h4 : nf < 2) :
    packTextflags ns ro np loc nf % 2 = ns ∧
    (packTextflags ns ro np loc nf / 16) % 2 = nf := by
  have hrt := packTextflags_roundtrip ns ro np loc nf h0 h1 h2 h3 h4
  exact ⟨hrt.1, hrt.2.2.2.2⟩

/-- Negative control: negative Plan 9 frame offset is rejected. -/
theorem p9_negctrl_negative_frame_offset_rejected :
    validTextFrameOff (-8) = false := by
  decide

/-- Negative control: partially overlapping `DATA` initialization spans `[0, 8)` and `[4, 12)` are rejected. -/
theorem p9_negctrl_overlapping_data_spans_detected :
    dataSpansDisjoint 0 8 4 8 = false := by
  decide

/-- Negative control: nested `DATA` initialization spans `[0, 16)` and `[4, 8)` are rejected. -/
theorem p9_negctrl_contained_data_spans_detected :
    dataSpansDisjoint 0 16 4 4 = false := by
  decide

/-- Negative control: `DATA` write overflowing `GLOBL` declared size is rejected. -/
theorem p9_negctrl_data_exceeding_globl_rejected :
    dataWithinGlobl 12 8 16 = false := by
  decide

/-- Negative control: zero-width `DATA` write is rejected. -/
theorem p9_negctrl_data_zero_width_rejected :
    dataWithinGlobl 0 0 16 = false := by
  decide

/-- Negative control: `NOSPLIT` frame exceeding Go's `StackLimit = 792` is rejected. -/
theorem p9_negctrl_nosplit_over_limit_rejected :
    nosplitFrameOk 793 = false ∧ nosplitFrameOk 800 = false := by
  decide

/-- Negative control: `NOFRAME` with non-zero frame or non-leaf `CALL` is rejected. -/
theorem p9_negctrl_noframe_nonzero_or_nonleaf_rejected :
    noframeValid 8 true = false ∧ noframeValid 0 false = false := by
  decide

-- =========================================================================
-- 23. Vector (`SSE2`/`AVX2`/`AVX-512`/`NEON`/`SVE`/`RVV`/`WasmSIMD128`),
--     Crypto (`VPTERNLOG`/`SHA3`) & Extended `TargetCaps` (`OPT-06`)
-- =========================================================================

/-- Exact mirror of `p9_vec_lane_count` (`core/kernels/opt_kernels.taut`). -/
def vecLaneCount (vecBits laneBits : Nat) : Nat :=
  if vecBits = 128 then
    if laneBits = 8 then 16 else if laneBits = 16 then 8 else if laneBits = 32 then 4 else if laneBits = 64 then 2 else 0
  else if vecBits = 256 then
    if laneBits = 8 then 32 else if laneBits = 16 then 16 else if laneBits = 32 then 8 else if laneBits = 64 then 4 else 0
  else if vecBits = 512 then
    if laneBits = 8 then 64 else if laneBits = 16 then 32 else if laneBits = 32 then 16 else if laneBits = 64 then 8 else 0
  else 0

/-- Legal SIMD vector geometry predicate (`128|256|512` × `8|16|32|64`). -/
def isLegalVecGeom (vecBits laneBits : Nat) : Bool :=
  decide ((vecBits = 128 ∨ vecBits = 256 ∨ vecBits = 512) ∧
          (laneBits = 8 ∨ laneBits = 16 ∨ laneBits = 32 ∨ laneBits = 64))

/-- AVX-512 opmask lane selection (`K0` = unmasked; `K1..K7` zeroing vs merging). -/
def av512MaskSelect (kRegId : Nat) (maskBit zeroing : Bool) (oldLane newLane : Nat) : Nat :=
  if kRegId = 0 then newLane
  else if maskBit then newLane
  else if zeroing then 0
  else oldLane

/-- AMD64 AVX-512 `VPTERNLOGD`/`VPTERNLOGQ` 8-bit truth-table evaluator. -/
def vpternlogBit (imm8 : Nat) (a b c : Bool) : Bool :=
  let idx := (if a then 4 else 0) + (if b then 2 else 0) + (if c then 1 else 0)
  (imm8 / 2 ^ idx) % 2 == 1

/-- ARM64 SHA3 & SHA-256 bit-level primitives (`VEOR3`, `VBCAX`, `MAJ`, `CH`). -/
def sha3Veor3 (a b c : Bool) : Bool := xor (xor a b) c
def sha3Vbcax (a b c : Bool) : Bool := xor a (b && !c)
def sha3Maj (a b c : Bool) : Bool := (a && b) || (a && c) || (b && c)
def sha3Ch (a b c : Bool) : Bool := (a && b) || (!a && c)

/-- Extended `A-11 v2` `TargetCaps` ISA feature bits across all 6 architectures. -/
def P9_FEAT_SSE2         : Nat := 1         -- 2^0
def P9_FEAT_AVX2         : Nat := 512       -- 2^9
def P9_FEAT_AVX512       : Nat := 4096      -- 2^12
def P9_FEAT_NEON         : Nat := 65536     -- 2^16
def P9_FEAT_SVE          : Nat := 131072    -- 2^17
def P9_FEAT_RVV          : Nat := 16777216  -- 2^24
def P9_FEAT_ZBB          : Nat := 33554432  -- 2^25
def P9_FEAT_WASM_SIMD128 : Nat := 268435456 -- 2^28

def x86_64V4Mask   : Nat := P9_FEAT_SSE2 + P9_FEAT_AVX2 + P9_FEAT_AVX512 + x86_64V3Mask
def rv64BaseMask   : Nat := 0
def rv64ZbbMask    : Nat := P9_FEAT_ZBB
def wasmScalarMask : Nat := 0
def wasmSimdMask   : Nat := P9_FEAT_WASM_SIMD128

/-- Fixed-point scaled model witnessing `DEF-295` single-rounding vs double-rounding FMA divergence. -/
def fmaSingleRoundScaled (a b c scale : Int) : Int := (a * b + c) / scale
def fmaDoubleRoundScaled (a b c scale : Int) : Int := (((a * b) / scale) * scale + c) / scale

theorem p9_vec_lane_count_128_exact :
    vecLaneCount 128 8 = 16 ∧ vecLaneCount 128 16 = 8 ∧
    vecLaneCount 128 32 = 4 ∧ vecLaneCount 128 64 = 2 := by
  decide

theorem p9_vec_lane_count_256_exact :
    vecLaneCount 256 8 = 32 ∧ vecLaneCount 256 16 = 16 ∧
    vecLaneCount 256 32 = 8 ∧ vecLaneCount 256 64 = 4 := by
  decide

theorem p9_vec_lane_count_512_exact :
    vecLaneCount 512 8 = 64 ∧ vecLaneCount 512 16 = 32 ∧
    vecLaneCount 512 32 = 16 ∧ vecLaneCount 512 64 = 8 := by
  decide

theorem p9_vec_lane_count_mul_eq_vecBits (v l : Nat) (h : isLegalVecGeom v l = true) :
    vecLaneCount v l * l = v := by
  have hp := of_decide_eq_true h
  rcases hp with ⟨hv, hl⟩
  rcases hv with rfl | rfl | rfl <;> rcases hl with rfl | rfl | rfl | rfl <;> decide

theorem p9_vec_lane_count_le_64 (v l : Nat) :
    vecLaneCount v l ≤ 64 := by
  unfold vecLaneCount
  split
  · split
    · decide
    · split
      · decide
      · split
        · decide
        · split <;> decide
  · split
    · split
      · decide
      · split
        · decide
        · split
          · decide
          · split <;> decide
    · split
      · split
        · decide
        · split
          · decide
          · split
            · decide
            · split <;> decide
      · decide

theorem p9_vec_lane_bit_offset_in_bounds (v l idx : Nat)
    (h : isLegalVecGeom v l = true) (hidx : idx < vecLaneCount v l) :
    idx * l + l ≤ v := by
  have hmul := p9_vec_lane_count_mul_eq_vecBits v l h
  have hle : idx + 1 ≤ vecLaneCount v l := by omega
  have hprod : (idx + 1) * l ≤ vecLaneCount v l * l := Nat.mul_le_mul_right l hle
  rw [Nat.add_mul, Nat.one_mul, hmul] at hprod
  exact hprod

theorem p9_avx512_k0_always_unmasked (mb z : Bool) (oldLane newLane : Nat) :
    av512MaskSelect 0 mb z oldLane newLane = newLane := rfl

theorem p9_avx512_mask_true_writes_new (k : Nat) (z : Bool) (oldLane newLane : Nat) :
    av512MaskSelect k true z oldLane newLane = newLane := by
  unfold av512MaskSelect; split <;> rfl

theorem p9_avx512_mask_false_zeroing_clears (k oldLane newLane : Nat) (hk : k ≠ 0) :
    av512MaskSelect k false true oldLane newLane = 0 := by
  unfold av512MaskSelect
  split
  · exfalso; exact hk (by assumption)
  · rfl

theorem p9_avx512_mask_false_merging_preserves_old (k oldLane newLane : Nat) (hk : k ≠ 0) :
    av512MaskSelect k false false oldLane newLane = oldLane := by
  unfold av512MaskSelect
  split
  · exfalso; exact hk (by assumption)
  · rfl

/-- Cross-architecture theorem: AMD64 `VPTERNLOG $0x96` equals ARM64 SHA3 `VEOR3` for all inputs. -/
theorem p9_vpternlog_0x96_eq_veor3 (a b c : Bool) :
    vpternlogBit 150 a b c = sha3Veor3 a b c := by
  cases a <;> cases b <;> cases c <;> decide

/-- AMD64 `VPTERNLOG $0xE8` equals SHA-256 majority `MAJ(a, b, c)` for all inputs. -/
theorem p9_vpternlog_0xe8_eq_maj (a b c : Bool) :
    vpternlogBit 232 a b c = sha3Maj a b c := by
  cases a <;> cases b <;> cases c <;> decide

/-- AMD64 `VPTERNLOG $0xCA` equals SHA-256 choose `CH(a, b, c)` for all inputs. -/
theorem p9_vpternlog_0xca_eq_ch (a b c : Bool) :
    vpternlogBit 202 a b c = sha3Ch a b c := by
  cases a <;> cases b <;> cases c <;> decide

theorem p9_vpternlog_0x00_false_and_0xff_true (a b c : Bool) :
    vpternlogBit 0 a b c = false ∧ vpternlogBit 255 a b c = true := by
  cases a <;> cases b <;> cases c <;> decide

theorem p9_sha3_veor3_comm_ab (a b c : Bool) :
    sha3Veor3 a b c = sha3Veor3 b a c := by
  cases a <;> cases b <;> cases c <;> rfl

theorem p9_sha3_veor3_self_cancel (a c : Bool) :
    sha3Veor3 a a c = c := by
  cases a <;> cases c <;> rfl

theorem p9_sha3_vbcax_c_false_eq_xor (a b : Bool) :
    sha3Vbcax a b false = xor a b := by
  cases a <;> cases b <;> rfl

theorem p9_sha3_vbcax_c_true_eq_a (a b : Bool) :
    sha3Vbcax a b true = a := by
  cases a <;> cases b <;> rfl

theorem p9_extended_isa_feat_bits_exact_pow2 :
    P9_FEAT_SSE2 = 2 ^ 0 ∧ P9_FEAT_AVX2 = 2 ^ 9 ∧ P9_FEAT_AVX512 = 2 ^ 12 ∧
    P9_FEAT_NEON = 2 ^ 16 ∧ P9_FEAT_SVE = 2 ^ 17 ∧ P9_FEAT_RVV = 2 ^ 24 ∧
    P9_FEAT_ZBB = 2 ^ 25 ∧ P9_FEAT_WASM_SIMD128 = 2 ^ 28 := by
  decide

theorem p9_extended_isa_feat_bits_pairwise_distinct :
    P9_FEAT_SSE2 ≠ P9_FEAT_AVX2 ∧ P9_FEAT_AVX2 ≠ P9_FEAT_AVX512 ∧
    P9_FEAT_AVX512 ≠ P9_FEAT_FMA ∧ P9_FEAT_NEON ≠ P9_FEAT_SVE ∧
    P9_FEAT_RVV ≠ P9_FEAT_ZBB ∧ P9_FEAT_ZBB ≠ P9_FEAT_WASM_SIMD128 ∧
    P9_FEAT_AVX2 ≠ P9_FEAT_POPCNT ∧ P9_FEAT_AVX512 ≠ P9_FEAT_BMI1 ∧
    P9_FEAT_ZBB ≠ P9_FEAT_LZCNT := by
  decide

theorem p9_x86_v4_implies_avx512_avx2_sse2_and_bitmanip :
    featHasBit x86_64V4Mask 0 = true ∧
    featHasBit x86_64V4Mask 9 = true ∧
    featHasBit x86_64V4Mask 12 = true ∧
    featHasBit x86_64V4Mask 10 = true ∧
    featHasBit x86_64V4Mask 33 = true ∧
    featHasBit x86_64V4Mask 11 = true ∧
    featHasBit x86_64V4Mask 34 = true := by
  decide

theorem p9_riscv64_zbb_enables_bitmanip_native :
    featHasBit rv64ZbbMask 25 = true ∧ featHasBit rv64BaseMask 25 = false := by
  decide

theorem p9_wasm_simd128_gated_by_cap :
    featHasBit wasmSimdMask 28 = true ∧ featHasBit wasmScalarMask 28 = false := by
  decide

/-- `DEF-295` explicit witness: single-rounding FMA diverges from double-rounded `mul` then `add`. -/
theorem p9_def295_single_vs_double_rounding_diverges :
    fmaSingleRoundScaled 3 3 3 4 ≠ fmaDoubleRoundScaled 3 3 3 4 := by
  decide

/-- Negative control: x86-64-v3 lacks AVX-512 bit (`2^12`). -/
theorem p9_negctrl_v3_lacks_avx512 :
    featHasBit x86_64V3Mask 12 = false := by
  decide

/-- Negative control: Wasm scalar profile rejects non-legalizable SIMD128 instructions fail-closed. -/
theorem p9_negctrl_wasm_scalar_rejects_simd128 :
    p9CapsSelectLoweringPath false true false = .rejectUnsupported := rfl

/-- Negative control: RISC-V base profile forces KIR legalization when Zbb hardware is absent. -/
theorem p9_negctrl_rv64_base_legalizes_zbb :
    p9CapsSelectLoweringPath false true true = .legalizeKir := rfl

/-- Negative control: `VPTERNLOG` `0x96` (`VEOR3`), `0xE8` (`MAJ`), and `0xCA` (`CH`) are pairwise distinct. -/
theorem p9_negctrl_vpternlog_distinct_tables :
    vpternlogBit 150 true true false ≠ vpternlogBit 232 true true false ∧
    vpternlogBit 232 false false true ≠ vpternlogBit 202 false false true ∧
    vpternlogBit 150 true true false ≠ vpternlogBit 202 true true false := by
  decide

-- =========================================================================
-- 24. Multi-Arch Atomic Operations (`LOCK`/`LSE`/`LL-SC`/`RV64A`)
--     & Memory-Ordering Lattice Soundness (`core/exclusive.taut`, `core/kir_ir.taut`)
-- =========================================================================

/-- Atomic Compare-And-Swap (`LOCK CMPXCHG` / `CASAL` / `AMOCAS`): returns `(oldVal, newCell)`. -/
def atomicCasStep (cell exp desired : Nat) : Nat × Nat :=
  (cell, if cell = exp then desired else cell)

/-- Atomic Fetch-Add (`LOCK XADD` / `LDADDAL` / `AMOADD`): returns `(oldVal, newCell)` mod `2^w`. -/
def atomicXaddStep (w cell delta : Nat) : Nat × Nat :=
  (cell % 2 ^ w, (cell + delta) % 2 ^ w)

/-- Atomic Exchange (`XCHG` / `SWPAL` / `AMOSWAP`): returns `(oldVal, newCell)`. -/
def atomicXchgStep (cell newVal : Nat) : Nat × Nat := (cell, newVal)

/-- LL/SC reservation attempt (`STLXR`/`STREX`/`SCD`): returns `(status 0|1, newCell)`. -/
def llscTryStep (cell exp desired : Nat) : Nat × Nat :=
  (scStatus cell exp, if cell = exp then desired else cell)

/-- Memory-ordering synchronization strength predicates. -/
def memOrderHasAcquire : KirMemOrder → Bool
  | .acquire | .acqRel | .seqCst => true
  | .relaxed | .release => false

def memOrderHasRelease : KirMemOrder → Bool
  | .release | .acqRel | .seqCst => true
  | .relaxed | .acquire => false

/-- Partial order on `KirMemOrder` (`Relaxed ≤ Acquire, Release ≤ AcqRel ≤ SeqCst`). -/
def memOrderLe (a b : KirMemOrder) : Bool :=
  match a, b with
  | .relaxed, _       => true
  | _,        .seqCst => true
  | .acquire, .acquire => true
  | .acquire, .acqRel  => true
  | .release, .release => true
  | .release, .acqRel  => true
  | .acqRel,  .acqRel  => true
  | _,        _        => false

/-- Lattice join (least upper bound) of two memory orderings. -/
def memOrderJoin (a b : KirMemOrder) : KirMemOrder :=
  match a, b with
  | .seqCst,  _        => .seqCst
  | _,        .seqCst  => .seqCst
  | .acqRel,  _        => .acqRel
  | _,        .acqRel  => .acqRel
  | .acquire, .release => .acqRel
  | .release, .acquire => .acqRel
  | .acquire, _        => .acquire
  | _,        .acquire => .acquire
  | .release, _        => .release
  | _,        .release => .release
  | .relaxed, .relaxed => .relaxed

theorem atomic_cas_returns_old (cell exp des : Nat) :
    (atomicCasStep cell exp des).1 = cell := rfl

theorem atomic_cas_match_updates_cell (cell des : Nat) :
    (atomicCasStep cell cell des).2 = des := by
  unfold atomicCasStep; dsimp only
  split
  · rfl
  · rename_i hne; exfalso; exact hne rfl

theorem atomic_cas_mismatch_preserves_cell (cell exp des : Nat) (hne : cell ≠ exp) :
    (atomicCasStep cell exp des).2 = cell := by
  unfold atomicCasStep; dsimp only
  split
  · exfalso; exact hne (by assumption)
  · rfl

theorem atomic_xadd_returns_old_masked (w cell delta : Nat) :
    (atomicXaddStep w cell delta).1 = cell % 2 ^ w := rfl

theorem atomic_xadd_zero_preserves_cell (w cell : Nat) :
    (atomicXaddStep w cell 0).2 = cell % 2 ^ w := rfl

theorem atomic_xadd_lt_pow2 (w cell delta : Nat) :
    (atomicXaddStep w cell delta).2 < 2 ^ w :=
  Nat.mod_lt (cell + delta) (Nat.two_pow_pos w)

theorem atomic_xchg_returns_old_and_stores_new (cell v : Nat) :
    atomicXchgStep cell v = (cell, v) := rfl

theorem atomic_xchg_twice_recovers_first (cell v1 v2 : Nat) :
    (atomicXchgStep (atomicXchgStep cell v1).2 v2).1 = v1 := rfl

theorem llsc_step_equiv_atomic_cas_cell (cell exp des : Nat) :
    (llscTryStep cell exp des).2 = (atomicCasStep cell exp des).2 := rfl

theorem llsc_step_success_iff_match (cell exp des : Nat) :
    (llscTryStep cell exp des).1 = 0 ↔ cell = exp :=
  scStatus_zero_iff_eq cell exp

theorem llsc_step_fail_preserves_cell (cell exp des : Nat)
    (hfail : (llscTryStep cell exp des).1 = 1) :
    (llscTryStep cell exp des).2 = cell := by
  have hne : cell ≠ exp := (scStatus_one_iff_ne cell exp).mp hfail
  exact atomic_cas_mismatch_preserves_cell cell exp des hne

theorem memOrderLe_refl (o : KirMemOrder) :
    memOrderLe o o = true := by
  cases o <;> rfl

theorem memOrderLe_trans (a b c : KirMemOrder)
    (hab : memOrderLe a b = true) (hbc : memOrderLe b c = true) :
    memOrderLe a c = true := by
  cases a <;> cases b <;> cases c <;>
    first | rfl | (exfalso; exact Bool.noConfusion hab) | (exfalso; exact Bool.noConfusion hbc)

theorem memOrderLe_antisym (a b : KirMemOrder)
    (hab : memOrderLe a b = true) (hba : memOrderLe b a = true) :
    a = b := by
  cases a <;> cases b <;>
    first | rfl | (exfalso; exact Bool.noConfusion hab) | (exfalso; exact Bool.noConfusion hba)

theorem memOrderLe_relaxed_bot (o : KirMemOrder) :
    memOrderLe .relaxed o = true := by
  cases o <;> rfl

theorem memOrderLe_seqCst_top (o : KirMemOrder) :
    memOrderLe o .seqCst = true := by
  cases o <;> rfl

theorem memOrderJoin_comm (a b : KirMemOrder) :
    memOrderJoin a b = memOrderJoin b a := by
  cases a <;> cases b <;> rfl

theorem memOrderJoin_upper_bound (a b : KirMemOrder) :
    memOrderLe a (memOrderJoin a b) = true ∧ memOrderLe b (memOrderJoin a b) = true := by
  cases a <;> cases b <;> decide

theorem memOrder_acq_rel_join_is_acqRel :
    memOrderJoin .acquire .release = .acqRel := rfl

theorem memOrder_acqRel_implies_both :
    memOrderHasAcquire .acqRel = true ∧ memOrderHasRelease .acqRel = true :=
  ⟨rfl, rfl⟩

/-- Negative control: a failed atomic CAS (`old ≠ expected`) MUST NOT overwrite memory. -/
theorem p9_negctrl_cas_fail_must_not_overwrite :
    (atomicCasStep 42 7 99).2 ≠ 99 ∧ (atomicCasStep 42 7 99).2 = 42 := by
  decide

/-- Negative control: `Acquire` and `Release` are incomparable, and `Relaxed` provides neither fence. -/
theorem p9_negctrl_acquire_release_incomparable :
    memOrderLe .acquire .release = false ∧
    memOrderLe .release .acquire = false ∧
    memOrderHasAcquire .relaxed = false ∧
    memOrderHasRelease .relaxed = false := by
  decide

-- =========================================================================
-- 25. Extended `.kbc v2 FACT` Soundness (`NonNull`, `Aligned`, `IntRange`,
--     `DisjointRegion`, `NoSignedOverflow`) & KBC Wire Roundtrip Bijections
-- =========================================================================

/-- Maximum signed 64-bit integer (`2^63 - 1`). -/
def INT64_MAX : Int := 9223372036854775807

/-- Mirror of `p9_nonnull_slot_addr_valid` (`core/kernels/opt_kernels.taut`). -/
def p9NonNullSlotAddrValid (base off : Nat) : Bool :=
  decide (1 ≤ base ∧ base ≤ 1000000000 ∧ off ≤ MAX_FP_OFFSET)

/-- Mirror of `p9_aligned_fact_valid` (`core/kernels/opt_kernels.taut`). -/
def p9AlignedFactValid (align : Nat) : Bool :=
  decide (align = 1 ∨ align = 2 ∨ align = 4 ∨ align = 8 ∨ align = 16 ∨ align = 32 ∨
          align = 64 ∨ align = 128 ∨ align = 256 ∨ align = 512 ∨ align = 1024 ∨
          align = 2048 ∨ align = 4096)

/-- Mirror of `p9_bitcount_range_hi` (`core/kernels/opt_kernels.taut`). -/
def p9BitcountRangeHi (bw : Nat) : Int :=
  if bw = 32 then 32 else if bw = 64 then 64 else -1

/-- Interval arithmetic transfer functions for `.kbc` v2 `IntRange` facts. -/
def intRangeAdd (lo1 hi1 lo2 hi2 : Int) : Int × Int := (lo1 + lo2, hi1 + hi2)
def intRangeSub (lo1 hi1 lo2 hi2 : Int) : Int × Int := (lo1 - hi2, hi1 - lo2)

/-- KBC wire `u16` pair packing mirroring `kbc_pack_u16_pair` (`taut_kit.kova_sdk`). -/
def kbcPackU16Pair (lo hi : Nat) : Nat := (lo % 65536) + 65536 * (hi % 65536)
def kbcUnpackU16Lo (w : Nat) : Nat := w % 65536
def kbcUnpackU16Hi (w : Nat) : Nat := (w / 65536) % 65536

/-- KBC header `(version, target, flags)` byte-field wire packing. -/
def kbcHeaderPack (ver tgt flags : Nat) : Nat := ver + 256 * tgt + 65536 * flags

/-- `.kbc` v2 `FACT` record header tag packing `(evTag[1:0] | targetTag[3:2] | kindTag[7:4] | fnIdx[...])`. -/
def kbcFactWirePack (fnIdx kindTag targetTag evTag : Nat) : Nat :=
  evTag + 4 * targetTag + 16 * kindTag + 256 * fnIdx

theorem p9_nonnull_slot_addr_pos (base off : Nat)
    (h : p9NonNullSlotAddrValid base off = true) :
    0 < base + off ∧ base + off ≠ 0 := by
  have hp := of_decide_eq_true h; omega

theorem p9_nonnull_ptradd_preserves_nonnull (base off : Nat) (hb : 0 < base) :
    base + off ≠ 0 := by
  omega

theorem p9_aligned_fact_valid_bounds (a : Nat) (h : p9AlignedFactValid a = true) :
    1 ≤ a ∧ a ≤ 4096 := by
  have hp := of_decide_eq_true h; omega

theorem p9_aligned_fact_preserves_under_add (addr off a : Nat)
    (h1 : addr % a = 0) (h2 : off % a = 0) :
    (addr + off) % a = 0 := by
  rw [Nat.add_mod, h1, h2]
  exact Nat.zero_mod a

theorem p9_aligned_16_implies_8_4_2 (addr : Nat) (h : addr % 16 = 0) :
    addr % 8 = 0 ∧ addr % 4 = 0 ∧ addr % 2 = 0 := by
  omega

theorem p9_aligned_8_implies_4_2 (addr : Nat) (h : addr % 8 = 0) :
    addr % 4 = 0 ∧ addr % 2 = 0 := by
  omega

theorem p9_bitcount_range_hi_exact :
    p9BitcountRangeHi 32 = 32 ∧ p9BitcountRangeHi 64 = 64 := by
  decide

theorem p9_bitcount_range_hi_unknown_neg (bw : Nat) (h32 : bw ≠ 32) (h64 : bw ≠ 64) :
    p9BitcountRangeHi bw = -1 := by
  unfold p9BitcountRangeHi
  split
  · exfalso; exact h32 (by assumption)
  · first
    | rfl
    | (split
       · exfalso; exact h64 (by assumption)
       · rfl)

theorem p9_intRange_add_sound (lo1 hi1 lo2 hi2 x y : Int)
    (hx : lo1 ≤ x ∧ x ≤ hi1) (hy : lo2 ≤ y ∧ y ≤ hi2) :
    (intRangeAdd lo1 hi1 lo2 hi2).1 ≤ x + y ∧ x + y ≤ (intRangeAdd lo1 hi1 lo2 hi2).2 := by
  unfold intRangeAdd; dsimp only; omega

theorem p9_intRange_sub_sound (lo1 hi1 lo2 hi2 x y : Int)
    (hx : lo1 ≤ x ∧ x ≤ hi1) (hy : lo2 ≤ y ∧ y ≤ hi2) :
    (intRangeSub lo1 hi1 lo2 hi2).1 ≤ x - y ∧ x - y ≤ (intRangeSub lo1 hi1 lo2 hi2).2 := by
  unfold intRangeSub; dsimp only; omega

theorem p9_intRange_narrow_add_no_signed_overflow (lo1 hi1 lo2 hi2 : Int)
    (h1 : -2147483648 ≤ lo1 ∧ lo1 ≤ hi1 ∧ hi1 ≤ 2147483647)
    (h2 : -2147483648 ≤ lo2 ∧ lo2 ≤ hi2 ∧ hi2 ≤ 2147483647) :
    INT64_MIN ≤ lo1 + lo2 ∧ hi1 + hi2 ≤ INT64_MAX := by
  unfold INT64_MIN INT64_MAX; omega

theorem p9_intRange_narrow_sub_no_signed_overflow (lo1 hi1 lo2 hi2 : Int)
    (h1 : -2147483648 ≤ lo1 ∧ lo1 ≤ hi1 ∧ hi1 ≤ 2147483647)
    (h2 : -2147483648 ≤ lo2 ∧ lo2 ≤ hi2 ∧ hi2 ≤ 2147483647) :
    INT64_MIN ≤ lo1 - hi2 ∧ hi1 - lo2 ≤ INT64_MAX := by
  unfold INT64_MIN INT64_MAX; omega

theorem p9_nonzero_fact_guarantees_safe_sdiv_nonzero (lo hi d : Int)
    (hv : p9NonzeroRangeValid lo hi = true) (hlo : lo ≤ d) (hhi : d ≤ hi) :
    d ≠ 0 :=
  p9_nonzero_range_excludes_zero lo hi d hv hlo hhi

theorem p9_disjoint_hoisted_slots_ordered_valid (si sj : Nat) (hlt : si < sj) :
    p9DisjointSlotPairValid (si : Int) (sj : Int) = true := by
  unfold p9DisjointSlotPairValid
  exact decide_eq_true (by omega)

theorem p9_disjoint_region_preserved_by_proven_disjoint_write (r1 r2 : Int)
    (h1 : 0 ≤ r1) (h2 : 0 ≤ r2) (hne : r1 ≠ r2) :
    kbcMemFactInvalidatedByWrite r1 r2 true = false := by
  unfold kbcMemFactInvalidatedByWrite
  split
  · omega
  · first
    | rfl
    | (split
       · exfalso; exact hne (by assumption)
       · rfl)

theorem kbc_pack_u16_pair_roundtrip (lo hi : Nat) (hlo : lo < 65536) (hhi : hi < 65536) :
    kbcUnpackU16Lo (kbcPackU16Pair lo hi) = lo ∧
    kbcUnpackU16Hi (kbcPackU16Pair lo hi) = hi := by
  unfold kbcUnpackU16Lo kbcUnpackU16Hi kbcPackU16Pair; omega

theorem kbc_pack_u16_pair_injective (l1 h1 l2 h2 : Nat)
    (hl1 : l1 < 65536) (hh1 : h1 < 65536) (hl2 : l2 < 65536) (hh2 : h2 < 65536)
    (heq : kbcPackU16Pair l1 h1 = kbcPackU16Pair l2 h2) :
    l1 = l2 ∧ h1 = h2 := by
  unfold kbcPackU16Pair at heq; omega

theorem kbc_header_pack_roundtrip (ver tgt flags : Nat)
    (hv : ver < 256) (ht : tgt < 256) (hf : flags < 256) :
    let w := kbcHeaderPack ver tgt flags
    w % 256 = ver ∧ (w / 256) % 256 = tgt ∧ (w / 65536) % 256 = flags := by
  dsimp only [kbcHeaderPack]; omega

theorem kbc_header_pack_injective (v1 t1 f1 v2 t2 f2 : Nat)
    (hv1 : v1 < 256) (ht1 : t1 < 256) (hv2 : v2 < 256) (ht2 : t2 < 256)
    (heq : kbcHeaderPack v1 t1 f1 = kbcHeaderPack v2 t2 f2) :
    v1 = v2 ∧ t1 = t2 ∧ f1 = f2 := by
  unfold kbcHeaderPack at heq; omega

theorem kbc_fact_wire_pack_roundtrip (fnIdx kindTag targetTag evTag : Nat)
    (he : evTag < 4) (ht : targetTag < 4) (hk : kindTag < 16) :
    let w := kbcFactWirePack fnIdx kindTag targetTag evTag
    w % 4 = evTag ∧ (w / 4) % 4 = targetTag ∧ (w / 16) % 16 = kindTag ∧ w / 256 = fnIdx := by
  dsimp only [kbcFactWirePack]; omega

theorem kbc_fact_wire_pack_injective (f1 k1 t1 e1 f2 k2 t2 e2 : Nat)
    (he1 : e1 < 4) (ht1 : t1 < 4) (hk1 : k1 < 16)
    (he2 : e2 < 4) (ht2 : t2 < 4) (hk2 : k2 < 16)
    (heq : kbcFactWirePack f1 k1 t1 e1 = kbcFactWirePack f2 k2 t2 e2) :
    f1 = f2 ∧ k1 = k2 ∧ t1 = t2 ∧ e1 = e2 := by
  unfold kbcFactWirePack at heq; omega

theorem kbc_fact_target_tag_injective (a b : KbcFactTargetKind)
    (h : kbcFactTargetTag a = kbcFactTargetTag b) :
    a = b := by
  cases a <;> cases b <;> first | rfl | cases h

theorem kbc_fact_evidence_tag_injective (a b : KbcFactEvidenceKind)
    (h : kbcFactEvidenceTag a = kbcFactEvidenceTag b) :
    a = b := by
  cases a <;> cases b <;> first | rfl | cases h

theorem kbc_fact_kind_from_tag_oob_none (k : Nat) (h : k = 0 ∨ 8 ≤ k) :
    kbcFactKindFromTag k = none := by
  match k with
  | 0 => rfl
  | 1 | 2 | 3 | 4 | 5 | 6 | 7 => omega
  | _ + 8 => rfl

theorem kbc_fact_target_from_tag_oob_none (t : Nat) (h : 4 ≤ t) :
    kbcFactTargetFromTag t = none := by
  match t with
  | 0 | 1 | 2 | 3 => omega
  | _ + 4 => rfl

theorem kbc_fact_evidence_from_tag_oob_none (e : Nat) (h : 4 ≤ e) :
    kbcFactEvidenceFromTag e = none := by
  match e with
  | 0 | 1 | 2 | 3 => omega
  | _ + 4 => rfl

/-- Negative control: `NonNull` rejects zero base pointer. -/
theorem p9_negctrl_nonnull_rejects_zero_base :
    p9NonNullSlotAddrValid 0 8 = false := by
  decide

/-- Negative control: `Aligned` rejects `0`, non-powers-of-2 (`3`, `6`), and values `> 4096`. -/
theorem p9_negctrl_aligned_rejects_non_pow2 :
    p9AlignedFactValid 0 = false ∧
    p9AlignedFactValid 3 = false ∧
    p9AlignedFactValid 6 = false ∧
    p9AlignedFactValid 8192 = false := by
  decide

/-- Negative control: full-width `i64` addition/subtraction CAN overflow signed 64-bit bounds. -/
theorem p9_negctrl_wide_i64_add_sub_can_overflow :
    INT64_MAX < INT64_MAX + 1 ∧ INT64_MIN - 1 < INT64_MIN := by
  decide

/-- Negative control: tampering with `val0` in a sealed `.kbc` v2 `FACT` certificate fails digest check
    under any collision-resistant (injective) hash function. -/
theorem p9_negctrl_fact_cert_payload_tamper_rejected
    (hashFn : Nat → Nat → Int → Int → Nat)
    (hinj : ∀ f k a1 b1 a2 b2, hashFn f k a1 b1 = hashFn f k a2 b2 → a1 = a2)
    (fnIdx kindTag : Nat) (val0 val0Tampered val1 : Int) (hne : val0 ≠ val0Tampered) :
    verifyFactCert hashFn
      { magic := KBC_FACT_MAGIC
        fnIdx := fnIdx
        kindTag := kindTag
        val0 := val0Tampered
        val1 := val1
        sealedDigest := hashFn fnIdx kindTag val0 val1 } = false := by
  have hdigest_ne : hashFn fnIdx kindTag val0 val1 ≠ hashFn fnIdx kindTag val0Tampered val1 := by
    intro heq
    exact hne (hinj fnIdx kindTag val0 val1 val0Tampered val1 heq)
  exact kbc_fact_cert_tamper_rejected hashFn _ (Or.inr (Or.inr hdigest_ne))

-- =========================================================================
-- 26. Multi-Arch Raw Machine-Code Encode/Decode Bijections & Decoder Bounds
-- =========================================================================

def packX86ModRM (modF regF rmF : Nat) : Nat := rmF + 8 * regF + 64 * modF
def unpackModRMMod (b : Nat) : Nat := (b / 64) % 4
def unpackModRMReg (b : Nat) : Nat := (b / 8) % 8
def unpackModRMRm  (b : Nat) : Nat := b % 8

def packX86Rex (w r x b : Nat) : Nat := 64 + b + 2 * x + 4 * r + 8 * w
def unpackRexW (b : Nat) : Nat := (b / 8) % 2
def unpackRexR (b : Nat) : Nat := (b / 4) % 2
def unpackRexX (b : Nat) : Nat := (b / 2) % 2
def unpackRexB (b : Nat) : Nat := b % 2

def x86ModRMRegIdx (regLo rexR : Nat) : Nat := regLo + 8 * rexR
def x86EvexRegIdx (regLo rexR evexRp : Nat) : Nat := regLo + 8 * rexR + 16 * evexRp

def x86DecodeRegOnlyModRM (b rexR rexB : Nat) : Option (Nat × Nat) :=
  if unpackModRMMod b = 3 then
    some (x86ModRMRegIdx (unpackModRMReg b) (rexR % 2),
          x86ModRMRegIdx (unpackModRMRm b) (rexB % 2))
  else
    none

def packArm32DP (cond op rn rd rm : Nat) : Nat :=
  rm + 4096 * rd + 65536 * rn + 1048576 * op + 268435456 * cond

def arm32UnpackRm   (w : Nat) : Nat := w % 16
def arm32UnpackRd   (w : Nat) : Nat := (w / 4096) % 16
def arm32UnpackRn   (w : Nat) : Nat := (w / 65536) % 16
def arm32UnpackCond (w : Nat) : Nat := (w / 268435456) % 16

def packArm64AddImm12 (sf op sh imm12 rn rd : Nat) : Nat :=
  rd + 32 * rn + 1024 * imm12 + 4194304 * sh + 8388608 * op + 2147483648 * sf

def arm64Imm12Field (w : Nat) : Nat := (w / 1024) % 4096
def arm64Shift12Bit (w : Nat) : Nat := (w / 4194304) % 2
def arm64EffectiveImm12 (imm12 sh : Nat) : Nat := if sh = 1 then imm12 * 4096 else imm12

def rawByteStreamLenValid (n : Nat) : Bool := decide (1 ≤ n ∧ n ≤ 1048576)

def ARM64_NOP_WORD  : Nat := 3573751839 -- 0xD503201F
def ARM64_UDF0_WORD : Nat := 0          -- 0x00000000

theorem x86_modrm_lt_256 (m reg rm : Nat) (hm : m < 4) (hreg : reg < 8) (hrm : rm < 8) :
    packX86ModRM m reg rm < 256 := by
  unfold packX86ModRM; omega

theorem x86_modrm_pack_roundtrip (m reg rm : Nat) (hm : m < 4) (hreg : reg < 8) (hrm : rm < 8) :
    let b := packX86ModRM m reg rm
    unpackModRMMod b = m ∧ unpackModRMReg b = reg ∧ unpackModRMRm b = rm := by
  dsimp only [packX86ModRM, unpackModRMMod, unpackModRMReg, unpackModRMRm]; omega

theorem x86_modrm_pack_injective (m1 r1 b1 m2 r2 b2 : Nat)
    (_hm1 : m1 < 4) (hr1 : r1 < 8) (hb1 : b1 < 8)
    (_hm2 : m2 < 4) (hr2 : r2 < 8) (hb2 : b2 < 8)
    (heq : packX86ModRM m1 r1 b1 = packX86ModRM m2 r2 b2) :
    m1 = m2 ∧ r1 = r2 ∧ b1 = b2 := by
  unfold packX86ModRM at heq; omega

theorem x86_modrm_reg_only_iff_ge_192 (b : Nat) (hb : b < 256) :
    unpackModRMMod b = 3 ↔ 192 ≤ b := by
  unfold unpackModRMMod; omega

theorem x86_rex_in_range_0x40_0x4F (w r x b : Nat)
    (hw : w < 2) (hr : r < 2) (hx : x < 2) (hb : b < 2) :
    64 ≤ packX86Rex w r x b ∧ packX86Rex w r x b ≤ 79 := by
  unfold packX86Rex; omega

theorem x86_rex_pack_roundtrip (w r x b : Nat)
    (hw : w < 2) (hr : r < 2) (hx : x < 2) (hb : b < 2) :
    let byte := packX86Rex w r x b
    unpackRexW byte = w ∧ unpackRexR byte = r ∧ unpackRexX byte = x ∧ unpackRexB byte = b := by
  dsimp only [packX86Rex, unpackRexW, unpackRexR, unpackRexX, unpackRexB]; omega

theorem x86_rex_pack_injective (w1 r1 x1 b1 w2 r2 x2 b2 : Nat)
    (_hw1 : w1 < 2) (hr1 : r1 < 2) (hx1 : x1 < 2) (hb1 : b1 < 2)
    (_hw2 : w2 < 2) (hr2 : r2 < 2) (hx2 : x2 < 2) (hb2 : b2 < 2)
    (heq : packX86Rex w1 r1 x1 b1 = packX86Rex w2 r2 x2 b2) :
    w1 = w2 ∧ r1 = r2 ∧ x1 = x2 ∧ b1 = b2 := by
  unfold packX86Rex at heq; omega

theorem x86_modrm_reg_idx_lt_16 (regLo rexR : Nat) (hlo : regLo < 8) (hr : rexR < 2) :
    x86ModRMRegIdx regLo rexR < 16 := by
  unfold x86ModRMRegIdx; omega

theorem x86_modrm_reg_idx_low_iff_rex_zero (regLo rexR : Nat) (hlo : regLo < 8) (hr : rexR < 2) :
    x86ModRMRegIdx regLo rexR < 8 ↔ rexR = 0 := by
  unfold x86ModRMRegIdx; omega

theorem x86_modrm_reg_idx_roundtrip (regLo rexR : Nat) (hlo : regLo < 8) (_hr : rexR < 2) :
    let idx := x86ModRMRegIdx regLo rexR
    idx % 8 = regLo ∧ idx / 8 = rexR := by
  dsimp only [x86ModRMRegIdx]; omega

theorem x86_modrm_reg_idx_injective (l1 r1 l2 r2 : Nat)
    (hl1 : l1 < 8) (_hr1 : r1 < 2) (hl2 : l2 < 8) (_hr2 : r2 < 2)
    (heq : x86ModRMRegIdx l1 r1 = x86ModRMRegIdx l2 r2) :
    l1 = l2 ∧ r1 = r2 := by
  unfold x86ModRMRegIdx at heq; omega

theorem x86_evex_reg_idx_lt_32 (regLo rexR rp : Nat)
    (hlo : regLo < 8) (hr : rexR < 2) (hrp : rp < 2) :
    x86EvexRegIdx regLo rexR rp < 32 := by
  unfold x86EvexRegIdx; omega

theorem x86_evex_reg_idx_low16_iff_rp_zero (regLo rexR rp : Nat)
    (hlo : regLo < 8) (hr : rexR < 2) (hrp : rp < 2) :
    x86EvexRegIdx regLo rexR rp < 16 ↔ rp = 0 := by
  unfold x86EvexRegIdx; omega

theorem x86_evex_reg_idx_roundtrip (regLo rexR rp : Nat)
    (hlo : regLo < 8) (hr : rexR < 2) (_hrp : rp < 2) :
    let idx := x86EvexRegIdx regLo rexR rp
    idx % 8 = regLo ∧ (idx / 8) % 2 = rexR ∧ idx / 16 = rp := by
  dsimp only [x86EvexRegIdx]; omega

theorem x86_evex_reg_idx_injective (l1 r1 p1 l2 r2 p2 : Nat)
    (hl1 : l1 < 8) (hr1 : r1 < 2) (_hp1 : p1 < 2)
    (hl2 : l2 < 8) (hr2 : r2 < 2) (_hp2 : p2 < 2)
    (heq : x86EvexRegIdx l1 r1 p1 = x86EvexRegIdx l2 r2 p2) :
    l1 = l2 ∧ r1 = r2 ∧ p1 = p2 := by
  unfold x86EvexRegIdx at heq; omega

theorem x86_decode_reg_only_mod3_some (reg rm rexR rexB : Nat)
    (hreg : reg < 8) (hrm : rm < 8) (hr : rexR < 2) (hb : rexB < 2) :
    x86DecodeRegOnlyModRM (packX86ModRM 3 reg rm) rexR rexB =
      some (x86ModRMRegIdx reg rexR, x86ModRMRegIdx rm rexB) := by
  unfold x86DecodeRegOnlyModRM packX86ModRM unpackModRMMod unpackModRMReg unpackModRMRm x86ModRMRegIdx
  have h1 : (rm + 8 * reg + 64 * 3) / 64 % 4 = 3 := by omega
  have h2 : (rm + 8 * reg + 64 * 3) / 8 % 8 = reg := by omega
  have h3 : (rm + 8 * reg + 64 * 3) % 8 = rm := by omega
  have h4 : rexR % 2 = rexR := by omega
  have h5 : rexB % 2 = rexB := by omega
  rw [h1, h2, h3, h4, h5]
  rfl

theorem x86_decode_reg_only_bounds (b rexR rexB r1 r2 : Nat)
    (h : x86DecodeRegOnlyModRM b rexR rexB = some (r1, r2)) :
    r1 < 16 ∧ r2 < 16 := by
  unfold x86DecodeRegOnlyModRM at h
  split at h
  · cases h
    unfold x86ModRMRegIdx unpackModRMReg unpackModRMRm
    omega
  · cases h

theorem x86_decode_reg_only_non_mod3_none (b rexR rexB : Nat) (h : unpackModRMMod b ≠ 3) :
    x86DecodeRegOnlyModRM b rexR rexB = none := by
  unfold x86DecodeRegOnlyModRM
  split
  · exfalso; exact h (by assumption)
  · rfl

theorem arm32_dp_pack_roundtrip (cond op rn rd rm : Nat)
    (hc : cond < 16) (hop : op < 256) (hrn : rn < 16) (hrd : rd < 16) (hrm : rm < 16) :
    let w := packArm32DP cond op rn rd rm
    arm32UnpackCond w = cond ∧ arm32UnpackRn w = rn ∧ arm32UnpackRd w = rd ∧ arm32UnpackRm w = rm := by
  dsimp only [packArm32DP, arm32UnpackCond, arm32UnpackRn, arm32UnpackRd, arm32UnpackRm]; omega

theorem arm32_dp_pack_injective (c1 o1 n1 d1 m1 c2 o2 n2 d2 m2 : Nat)
    (_hc1 : c1 < 16) (ho1 : o1 < 256) (hn1 : n1 < 16) (hd1 : d1 < 16) (hm1 : m1 < 16)
    (_hc2 : c2 < 16) (ho2 : o2 < 256) (hn2 : n2 < 16) (hd2 : d2 < 16) (hm2 : m2 < 16)
    (heq : packArm32DP c1 o1 n1 d1 m1 = packArm32DP c2 o2 n2 d2 m2) :
    c1 = c2 ∧ o1 = o2 ∧ n1 = n2 ∧ d1 = d2 ∧ m1 = m2 := by
  unfold packArm32DP at heq; omega

theorem arm32_unpack_fields_lt_16 (w : Nat) :
    arm32UnpackCond w < 16 ∧ arm32UnpackRn w < 16 ∧ arm32UnpackRd w < 16 ∧ arm32UnpackRm w < 16 := by
  unfold arm32UnpackCond arm32UnpackRn arm32UnpackRd arm32UnpackRm; omega

theorem arm32_cond_always_is_14 :
    arm32UnpackCond (packArm32DP 14 0 0 0 0) = 14 := by
  decide

theorem arm64_add_imm12_pack_roundtrip (sf op sh imm12 rn rd : Nat)
    (_hsf : sf < 2) (_hop : op < 256) (hsh : sh < 2) (himm : imm12 < 4096) (hrn : rn < 32) (hrd : rd < 32) :
    let w := packArm64AddImm12 sf op sh imm12 rn rd
    w % 32 = rd ∧ (w / 32) % 32 = rn ∧ arm64Imm12Field w = imm12 ∧ arm64Shift12Bit w = sh := by
  dsimp only [packArm64AddImm12, arm64Imm12Field, arm64Shift12Bit]; omega

theorem arm64_add_imm12_pack_injective
    (sf1 op1 sh1 i1 n1 d1 sf2 op2 sh2 i2 n2 d2 : Nat)
    (_hsf1 : sf1 < 2) (hop1 : op1 < 256) (hsh1 : sh1 < 2) (hi1 : i1 < 4096) (hn1 : n1 < 32) (hd1 : d1 < 32)
    (_hsf2 : sf2 < 2) (hop2 : op2 < 256) (hsh2 : sh2 < 2) (hi2 : i2 < 4096) (hn2 : n2 < 32) (hd2 : d2 < 32)
    (heq : packArm64AddImm12 sf1 op1 sh1 i1 n1 d1 = packArm64AddImm12 sf2 op2 sh2 i2 n2 d2) :
    sf1 = sf2 ∧ op1 = op2 ∧ sh1 = sh2 ∧ i1 = i2 ∧ n1 = n2 ∧ d1 = d2 := by
  unfold packArm64AddImm12 at heq; omega

theorem arm64_imm12_field_lt_4096 (w : Nat) : arm64Imm12Field w < 4096 := by
  unfold arm64Imm12Field; omega

theorem arm64_effective_imm12_unshifted_lt_4096 (imm12 : Nat) (h : imm12 < 4096) :
    arm64EffectiveImm12 imm12 0 < 4096 := by
  unfold arm64EffectiveImm12; split <;> omega

theorem arm64_effective_imm12_shifted_4k_aligned (imm12 : Nat) :
    arm64EffectiveImm12 imm12 1 % 4096 = 0 := by
  unfold arm64EffectiveImm12; split <;> omega

theorem arm64_effective_imm12_shifted_bound (imm12 : Nat) (h : imm12 < 4096) :
    arm64EffectiveImm12 imm12 1 ≤ 16773120 := by
  unfold arm64EffectiveImm12; split <;> omega

theorem arm64_nop_word_exact_value :
    ARM64_NOP_WORD = 3573751839 ∧ ARM64_NOP_WORD ≠ ARM64_UDF0_WORD := by
  decide

theorem arm64_nop_rd_is_zr :
    ARM64_NOP_WORD % 32 = 31 := by
  decide

theorem raw_byte_stream_len_valid_iff (n : Nat) :
    rawByteStreamLenValid n = true ↔ (1 ≤ n ∧ n ≤ 1048576) := by
  unfold rawByteStreamLenValid
  constructor
  · intro h; exact of_decide_eq_true h
  · intro h; exact decide_eq_true h

/-- Negative control: x86 register-only ModRM decoder rejects memory addressing (`mod = 0, 1, 2`). -/
theorem p9_negctrl_x86_modrm_mem_mod0_rejected :
    x86DecodeRegOnlyModRM (packX86ModRM 0 3 5) 0 0 = none ∧
    x86DecodeRegOnlyModRM (packX86ModRM 1 3 5) 0 0 = none ∧
    x86DecodeRegOnlyModRM (packX86ModRM 2 3 5) 0 0 = none := by
  decide

/-- Negative control: ARM64 `UDF #0` (`0x00000000`) is strictly distinct from `NOP` (`0xD503201F`). -/
theorem p9_negctrl_arm64_udf0_word_not_nop :
    ARM64_UDF0_WORD ≠ ARM64_NOP_WORD ∧ ARM64_UDF0_WORD % 32 = 0 := by
  decide

/-- Negative control: raw byte stream cap rejects empty (`0`) and oversized (`1048577`) streams. -/
theorem p9_negctrl_raw_byte_stream_empty_and_oversized_rejected :
    rawByteStreamLenValid 0 = false ∧ rawByteStreamLenValid 1048577 = false := by
  decide

/-- Negative control: bytes `0x3F` (`63`) and `0x50` (`80`) lie strictly outside the REX prefix band `0x40..0x4F`. -/
theorem p9_negctrl_x86_rex_0x3F_and_0x50_outside_rex (w r x b : Nat)
    (hw : w < 2) (hr : r < 2) (hx : x < 2) (hb : b < 2) :
    packX86Rex w r x b ≠ 63 ∧ packX86Rex w r x b ≠ 80 := by
  unfold packX86Rex; omega

-- =========================================================================
-- 27. Plan 9 ABI, 5-Arch Register-File, Clamped Stack-Frame & `Vec8` Invariants
-- =========================================================================

def p9ClampedLocalFrame (fs : Int) : Int :=
  let c := if fs > 1048576 then 1048576 else if fs > 0 then fs else 0
  if c > 0 then c + 128 else 256

def p9ArchGprSlots : Arch → Nat
  | .arm64   => 31
  | .amd64   => 16
  | .x86_32  => 16
  | .riscv64 => 32
  | .arm32   => 16
  | .wasm    => 41

def amd64ExtVecFlatIdx (reg q : Nat) : Nat := reg * 8 + q

structure Vec8State (α : Type) where
  q0 : α
  q1 : α
  q2 : α
  q3 : α
  q4 : α
  q5 : α
  q6 : α
  q7 : α

def vec8Zero {α : Type} (z : α) : Vec8State α :=
  { q0 := z, q1 := z, q2 := z, q3 := z, q4 := z, q5 := z, q6 := z, q7 := z }

def vec8Get {α : Type} (v : Vec8State α) : Nat → α
  | 0 => v.q0
  | 1 => v.q1
  | 2 => v.q2
  | 3 => v.q3
  | 4 => v.q4
  | 5 => v.q5
  | 6 => v.q6
  | _ => v.q7

def vec8With {α : Type} (v : Vec8State α) (i : Nat) (x : α) : Vec8State α :=
  match i with
  | 0 => { v with q0 := x }
  | 1 => { v with q1 := x }
  | 2 => { v with q2 := x }
  | 3 => { v with q3 := x }
  | 4 => { v with q4 := x }
  | 5 => { v with q5 := x }
  | 6 => { v with q6 := x }
  | _ => { v with q7 := x }

def wasmBrTargetIdx (depth d : Nat) : Nat := (depth - 1) - d
def wasmVspPushSafe (vsp : Nat) : Bool := decide (vsp < 64)
def x87CircIdx (top off : Nat) : Nat := (top + off) % 8

def sveLanesForVL128 : Nat → Nat
  | 1 => 16
  | 2 => 8
  | 4 => 4
  | 8 => 2
  | _ => 0

theorem p9_clamped_frame_lower_bound (fs : Int) :
    129 ≤ p9ClampedLocalFrame fs := by
  unfold p9ClampedLocalFrame; dsimp only; split <;> (try split) <;> (try split) <;> omega

theorem p9_clamped_frame_upper_bound (fs : Int) :
    p9ClampedLocalFrame fs ≤ 1048704 := by
  unfold p9ClampedLocalFrame; dsimp only; split <;> (try split) <;> (try split) <;> omega

theorem p9_clamped_frame_nonpos_is_256 (fs : Int) (h : fs ≤ 0) :
    p9ClampedLocalFrame fs = 256 := by
  unfold p9ClampedLocalFrame; dsimp only; split <;> (try split) <;> (try split) <;> omega

theorem p9_clamped_frame_oversized_saturates (fs : Int) (h : 1048576 ≤ fs) :
    p9ClampedLocalFrame fs = 1048704 := by
  unfold p9ClampedLocalFrame; dsimp only; split <;> (try split) <;> (try split) <;> omega

theorem p9_clamped_frame_mid_exact (fs : Int) (h1 : 1 ≤ fs) (h2 : fs ≤ 1048576) :
    p9ClampedLocalFrame fs = fs + 128 := by
  unfold p9ClampedLocalFrame; dsimp only; split <;> (try split) <;> (try split) <;> omega

theorem p9_clamped_frame_mono_pos (f1 f2 : Int) (h1 : 1 ≤ f1) (h2 : f1 ≤ f2) :
    p9ClampedLocalFrame f1 ≤ p9ClampedLocalFrame f2 := by
  unfold p9ClampedLocalFrame; dsimp only
  split <;> (try split) <;> (try split) <;> (try split) <;> (try split) <;> (try split) <;> omega

theorem p9_clamped_frame_sp_top_nonneg (fs : Int) :
    113 ≤ p9ClampedLocalFrame fs - 16 := by
  have h := p9_clamped_frame_lower_bound fs; omega

theorem p9_arch_gpr_slots_positive (a : Arch) :
    16 ≤ p9ArchGprSlots a := by
  cases a <;> decide

theorem p9_arch_gpr_slots_le_41 (a : Arch) :
    p9ArchGprSlots a ≤ 41 := by
  cases a <;> decide

theorem p9_arch_gpr_slots_exact_table :
    p9ArchGprSlots .arm64 = 31 ∧ p9ArchGprSlots .amd64 = 16 ∧
    p9ArchGprSlots .riscv64 = 32 ∧ p9ArchGprSlots .arm32 = 16 ∧
    p9ArchGprSlots .wasm = 41 := by
  decide

theorem amd64_ext_vec_flat_lt_256 (reg q : Nat) (hr : reg < 32) (hq : q < 8) :
    amd64ExtVecFlatIdx reg q < 256 := by
  unfold amd64ExtVecFlatIdx; omega

theorem amd64_ext_vec_flat_roundtrip (reg q : Nat) (_hr : reg < 32) (hq : q < 8) :
    let idx := amd64ExtVecFlatIdx reg q
    idx / 8 = reg ∧ idx % 8 = q := by
  dsimp only [amd64ExtVecFlatIdx]; omega

theorem amd64_ext_vec_flat_injective (r1 q1 r2 q2 : Nat)
    (hq1 : q1 < 8) (hq2 : q2 < 8)
    (heq : amd64ExtVecFlatIdx r1 q1 = amd64ExtVecFlatIdx r2 q2) :
    r1 = r2 ∧ q1 = q2 := by
  unfold amd64ExtVecFlatIdx at heq; omega

theorem vec8_zero_get_all {α : Type} (z : α) (i : Nat) :
    vec8Get (vec8Zero z) i = z := by
  match i with
  | 0 | 1 | 2 | 3 | 4 | 5 | 6 | _ + 7 => rfl

theorem vec8_with_get_same {α : Type} (v : Vec8State α) (i : Nat) (x : α) (hi : i < 8) :
    vec8Get (vec8With v i x) i = x := by
  match i with
  | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 => rfl
  | _ + 8 => omega

theorem vec8_with_get_other {α : Type} (v : Vec8State α) (i j : Nat) (x : α)
    (hi : i < 8) (hj : j < 8) (hne : i ≠ j) :
    vec8Get (vec8With v i x) j = vec8Get v j := by
  match i, j with
  | 0, 0 | 1, 1 | 2, 2 | 3, 3 | 4, 4 | 5, 5 | 6, 6 | 7, 7 => exfalso; exact hne rfl
  | 0, 1 | 0, 2 | 0, 3 | 0, 4 | 0, 5 | 0, 6 | 0, 7 => rfl
  | 1, 0 | 1, 2 | 1, 3 | 1, 4 | 1, 5 | 1, 6 | 1, 7 => rfl
  | 2, 0 | 2, 1 | 2, 3 | 2, 4 | 2, 5 | 2, 6 | 2, 7 => rfl
  | 3, 0 | 3, 1 | 3, 2 | 3, 4 | 3, 5 | 3, 6 | 3, 7 => rfl
  | 4, 0 | 4, 1 | 4, 2 | 4, 3 | 4, 5 | 4, 6 | 4, 7 => rfl
  | 5, 0 | 5, 1 | 5, 2 | 5, 3 | 5, 4 | 5, 6 | 5, 7 => rfl
  | 6, 0 | 6, 1 | 6, 2 | 6, 3 | 6, 4 | 6, 5 | 6, 7 => rfl
  | 7, 0 | 7, 1 | 7, 2 | 7, 3 | 7, 4 | 7, 5 | 7, 6 => rfl
  | _ + 8, _ => omega
  | _, _ + 8 => omega

theorem vec8_with_overwrite_same {α : Type} (v : Vec8State α) (i : Nat) (x y : α) (hi : i < 8) :
    vec8With (vec8With v i x) i y = vec8With v i y := by
  match i with
  | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 => rfl
  | _ + 8 => omega

theorem vec8_with_comm_distinct {α : Type} (v : Vec8State α) (i j : Nat) (x y : α)
    (hi : i < 8) (hj : j < 8) (hne : i ≠ j) :
    vec8With (vec8With v i x) j y = vec8With (vec8With v j y) i x := by
  match i, j with
  | 0, 0 | 1, 1 | 2, 2 | 3, 3 | 4, 4 | 5, 5 | 6, 6 | 7, 7 => exfalso; exact hne rfl
  | 0, 1 | 0, 2 | 0, 3 | 0, 4 | 0, 5 | 0, 6 | 0, 7 => rfl
  | 1, 0 | 1, 2 | 1, 3 | 1, 4 | 1, 5 | 1, 6 | 1, 7 => rfl
  | 2, 0 | 2, 1 | 2, 3 | 2, 4 | 2, 5 | 2, 6 | 2, 7 => rfl
  | 3, 0 | 3, 1 | 3, 2 | 3, 4 | 3, 5 | 3, 6 | 3, 7 => rfl
  | 4, 0 | 4, 1 | 4, 2 | 4, 3 | 4, 5 | 4, 6 | 4, 7 => rfl
  | 5, 0 | 5, 1 | 5, 2 | 5, 3 | 5, 4 | 5, 6 | 5, 7 => rfl
  | 6, 0 | 6, 1 | 6, 2 | 6, 3 | 6, 4 | 6, 5 | 6, 7 => rfl
  | 7, 0 | 7, 1 | 7, 2 | 7, 3 | 7, 4 | 7, 5 | 7, 6 => rfl
  | _ + 8, _ => omega
  | _, _ + 8 => omega

theorem wasm_br_target_idx_lt_depth (depth d : Nat) (hd : d < depth) :
    wasmBrTargetIdx depth d < depth := by
  unfold wasmBrTargetIdx; omega

theorem wasm_br_target_idx_zero_is_top (depth : Nat) (h : 0 < depth) :
    wasmBrTargetIdx depth 0 = depth - 1 := by
  unfold wasmBrTargetIdx; omega

theorem wasm_br_target_idx_max_is_bottom (depth : Nat) (h : 0 < depth) :
    wasmBrTargetIdx depth (depth - 1) = 0 := by
  unfold wasmBrTargetIdx; omega

theorem wasm_br_target_idx_injective (depth d1 d2 : Nat)
    (h1 : d1 < depth) (h2 : d2 < depth)
    (heq : wasmBrTargetIdx depth d1 = wasmBrTargetIdx depth d2) :
    d1 = d2 := by
  unfold wasmBrTargetIdx at heq; omega

theorem wasm_vsp_push_safe_iff (vsp : Nat) :
    wasmVspPushSafe vsp = true ↔ vsp < 64 := by
  unfold wasmVspPushSafe
  constructor
  · intro h; exact of_decide_eq_true h
  · intro h; exact decide_eq_true h

theorem wasm_vsp_push_pop_roundtrip (vsp : Nat) (h : vsp < 64) :
    (vsp + 1) - 1 = vsp ∧ vsp + 1 ≤ 64 := by
  omega

theorem x87_circ_idx_lt_8 (top off : Nat) :
    x87CircIdx top off < 8 := by
  unfold x87CircIdx; omega

theorem x87_circ_idx_zero_eq_mod8 (top : Nat) :
    x87CircIdx top 0 = top % 8 := by
  unfold x87CircIdx; omega

theorem x87_push_pop_top_roundtrip (top : Nat) :
    ((top + 7) % 8 + 1) % 8 = top % 8 := by
  omega

theorem x87_pop_push_top_roundtrip (top : Nat) :
    ((top + 1) % 8 + 7) % 8 = top % 8 := by
  omega

theorem sve_vl128_lanes_mul_ew_eq_16 (ew : Nat) (h : ew = 1 ∨ ew = 2 ∨ ew = 4 ∨ ew = 8) :
    sveLanesForVL128 ew * ew = 16 := by
  rcases h with rfl | rfl | rfl | rfl <;> decide

theorem sve_vl128_lanes_le_16 (ew : Nat) :
    sveLanesForVL128 ew ≤ 16 := by
  match ew with
  | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 => decide
  | _ + 9 => exact Nat.zero_le 16

theorem sve_vl128_lanes_invalid_zero (ew : Nat) (h1 : ew ≠ 1) (h2 : ew ≠ 2) (h4 : ew ≠ 4) (h8 : ew ≠ 8) :
    sveLanesForVL128 ew = 0 := by
  match ew with
  | 1 | 2 | 4 | 8 => omega
  | 0 | 3 | 5 | 6 | 7 | _ + 9 => rfl

/-- Negative control: Wasm stack pointer `vsp = 64` fails the push guard (`< 64`). -/
theorem p9_negctrl_wasm_vsp_64_push_rejected :
    wasmVspPushSafe 64 = false ∧ wasmVspPushSafe 65 = false := by
  decide

/-- Negative control: an out-of-range vector register `reg = 32` overflows the 256-slot flat table. -/
theorem p9_negctrl_amd64_ext_vec_oob_reg_exceeds_255 :
    256 ≤ amd64ExtVecFlatIdx 32 0 := by
  decide

/-- Negative control: without clamping, `frame_size = INT64_MAX` overflows `+ 128`, whereas `p9ClampedLocalFrame` caps cleanly. -/
theorem p9_negctrl_unclamped_huge_frame_overflows_i64 :
    INT64_MAX < INT64_MAX + 128 ∧ p9ClampedLocalFrame INT64_MAX = 1048704 := by
  decide

/-- Negative control: SVE element width `ew = 3` is rejected (returns `0` lanes). -/
theorem p9_negctrl_sve_ew3_rejected :
    sveLanesForVL128 0 = 0 ∧ sveLanesForVL128 3 = 0 ∧ sveLanesForVL128 16 = 0 := by
  decide

-- =========================================================================
-- 28. Relocation Safety, Static Object Layout & Darwin `libc_*` Tailcall Rewriting
-- =========================================================================

def p9RelocWithinBlob (off w blobSz : Nat) : Bool :=
  decide (off + w ≤ blobSz ∧ (w = 4 ∨ w = 8))

def p9RelocsDisjoint (o1 w1 o2 w2 : Nat) : Bool :=
  decide (o1 + w1 ≤ o2 ∨ o2 + w2 ≤ o1)

def sysvAmd64ArgGpr : Nat → Option Nat
  | 0 => some 7 -- DI
  | 1 => some 6 -- SI
  | 2 => some 2 -- DX
  | 3 => some 1 -- CX
  | 4 => some 8 -- R8
  | 5 => some 9 -- R9
  | _ => none

def darwinArm64ArgGpr (i : Nat) : Option Nat :=
  if i < 8 then some i else none

def p9SysvArgCountValid (n : Nat) : Bool := decide (n ≤ 6)

theorem p9_reloc_within_blob_iff (off w blobSz : Nat) :
    p9RelocWithinBlob off w blobSz = true ↔ (off + w ≤ blobSz ∧ (w = 4 ∨ w = 8)) := by
  unfold p9RelocWithinBlob
  constructor
  · intro h; exact of_decide_eq_true h
  · intro h; exact decide_eq_true h

theorem p9_reloc_within_blob_byte_safe (off w blobSz j : Nat)
    (h : p9RelocWithinBlob off w blobSz = true) (hj : j < w) :
    off + j < blobSz := by
  have hp := of_decide_eq_true h; omega

theorem p9_reloc_within_blob_4_aligned_safe (off blobSz : Nat) (h : off + 4 ≤ blobSz) :
    p9RelocWithinBlob off 4 blobSz = true := by
  unfold p9RelocWithinBlob; exact decide_eq_true (And.intro h (Or.inl rfl))

theorem p9_reloc_within_blob_8_aligned_safe (off blobSz : Nat) (h : off + 8 ≤ blobSz) :
    p9RelocWithinBlob off 8 blobSz = true := by
  unfold p9RelocWithinBlob; exact decide_eq_true (And.intro h (Or.inr rfl))

theorem p9_relocs_disjoint_symm (o1 w1 o2 w2 : Nat) :
    p9RelocsDisjoint o1 w1 o2 w2 = p9RelocsDisjoint o2 w2 o1 w1 := by
  unfold p9RelocsDisjoint
  by_cases h : o1 + w1 ≤ o2 ∨ o2 + w2 ≤ o1
  · have h2 : o2 + w2 ≤ o1 ∨ o1 + w1 ≤ o2 := by omega
    rw [decide_eq_true h, decide_eq_true h2]
  · have h2 : ¬(o2 + w2 ≤ o1 ∨ o1 + w1 ≤ o2) := by omega
    rw [decide_eq_false h, decide_eq_false h2]

theorem p9_relocs_disjoint_irrefl (o w : Nat) (hw : 0 < w) :
    p9RelocsDisjoint o w o w = false := by
  unfold p9RelocsDisjoint; exact decide_eq_false (by omega)

theorem p9_relocs_disjoint_adjacent (o w1 w2 : Nat) :
    p9RelocsDisjoint o w1 (o + w1) w2 = true := by
  unfold p9RelocsDisjoint; exact decide_eq_true (by omega)

theorem p9_relocs_disjoint_no_shared_byte (o1 w1 o2 w2 b : Nat)
    (hd : p9RelocsDisjoint o1 w1 o2 w2 = true)
    (h1 : o1 ≤ b ∧ b < o1 + w1) (h2 : o2 ≤ b ∧ b < o2 + w2) :
    False := by
  have hp := of_decide_eq_true hd; omega

theorem p9_relocs_chain_three_disjoint (o1 w1 o2 w2 o3 w3 : Nat)
    (h12 : o1 + w1 ≤ o2) (h23 : o2 + w2 ≤ o3) :
    p9RelocsDisjoint o1 w1 o3 w3 = true := by
  unfold p9RelocsDisjoint; exact decide_eq_true (by omega)

theorem alignUp_ge_self_pow2 (n a : Nat) (ha : a = 1 ∨ a = 2 ∨ a = 4 ∨ a = 8 ∨ a = 16) :
    n ≤ alignUp n a := by
  unfold alignUp
  rcases ha with rfl | rfl | rfl | rfl | rfl <;> (dsimp only; split <;> omega)

theorem alignUp_divisible_pow2 (n a : Nat) (ha : a = 1 ∨ a = 2 ∨ a = 4 ∨ a = 8 ∨ a = 16) :
    alignUp n a % a = 0 := by
  unfold alignUp
  rcases ha with rfl | rfl | rfl | rfl | rfl <;> (dsimp only; split <;> omega)

theorem alignUp_idempotent_pow2 (n a : Nat) (ha : a = 1 ∨ a = 2 ∨ a = 4 ∨ a = 8 ∨ a = 16) :
    alignUp (alignUp n a) a = alignUp n a := by
  unfold alignUp
  rcases ha with rfl | rfl | rfl | rfl | rfl <;> (dsimp only; split <;> (try split) <;> omega)

theorem alignUp_mono_pow2 (n1 n2 a : Nat) (hle : n1 ≤ n2)
    (ha : a = 1 ∨ a = 2 ∨ a = 4 ∨ a = 8 ∨ a = 16) :
    alignUp n1 a ≤ alignUp n2 a := by
  unfold alignUp
  rcases ha with rfl | rfl | rfl | rfl | rfl <;> (dsimp only; split <;> split <;> omega)

theorem alignUp_zero_is_zero (a : Nat) (ha : a = 1 ∨ a = 2 ∨ a = 4 ∨ a = 8 ∨ a = 16) :
    alignUp 0 a = 0 := by
  rcases ha with rfl | rfl | rfl | rfl | rfl <;> decide

theorem alignUp_8_of_multiple_unchanged (k : Nat) :
    alignUp (k * 8) 8 = k * 8 := by
  unfold alignUp; dsimp only; split <;> omega

theorem alignUp_16_divisible_by_8_and_4 (n : Nat) :
    alignUp n 16 % 8 = 0 ∧ alignUp n 16 % 4 = 0 := by
  unfold alignUp; dsimp only; split <;> omega

theorem sysv_amd64_arg_gpr_lt_16 (i r : Nat) (h : sysvAmd64ArgGpr i = some r) :
    r < 16 := by
  match i with
  | 0 | 1 | 2 | 3 | 4 | 5 => cases h; decide
  | _ + 6 => cases h

theorem sysv_amd64_arg_gpr_injective (i j r : Nat)
    (hi : sysvAmd64ArgGpr i = some r) (hj : sysvAmd64ArgGpr j = some r) :
    i = j := by
  match i, j with
  | 0, 0 | 1, 1 | 2, 2 | 3, 3 | 4, 4 | 5, 5 => rfl
  | 0, 1 | 0, 2 | 0, 3 | 0, 4 | 0, 5
  | 1, 0 | 1, 2 | 1, 3 | 1, 4 | 1, 5
  | 2, 0 | 2, 1 | 2, 3 | 2, 4 | 2, 5
  | 3, 0 | 3, 1 | 3, 2 | 3, 4 | 3, 5
  | 4, 0 | 4, 1 | 4, 2 | 4, 3 | 4, 5
  | 5, 0 | 5, 1 | 5, 2 | 5, 3 | 5, 4 =>
    cases hi; cases hj
  | _ + 6, _ => cases hi
  | _, _ + 6 => cases hj

theorem sysv_amd64_arg_gpr_never_sp_or_bp (i r : Nat) (h : sysvAmd64ArgGpr i = some r) :
    r ≠ 4 ∧ r ≠ 5 := by
  match i with
  | 0 | 1 | 2 | 3 | 4 | 5 => cases h; decide
  | _ + 6 => cases h

theorem sysv_amd64_arg_gpr_never_ax (i r : Nat) (h : sysvAmd64ArgGpr i = some r) :
    r ≠ 0 := by
  match i with
  | 0 | 1 | 2 | 3 | 4 | 5 => cases h; decide
  | _ + 6 => cases h

theorem sysv_amd64_arg_gpr_overflow_none (i : Nat) (h : 6 ≤ i) :
    sysvAmd64ArgGpr i = none := by
  match i with
  | 0 | 1 | 2 | 3 | 4 | 5 => omega
  | _ + 6 => rfl

theorem sysv_amd64_arg_gpr_all_caller_saved (i r : Nat) (h : sysvAmd64ArgGpr i = some r) :
    isCallerSavedGpr .amd64 r = true := by
  match i with
  | 0 | 1 | 2 | 3 | 4 | 5 => cases h; decide
  | _ + 6 => cases h

theorem darwin_arm64_arg_gpr_lt_31 (i r : Nat) (h : darwinArm64ArgGpr i = some r) :
    r < 31 := by
  unfold darwinArm64ArgGpr at h
  split at h
  · cases h; omega
  · cases h

theorem darwin_arm64_arg_gpr_injective (i j r : Nat)
    (hi : darwinArm64ArgGpr i = some r) (hj : darwinArm64ArgGpr j = some r) :
    i = j := by
  unfold darwinArm64ArgGpr at hi hj
  split at hi <;> split at hj
  · cases hi; cases hj; rfl
  · cases hj
  · cases hi
  · cases hi

theorem darwin_arm64_arg_gpr_never_fp_or_lr (i r : Nat) (h : darwinArm64ArgGpr i = some r) :
    r ≠ 29 ∧ r ≠ 30 := by
  unfold darwinArm64ArgGpr at h
  split at h
  · cases h; omega
  · cases h

theorem darwin_arm64_arg_gpr_overflow_none (i : Nat) (h : 8 ≤ i) :
    darwinArm64ArgGpr i = none := by
  unfold darwinArm64ArgGpr
  split
  · omega
  · rfl

theorem p9_sysv_arg_count_valid_iff (n : Nat) :
    p9SysvArgCountValid n = true ↔ n ≤ 6 := by
  unfold p9SysvArgCountValid
  constructor
  · intro h; exact of_decide_eq_true h
  · intro h; exact decide_eq_true h

/-- Negative control: relocation crossing the end of a static blob is rejected. -/
theorem p9_negctrl_reloc_crossing_blob_end_rejected :
    p9RelocWithinBlob 12 8 16 = false ∧ p9RelocWithinBlob 16 4 16 = false := by
  decide

/-- Negative control: unsupported relocation widths (`1`, `3`, `16`) are rejected. -/
theorem p9_negctrl_reloc_width_3_rejected :
    p9RelocWithinBlob 0 1 64 = false ∧ p9RelocWithinBlob 0 3 64 = false ∧ p9RelocWithinBlob 0 16 64 = false := by
  decide

/-- Negative control: overlapping relocations are rejected by `p9RelocsDisjoint`. -/
theorem p9_negctrl_overlapping_relocs_rejected :
    p9RelocsDisjoint 0 8 4 8 = false ∧ p9RelocsDisjoint 8 8 12 4 = false := by
  decide

-- =========================================================================
-- 29. `.kbc v2 FACT` Join Lattice, Memory-Version Invalidation & Emission Soundness
-- =========================================================================

def minInt (a b : Int) : Int := if a ≤ b then a else b
def maxInt (a b : Int) : Int := if a ≤ b then b else a
def minNat (a b : Nat) : Nat := if a ≤ b then a else b

def rangeJoin (lo1 hi1 lo2 hi2 : Int) : Int × Int := (minInt lo1 lo2, maxInt hi1 hi2)
def alignedJoin (a1 a2 : Nat) : Nat := minNat a1 a2
def nonNullJoin (nn1 nn2 : Bool) : Bool := nn1 && nn2

def memFactValidAt (factVer curVer : Nat) : Bool := decide (factVer = curVer)
def memVersionStep (curVer : Nat) : Bool → Nat
  | true  => curVer
  | false => curVer + 1

def kbcFactSectionHeaderPack (count flags : Nat) : Nat := count + 65536 * flags

theorem minInt_comm (a b : Int) : minInt a b = minInt b a := by
  unfold minInt; split <;> split <;> omega

theorem maxInt_comm (a b : Int) : maxInt a b = maxInt b a := by
  unfold maxInt; split <;> split <;> omega

theorem minInt_assoc (a b c : Int) : minInt (minInt a b) c = minInt a (minInt b c) := by
  unfold minInt; split <;> (try split) <;> (try split) <;> (try split) <;> omega

theorem maxInt_assoc (a b c : Int) : maxInt (maxInt a b) c = maxInt a (maxInt b c) := by
  unfold maxInt; split <;> (try split) <;> (try split) <;> (try split) <;> omega

theorem minInt_idem (a : Int) : minInt a a = a := by
  unfold minInt; split <;> omega

theorem maxInt_idem (a : Int) : maxInt a a = a := by
  unfold maxInt; split <;> omega

theorem rangeJoin_comm (lo1 hi1 lo2 hi2 : Int) :
    rangeJoin lo1 hi1 lo2 hi2 = rangeJoin lo2 hi2 lo1 hi1 := by
  unfold rangeJoin
  rw [minInt_comm lo1 lo2, maxInt_comm hi1 hi2]

theorem rangeJoin_idem (lo hi : Int) :
    rangeJoin lo hi lo hi = (lo, hi) := by
  unfold rangeJoin
  rw [minInt_idem, maxInt_idem]

theorem rangeJoin_valid_nonempty (lo1 hi1 lo2 hi2 : Int)
    (h1 : lo1 ≤ hi1) (h2 : lo2 ≤ hi2) :
    (rangeJoin lo1 hi1 lo2 hi2).1 ≤ (rangeJoin lo1 hi1 lo2 hi2).2 := by
  unfold rangeJoin minInt maxInt; dsimp only; split <;> split <;> omega

theorem rangeJoin_sound_left (lo1 hi1 lo2 hi2 x : Int) (hx : lo1 ≤ x ∧ x ≤ hi1) :
    (rangeJoin lo1 hi1 lo2 hi2).1 ≤ x ∧ x ≤ (rangeJoin lo1 hi1 lo2 hi2).2 := by
  unfold rangeJoin minInt maxInt; dsimp only; split <;> split <;> omega

theorem rangeJoin_sound_right (lo1 hi1 lo2 hi2 x : Int) (hx : lo2 ≤ x ∧ x ≤ hi2) :
    (rangeJoin lo1 hi1 lo2 hi2).1 ≤ x ∧ x ≤ (rangeJoin lo1 hi1 lo2 hi2).2 := by
  unfold rangeJoin minInt maxInt; dsimp only; split <;> split <;> omega

theorem rangeJoin_preserves_nonneg (lo1 hi1 lo2 hi2 : Int) (h1 : 0 ≤ lo1) (h2 : 0 ≤ lo2) :
    0 ≤ (rangeJoin lo1 hi1 lo2 hi2).1 := by
  unfold rangeJoin minInt; dsimp only; split <;> omega

theorem rangeJoin_preserves_narrow_i32 (lo1 hi1 lo2 hi2 : Int)
    (h1 : -2147483648 ≤ lo1 ∧ hi1 ≤ 2147483647)
    (h2 : -2147483648 ≤ lo2 ∧ hi2 ≤ 2147483647) :
    -2147483648 ≤ (rangeJoin lo1 hi1 lo2 hi2).1 ∧ (rangeJoin lo1 hi1 lo2 hi2).2 ≤ 2147483647 := by
  unfold rangeJoin minInt maxInt; dsimp only; split <;> split <;> omega

theorem rangeJoin_preserves_u32 (lo1 hi1 lo2 hi2 : Int)
    (h1 : 0 ≤ lo1 ∧ hi1 ≤ 4294967295)
    (h2 : 0 ≤ lo2 ∧ hi2 ≤ 4294967295) :
    0 ≤ (rangeJoin lo1 hi1 lo2 hi2).1 ∧ (rangeJoin lo1 hi1 lo2 hi2).2 ≤ 4294967295 := by
  unfold rangeJoin minInt maxInt; dsimp only; split <;> split <;> omega

theorem rangeJoin_preserves_pos_nonzero (lo1 hi1 lo2 hi2 : Int)
    (h1 : 1 ≤ lo1 ∧ lo1 ≤ hi1) (h2 : 1 ≤ lo2 ∧ lo2 ≤ hi2) :
    p9NonzeroRangeValid (rangeJoin lo1 hi1 lo2 hi2).1 (rangeJoin lo1 hi1 lo2 hi2).2 = true := by
  unfold p9NonzeroRangeValid rangeJoin minInt maxInt; dsimp only
  split <;> split <;> exact decide_eq_true (by omega)

theorem rangeJoin_preserves_neg_nonzero (lo1 hi1 lo2 hi2 : Int)
    (h1 : lo1 ≤ hi1 ∧ hi1 ≤ -1) (h2 : lo2 ≤ hi2 ∧ hi2 ≤ -1) :
    p9NonzeroRangeValid (rangeJoin lo1 hi1 lo2 hi2).1 (rangeJoin lo1 hi1 lo2 hi2).2 = true := by
  unfold p9NonzeroRangeValid rangeJoin minInt maxInt; dsimp only
  split <;> split <;> exact decide_eq_true (by omega)

theorem rangeJoin_subsumed_by_common_bound (lo1 hi1 lo2 hi2 L H : Int)
    (h1 : L ≤ lo1 ∧ hi1 ≤ H) (h2 : L ≤ lo2 ∧ hi2 ≤ H) :
    L ≤ (rangeJoin lo1 hi1 lo2 hi2).1 ∧ (rangeJoin lo1 hi1 lo2 hi2).2 ≤ H := by
  unfold rangeJoin minInt maxInt; dsimp only; split <;> split <;> omega

theorem nonNullJoin_comm (a b : Bool) : nonNullJoin a b = nonNullJoin b a := by
  cases a <;> cases b <;> rfl

theorem nonNullJoin_assoc (a b c : Bool) :
    nonNullJoin (nonNullJoin a b) c = nonNullJoin a (nonNullJoin b c) := by
  cases a <;> cases b <;> cases c <;> rfl

theorem nonNullJoin_idem (a : Bool) : nonNullJoin a a = a := by
  cases a <;> rfl

theorem nonNullJoin_true_iff (a b : Bool) :
    nonNullJoin a b = true ↔ (a = true ∧ b = true) := by
  cases a <;> cases b <;> decide

theorem alignedJoin_comm (a b : Nat) : alignedJoin a b = alignedJoin b a := by
  unfold alignedJoin minNat; split <;> split <;> omega

theorem alignedJoin_idem (a : Nat) : alignedJoin a a = a := by
  unfold alignedJoin minNat; split <;> omega

theorem alignedJoin_le_both (a b : Nat) : alignedJoin a b ≤ a ∧ alignedJoin a b ≤ b := by
  unfold alignedJoin minNat; split <;> omega

theorem alignedJoin_pow2_divides_both (a1 a2 x y : Nat)
    (ha1 : a1 = 1 ∨ a1 = 2 ∨ a1 = 4 ∨ a1 = 8 ∨ a1 = 16)
    (ha2 : a2 = 1 ∨ a2 = 2 ∨ a2 = 4 ∨ a2 = 8 ∨ a2 = 16)
    (hx : x % a1 = 0) (hy : y % a2 = 0) :
    x % alignedJoin a1 a2 = 0 ∧ y % alignedJoin a1 a2 = 0 := by
  unfold alignedJoin minNat
  rcases ha1 with rfl | rfl | rfl | rfl | rfl <;>
    rcases ha2 with rfl | rfl | rfl | rfl | rfl <;>
    (split <;> omega)

theorem memFactValidAt_refl (v : Nat) : memFactValidAt v v = true := by
  unfold memFactValidAt; exact decide_eq_true rfl

theorem memVersionStep_aliasing_write_invalidates (v : Nat) :
    memFactValidAt v (memVersionStep v false) = false := by
  unfold memFactValidAt; dsimp only [memVersionStep]; exact decide_eq_false (by omega)

theorem memVersionStep_disjoint_write_preserves (v : Nat) :
    memFactValidAt v (memVersionStep v true) = true := by
  unfold memFactValidAt; dsimp only [memVersionStep]; exact decide_eq_true rfl

theorem memVersionStep_monotonic (v : Nat) (d : Bool) :
    v ≤ memVersionStep v d := by
  cases d <;> (dsimp only [memVersionStep]; omega)

theorem kbc_fact_section_header_roundtrip (count flags : Nat)
    (hc : count < 65536) (_hf : flags < 65536) :
    let w := kbcFactSectionHeaderPack count flags
    w % 65536 = count ∧ w / 65536 = flags := by
  dsimp only [kbcFactSectionHeaderPack]; omega

theorem kbc_fact_section_header_injective (c1 f1 c2 f2 : Nat)
    (hc1 : c1 < 65536) (hc2 : c2 < 65536)
    (heq : kbcFactSectionHeaderPack c1 f1 = kbcFactSectionHeaderPack c2 f2) :
    c1 = c2 ∧ f1 = f2 := by
  unfold kbcFactSectionHeaderPack at heq; omega

/-- Negative control: joining `[-5, -1]` with `[1, 5]` yields `[-5, 5]`, which MUST drop `NonZero`. -/
theorem p9_negctrl_rangeJoin_opposite_signs_loses_nonzero :
    p9NonzeroRangeValid (-5) (-1) = true ∧
    p9NonzeroRangeValid 1 5 = true ∧
    p9NonzeroRangeValid (rangeJoin (-5) (-1) 1 5).1 (rangeJoin (-5) (-1) 1 5).2 = false := by
  decide

/-- Negative control: joining `[0, 10]` with `[0, 2^32]` loses `NarrowI32` NSW safety. -/
theorem p9_negctrl_rangeJoin_wide_loses_narrow_i32 :
    (rangeJoin 0 10 0 4294967296).2 > 2147483647 := by
  decide

/-- Negative control: joining `NonNull = true` with `NonNull = false` drops `NonNull`. -/
theorem p9_negctrl_nonNullJoin_unknown_drops_nonnull :
    nonNullJoin true false = false ∧ nonNullJoin false true = false := by
  decide

/-- Negative control: a memory fact tagged with an older version `v` is rejected after any aliasing write. -/
theorem p9_negctrl_stale_mem_version_rejected (v k : Nat) :
    memFactValidAt v (v + k + 1) = false := by
  unfold memFactValidAt; exact decide_eq_false (by omega)

-- =========================================================================
-- 30. IEEE-754 Bit-Exact Lowering (`F32`/`F64` Bitfields, Sign Ops, NaN/±0.0, Flags & `trunc_sat`)
-- =========================================================================

def POW2_23 : Nat := 8388608
def POW2_31 : Nat := 2147483648
def POW2_32 : Nat := 4294967296
def POW2_52 : Nat := 4503599627370496
def POW2_63 : Nat := 9223372036854775808
def POW2_64 : Nat := 18446744073709551616

def packF64 (s e m : Nat) : Nat := m + POW2_52 * e + POW2_63 * s
def f64Sign (b : Nat) : Nat := (b / POW2_63) % 2
def f64Exp  (b : Nat) : Nat := (b / POW2_52) % 2048
def f64Mant (b : Nat) : Nat := b % POW2_52

def packF32 (s e m : Nat) : Nat := m + POW2_23 * e + POW2_31 * s
def f32Sign (b : Nat) : Nat := (b / POW2_31) % 2
def f32Exp  (b : Nat) : Nat := (b / POW2_23) % 256
def f32Mant (b : Nat) : Nat := b % POW2_23

def f64IsFinite  (b : Nat) : Bool := decide (f64Exp b ≤ 2046)
def f64IsInf     (b : Nat) : Bool := decide (f64Exp b = 2047 ∧ f64Mant b = 0)
def f64IsNaN     (b : Nat) : Bool := decide (f64Exp b = 2047 ∧ f64Mant b ≠ 0)
def f64IsPosZero (b : Nat) : Bool := decide (b = 0)
def f64IsNegZero (b : Nat) : Bool := decide (b = POW2_63)

def f64AbsBits (b : Nat) : Nat := b % POW2_63
def f64NegBits (b : Nat) : Nat := if b < POW2_63 then b + POW2_63 else b - POW2_63
def f64CopysignBits (mag sgn : Nat) : Nat :=
  if (sgn / POW2_63) % 2 = 0 then mag % POW2_63 else mag % POW2_63 + POW2_63

def F64_POS_ZERO : Nat := 0
def F64_NEG_ZERO : Nat := 9223372036854775808
def F64_POS_INF  : Nat := 9218868437227405312
def F64_NEG_INF  : Nat := 18442240474082181120
def F64_QNAN     : Nat := 9221120237041090560
def F64_NEG_1_5  : Nat := 13826050856027422720

/-- ARM64 `FMAXD` exact special-case bit model (IEEE-754-2008: propagates NaN; `+0.0 > -0.0`). -/
def arm64FmaxdModel (a b : Nat) : Nat :=
  if f64IsNaN a then a
  else if f64IsNaN b then b
  else if (a = F64_POS_ZERO ∧ b = F64_NEG_ZERO) ∨ (a = F64_NEG_ZERO ∧ b = F64_POS_ZERO) then F64_POS_ZERO
  else a

/-- AMD64 `MAXSD` exact special-case bit model (`MAXSD src, dst`: returns second operand on NaN or `±0.0`). -/
def amd64MaxsdModel (a b : Nat) : Nat :=
  if f64IsNaN a ∨ f64IsNaN b then b
  else if (a = F64_POS_ZERO ∧ b = F64_NEG_ZERO) ∨ (a = F64_NEG_ZERO ∧ b = F64_POS_ZERO) then b
  else a

/-- ARM64 `FCMPD` NZCV 4-bit architectural flag code (`less=8`, `equal=6`, `greater=2`, `unordered=12`). -/
def arm64FcmpCode : FcmpRel → Nat
  | .less      => 8
  | .equal     => 6
  | .greater   => 2
  | .unordered => 12

/-- AMD64 `UCOMISD` ZF/PF/CF architectural flag code (`less=1`, `equal=2`, `greater=0`, `unordered=3`). -/
def amd64UcomisdCode : FcmpRel → Nat
  | .greater   => 0
  | .less      => 1
  | .equal     => 2
  | .unordered => 3

/-- Saturating integer clamp modeling `trunc_sat` lowering (`[lo, hi]`). -/
def truncSatClamp (lo hi x : Int) : Int :=
  if x < lo then lo else if x > hi then hi else x

theorem f64_pack_lt_pow2_64 (s e m : Nat) (hs : s < 2) (he : e < 2048) (hm : m < POW2_52) :
    packF64 s e m < POW2_64 := by
  unfold packF64 POW2_52 POW2_63 POW2_64 at *; omega

theorem f64_pack_roundtrip (s e m : Nat) (hs : s < 2) (he : e < 2048) (hm : m < POW2_52) :
    let b := packF64 s e m
    f64Sign b = s ∧ f64Exp b = e ∧ f64Mant b = m := by
  dsimp only [packF64, f64Sign, f64Exp, f64Mant, POW2_52, POW2_63] at *; omega

theorem f64_pack_injective (s1 e1 m1 s2 e2 m2 : Nat)
    (_hs1 : s1 < 2) (he1 : e1 < 2048) (hm1 : m1 < POW2_52)
    (_hs2 : s2 < 2) (he2 : e2 < 2048) (hm2 : m2 < POW2_52)
    (heq : packF64 s1 e1 m1 = packF64 s2 e2 m2) :
    s1 = s2 ∧ e1 = e2 ∧ m1 = m2 := by
  unfold packF64 POW2_52 POW2_63 at *; omega

theorem f32_pack_lt_pow2_32 (s e m : Nat) (hs : s < 2) (he : e < 256) (hm : m < POW2_23) :
    packF32 s e m < POW2_32 := by
  unfold packF32 POW2_23 POW2_31 POW2_32 at *; omega

theorem f32_pack_roundtrip (s e m : Nat) (hs : s < 2) (he : e < 256) (hm : m < POW2_23) :
    let b := packF32 s e m
    f32Sign b = s ∧ f32Exp b = e ∧ f32Mant b = m := by
  dsimp only [packF32, f32Sign, f32Exp, f32Mant, POW2_23, POW2_31] at *; omega

theorem f32_pack_injective (s1 e1 m1 s2 e2 m2 : Nat)
    (_hs1 : s1 < 2) (he1 : e1 < 256) (hm1 : m1 < POW2_23)
    (_hs2 : s2 < 2) (he2 : e2 < 256) (hm2 : m2 < POW2_23)
    (heq : packF32 s1 e1 m1 = packF32 s2 e2 m2) :
    s1 = s2 ∧ e1 = e2 ∧ m1 = m2 := by
  unfold packF32 POW2_23 POW2_31 at *; omega

theorem f64_classification_exhaustive (b : Nat) :
    f64IsFinite b = true ∨ f64IsInf b = true ∨ f64IsNaN b = true := by
  unfold f64IsFinite f64IsInf f64IsNaN f64Exp f64Mant
  by_cases h1 : (b / POW2_52) % 2048 ≤ 2046
  · exact Or.inl (decide_eq_true h1)
  · by_cases h2 : b % POW2_52 = 0
    · exact Or.inr (Or.inl (decide_eq_true (And.intro (by omega) h2)))
    · exact Or.inr (Or.inr (decide_eq_true (And.intro (by omega) h2)))

theorem f64_finite_not_inf_and_not_nan (b : Nat) (h : f64IsFinite b = true) :
    f64IsInf b = false ∧ f64IsNaN b = false := by
  have hp := of_decide_eq_true h
  unfold f64IsInf f64IsNaN
  exact And.intro (decide_eq_false (by omega)) (decide_eq_false (by omega))

theorem f64_inf_not_nan (b : Nat) (h : f64IsInf b = true) :
    f64IsNaN b = false := by
  have hp := of_decide_eq_true h
  unfold f64IsNaN
  exact decide_eq_false (by omega)

theorem f64_pos_zero_classification :
    f64IsPosZero F64_POS_ZERO = true ∧ f64IsFinite F64_POS_ZERO = true ∧ f64Sign F64_POS_ZERO = 0 := by
  decide

theorem f64_neg_zero_classification :
    f64IsNegZero F64_NEG_ZERO = true ∧ f64IsFinite F64_NEG_ZERO = true ∧ f64Sign F64_NEG_ZERO = 1 := by
  decide

theorem f64_pos_inf_classification :
    f64IsInf F64_POS_INF = true ∧ f64Sign F64_POS_INF = 0 ∧ f64IsFinite F64_POS_INF = false := by
  decide

theorem f64_neg_inf_classification :
    f64IsInf F64_NEG_INF = true ∧ f64Sign F64_NEG_INF = 1 ∧ f64IsFinite F64_NEG_INF = false := by
  decide

theorem f64_qnan_classification :
    f64IsNaN F64_QNAN = true ∧ f64IsFinite F64_QNAN = false ∧ f64IsInf F64_QNAN = false := by
  decide

theorem f64_abs_clears_sign (b : Nat) :
    f64Sign (f64AbsBits b) = 0 := by
  unfold f64Sign f64AbsBits POW2_63; omega

theorem f64_abs_preserves_exp_mant (b : Nat) :
    f64Exp (f64AbsBits b) = f64Exp b ∧ f64Mant (f64AbsBits b) = f64Mant b := by
  unfold f64Exp f64Mant f64AbsBits POW2_52 POW2_63; omega

theorem f64_abs_idempotent (b : Nat) :
    f64AbsBits (f64AbsBits b) = f64AbsBits b := by
  unfold f64AbsBits POW2_63; omega

theorem f64_abs_preserves_classification (b : Nat) :
    f64IsFinite (f64AbsBits b) = f64IsFinite b ∧
    f64IsInf (f64AbsBits b) = f64IsInf b ∧
    f64IsNaN (f64AbsBits b) = f64IsNaN b := by
  have ⟨he, hm⟩ := f64_abs_preserves_exp_mant b
  unfold f64IsFinite f64IsInf f64IsNaN
  rw [he, hm]
  exact ⟨rfl, rfl, rfl⟩

theorem f64_neg_flips_sign (b : Nat) (hb : b < POW2_64) :
    f64Sign (f64NegBits b) = 1 - f64Sign b := by
  unfold f64Sign f64NegBits POW2_63 POW2_64 at *; split <;> omega

theorem f64_neg_preserves_exp_mant (b : Nat) (hb : b < POW2_64) :
    f64Exp (f64NegBits b) = f64Exp b ∧ f64Mant (f64NegBits b) = f64Mant b := by
  unfold f64Exp f64Mant f64NegBits POW2_52 POW2_63 POW2_64 at *; split <;> omega

theorem f64_neg_involutive (b : Nat) (hb : b < POW2_64) :
    f64NegBits (f64NegBits b) = b := by
  unfold f64NegBits POW2_63 POW2_64 at *; split <;> split <;> omega

theorem f64_neg_swaps_zeros :
    f64NegBits F64_POS_ZERO = F64_NEG_ZERO ∧ f64NegBits F64_NEG_ZERO = F64_POS_ZERO := by
  decide

theorem f64_neg_preserves_classification (b : Nat) (hb : b < POW2_64) :
    f64IsFinite (f64NegBits b) = f64IsFinite b ∧
    f64IsInf (f64NegBits b) = f64IsInf b ∧
    f64IsNaN (f64NegBits b) = f64IsNaN b := by
  have ⟨he, hm⟩ := f64_neg_preserves_exp_mant b hb
  unfold f64IsFinite f64IsInf f64IsNaN
  rw [he, hm]
  exact ⟨rfl, rfl, rfl⟩

theorem f64_copysign_exact_fields (mag sgn : Nat) :
    f64Sign (f64CopysignBits mag sgn) = f64Sign sgn ∧
    f64Exp (f64CopysignBits mag sgn) = f64Exp mag ∧
    f64Mant (f64CopysignBits mag sgn) = f64Mant mag := by
  unfold f64CopysignBits f64Sign f64Exp f64Mant POW2_52 POW2_63
  constructor
  · split <;> omega
  · constructor
    · split <;> omega
    · split <;> omega

theorem f64_copysign_self_id (b : Nat) (hb : b < POW2_64) :
    f64CopysignBits b b = b := by
  unfold f64CopysignBits POW2_63 POW2_64 at *
  split <;> omega

theorem f64_copysign_abs_recovers_self (b : Nat) (hb : b < POW2_64) :
    f64CopysignBits (f64AbsBits b) b = b := by
  unfold f64CopysignBits f64AbsBits POW2_63 POW2_64 at *
  split <;> omega

theorem f64_copysign_pos_eq_abs (mag : Nat) :
    f64CopysignBits mag F64_POS_ZERO = f64AbsBits mag := by
  unfold f64CopysignBits f64AbsBits F64_POS_ZERO POW2_63
  split <;> omega

theorem arm64_fmaxd_propagates_qnan_left :
    arm64FmaxdModel F64_QNAN F64_NEG_1_5 = F64_QNAN := by
  decide

theorem arm64_fmaxd_propagates_qnan_right :
    arm64FmaxdModel F64_NEG_1_5 F64_QNAN = F64_QNAN := by
  decide

theorem arm64_fmaxd_signed_zeros_picks_pos :
    arm64FmaxdModel F64_NEG_ZERO F64_POS_ZERO = F64_POS_ZERO ∧
    arm64FmaxdModel F64_POS_ZERO F64_NEG_ZERO = F64_POS_ZERO := by
  decide

theorem amd64_maxsd_qnan_left_returns_second :
    amd64MaxsdModel F64_QNAN F64_NEG_1_5 = F64_NEG_1_5 := by
  decide

theorem amd64_maxsd_signed_zeros_returns_second :
    amd64MaxsdModel F64_POS_ZERO F64_NEG_ZERO = F64_NEG_ZERO ∧
    amd64MaxsdModel F64_NEG_ZERO F64_POS_ZERO = F64_POS_ZERO := by
  decide

theorem arm64_fcmp_code_injective_and_lt_16 (r1 r2 : FcmpRel) :
    arm64FcmpCode r1 < 16 ∧ (arm64FcmpCode r1 = arm64FcmpCode r2 → r1 = r2) := by
  cases r1 <;> cases r2 <;> decide

theorem arm64_fcmp_unordered_is_12 :
    arm64FcmpCode .unordered = 12 := by
  decide

theorem amd64_ucomisd_code_injective_and_lt_16 (r1 r2 : FcmpRel) :
    amd64UcomisdCode r1 < 16 ∧ (amd64UcomisdCode r1 = amd64UcomisdCode r2 → r1 = r2) := by
  cases r1 <;> cases r2 <;> decide

theorem amd64_ucomisd_lt_1_unordered_3 :
    amd64UcomisdCode .less = 1 ∧ amd64UcomisdCode .unordered = 3 := by
  decide

theorem truncSatClamp_in_bounds (lo hi x : Int) (h : lo ≤ hi) :
    lo ≤ truncSatClamp lo hi x ∧ truncSatClamp lo hi x ≤ hi := by
  unfold truncSatClamp; split <;> (try split) <;> omega

theorem truncSatClamp_id_in_range (lo hi x : Int) (h1 : lo ≤ x) (h2 : x ≤ hi) :
    truncSatClamp lo hi x = x := by
  unfold truncSatClamp; split <;> (try split) <;> omega

theorem truncSatClamp_idempotent (lo hi x : Int) (h : lo ≤ hi) :
    truncSatClamp lo hi (truncSatClamp lo hi x) = truncSatClamp lo hi x := by
  have ⟨hb1, hb2⟩ := truncSatClamp_in_bounds lo hi x h
  exact truncSatClamp_id_in_range lo hi (truncSatClamp lo hi x) hb1 hb2

theorem truncSatClamp_mono (lo hi x y : Int) (h : lo ≤ hi) (hxy : x ≤ y) :
    truncSatClamp lo hi x ≤ truncSatClamp lo hi y := by
  unfold truncSatClamp
  split <;> (try split) <;> (try split) <;> (try split) <;> omega

/-- Negative control: `-0.0` and `+0.0` have distinct 64-bit IEEE-754 representations (`2^63 ≠ 0`). -/
theorem p9_negctrl_neg_zero_bits_ne_pos_zero :
    F64_NEG_ZERO ≠ F64_POS_ZERO := by
  decide

/-- Negative control: AMD64 `MAXSD(qNaN, -1.5)` diverges from ARM64 `FMAXD(qNaN, -1.5)` (`-1.5 ≠ qNaN`). -/
theorem p9_negctrl_amd64_maxsd_vs_arm64_fmaxd_diverge_on_nan :
    amd64MaxsdModel F64_QNAN F64_NEG_1_5 ≠ arm64FmaxdModel F64_QNAN F64_NEG_1_5 := by
  decide

/-- Negative control: AMD64 `MAXSD(+0.0, -0.0)` returns `-0.0`, diverging from ARM64 `FMAXD(+0.0, -0.0) = +0.0`. -/
theorem p9_negctrl_amd64_maxsd_vs_arm64_fmaxd_diverge_on_signed_zeros :
    amd64MaxsdModel F64_POS_ZERO F64_NEG_ZERO ≠ arm64FmaxdModel F64_POS_ZERO F64_NEG_ZERO := by
  decide

/-- Negative control: `FABS(-0.0)` clears the sign bit to `+0.0`, strictly distinct from `-0.0`. -/
theorem p9_negctrl_f64_abs_neg_zero_not_neg_zero :
    f64AbsBits F64_NEG_ZERO = F64_POS_ZERO ∧ f64AbsBits F64_NEG_ZERO ≠ F64_NEG_ZERO := by
  decide

-- =========================================================================
-- 31. Tier-3 Extreme Velocity: Borrow-Free SWAR64 Scanner Semantics & Tail Safety
-- =========================================================================

/-- Exact mirror of `p9_swar_word_aligned_end` (`core/kernels/opt_kernels.taut`). -/
def swarAlignedEnd (s e : Nat) : Nat := e - (e - s) % 8

/-- Exact mirror of `p9_swar_lane_offset` (`core/kernels/opt_kernels.taut`). -/
def swarLaneOffset (b l e : Nat) : Nat := if l ≤ e - b then b + l else e

/-- Pack 4 little-endian bytes into a 32-bit natural word. -/
def swarPack4 (b0 b1 b2 b3 : Nat) : Nat :=
  b0 + b1 * 256 + b2 * 65536 + b3 * 16777216

/-- Pack 8 little-endian bytes into a 64-bit natural word (`lo32 + 2^32 * hi32`). -/
def swarPack8 (b0 b1 b2 b3 b4 b5 b6 b7 : Nat) : Nat :=
  swarPack4 b0 b1 b2 b3 + 4294967296 * swarPack4 b4 b5 b6 b7

/-- Extract little-endian byte lanes `0..=7` from a 64-bit natural word via 32-bit halves. -/
def swarLane0 (w : Nat) : Nat := w % 256
def swarLane1 (w : Nat) : Nat := (w / 256) % 256
def swarLane2 (w : Nat) : Nat := (w / 65536) % 256
def swarLane3 (w : Nat) : Nat := (w / 16777216) % 256
def swarLane4 (w : Nat) : Nat := (w / 4294967296) % 256
def swarLane5 (w : Nat) : Nat := ((w / 4294967296) / 256) % 256
def swarLane6 (w : Nat) : Nat := ((w / 4294967296) / 65536) % 256
def swarLane7 (w : Nat) : Nat := ((w / 4294967296) / 16777216) % 256

/-- Replicate a byte `b` across all 8 lanes (`b * 0x0101010101010101`). -/
def swarBroadcast8 (b : Nat) : Nat := b * 0x0101010101010101

/-- Scalar byte-by-byte search over `[pos, finish)` using remaining fuel `rem = finish - pos`. -/
def scalarScanAux (bytes : Nat → Nat) (p : Nat → Bool) : Nat → Nat → Nat
  | pos, 0 => pos
  | pos, rem + 1 => if p (bytes pos) then pos else scalarScanAux bytes p (pos + 1) rem

def scalarScanModel (bytes : Nat → Nat) (start finish : Nat) (p : Nat → Bool) : Nat :=
  scalarScanAux bytes p start (finish - start)

/-- Lowest matching lane (`0..=7`) in an 8-byte word at `base`, or `8` if none matches. -/
def swarFirstHitWord (bytes : Nat → Nat) (base : Nat) (p : Nat → Bool) : Nat :=
  if p (bytes base) then 0
  else if p (bytes (base + 1)) then 1
  else if p (bytes (base + 2)) then 2
  else if p (bytes (base + 3)) then 3
  else if p (bytes (base + 4)) then 4
  else if p (bytes (base + 5)) then 5
  else if p (bytes (base + 6)) then 6
  else if p (bytes (base + 7)) then 7
  else 8

/-- SWAR64 word-loop (processing `words` 8-byte chunks) followed by `<8`-byte scalar tail. -/
def swarScanWordsAux (bytes : Nat → Nat) (p : Nat → Bool) : Nat → Nat → Nat → Nat
  | pos, 0, tail => scalarScanAux bytes p pos tail
  | pos, words + 1, tail =>
      let lane := swarFirstHitWord bytes pos p
      if lane < 8 then pos + lane else swarScanWordsAux bytes p (pos + 8) words tail

def swarScanModel (bytes : Nat → Nat) (start finish : Nat) (p : Nat → Bool) : Nat :=
  swarScanWordsAux bytes p start ((finish - start) / 8) ((finish - start) % 8)

theorem p9_swar_aligned_end_bounds (s e : Nat) (h : s ≤ e) :
    s ≤ swarAlignedEnd s e ∧ swarAlignedEnd s e ≤ e := by
  unfold swarAlignedEnd
  have hm : (e - s) % 8 ≤ e - s := Nat.mod_le (e - s) 8
  omega

theorem p9_swar_aligned_end_tail_lt_8 (s e : Nat) (_h : s ≤ e) :
    e - swarAlignedEnd s e < 8 := by
  unfold swarAlignedEnd
  have hm : (e - s) % 8 < 8 := Nat.mod_lt (e - s) (by decide)
  have hle : (e - s) % 8 ≤ e - s := Nat.mod_le (e - s) 8
  omega

theorem p9_swar_aligned_end_div8 (s e : Nat) (h : s ≤ e) :
    (swarAlignedEnd s e - s) % 8 = 0 := by
  unfold swarAlignedEnd
  have hle : (e - s) % 8 ≤ e - s := Nat.mod_le (e - s) 8
  have hsub : e - (e - s) % 8 - s = 8 * ((e - s) / 8) := by
    have hdm := Nat.div_add_mod (e - s) 8
    omega
  rw [hsub]
  exact Nat.mul_mod_right 8 ((e - s) / 8)

theorem p9_swar_aligned_end_partition (s e : Nat) (h : s ≤ e) :
    swarAlignedEnd s e + (e - swarAlignedEnd s e) = e := by
  have hb := p9_swar_aligned_end_bounds s e h
  omega

theorem p9_swar_aligned_end_short_eq_start (s e : Nat) (h : s ≤ e) (hshort : e - s < 8) :
    swarAlignedEnd s e = s := by
  unfold swarAlignedEnd
  have hm : (e - s) % 8 = e - s := Nat.mod_eq_of_lt hshort
  omega

theorem p9_swar_lane_offset_bounds (b l e : Nat) (h : b ≤ e) :
    b ≤ swarLaneOffset b l e ∧ swarLaneOffset b l e ≤ e := by
  unfold swarLaneOffset
  split <;> omega

theorem p9_swar_lane_offset_in_word (b l e : Nat) (h : b + 8 ≤ e) (hl : l < 8) :
    swarLaneOffset b l e = b + l := by
  unfold swarLaneOffset
  split <;> omega

theorem swarPack4_lt (b0 b1 b2 b3 : Nat)
    (h0 : b0 < 256) (h1 : b1 < 256) (h2 : b2 < 256) (h3 : b3 < 256) :
    swarPack4 b0 b1 b2 b3 < 4294967296 := by
  unfold swarPack4; omega

theorem swarPack4_lanes (b0 b1 b2 b3 : Nat)
    (h0 : b0 < 256) (h1 : b1 < 256) (h2 : b2 < 256) (h3 : b3 < 256) :
    let u := swarPack4 b0 b1 b2 b3
    u % 256 = b0 ∧ (u / 256) % 256 = b1 ∧ (u / 65536) % 256 = b2 ∧ (u / 16777216) % 256 = b3 := by
  dsimp only [swarPack4]
  omega

theorem swarPack4_inj (a0 a1 a2 a3 b0 b1 b2 b3 : Nat)
    (ha0 : a0 < 256) (ha1 : a1 < 256) (ha2 : a2 < 256) (_ha3 : a3 < 256)
    (hb0 : b0 < 256) (hb1 : b1 < 256) (hb2 : b2 < 256) (_hb3 : b3 < 256)
    (heq : swarPack4 a0 a1 a2 a3 = swarPack4 b0 b1 b2 b3) :
    a0 = b0 ∧ a1 = b1 ∧ a2 = b2 ∧ a3 = b3 := by
  unfold swarPack4 at heq; omega

theorem swar_lo_div_mod (lo hi d q : Nat) (hd : 0 < d) (hm : 4294967296 = d * (256 * q)) :
    ((lo + 4294967296 * hi) / d) % 256 = (lo / d) % 256 := by
  rw [hm, Nat.mul_assoc, Nat.add_mul_div_left _ _ hd, Nat.mul_assoc, Nat.add_mul_mod_self_left]

theorem p9_swar_pack8_lane_roundtrip (b0 b1 b2 b3 b4 b5 b6 b7 : Nat)
    (h0 : b0 < 256) (h1 : b1 < 256) (h2 : b2 < 256) (h3 : b3 < 256)
    (h4 : b4 < 256) (h5 : b5 < 256) (h6 : b6 < 256) (h7 : b7 < 256) :
    let w := swarPack8 b0 b1 b2 b3 b4 b5 b6 b7
    swarLane0 w = b0 ∧ swarLane1 w = b1 ∧
    swarLane2 w = b2 ∧ swarLane3 w = b3 ∧
    swarLane4 w = b4 ∧ swarLane5 w = b5 ∧
    swarLane6 w = b6 ∧ swarLane7 w = b7 := by
  have hlo_lt := swarPack4_lt b0 b1 b2 b3 h0 h1 h2 h3
  have hlo_l := swarPack4_lanes b0 b1 b2 b3 h0 h1 h2 h3
  have hhi_l := swarPack4_lanes b4 b5 b6 b7 h4 h5 h6 h7
  have hdiv : swarPack8 b0 b1 b2 b3 b4 b5 b6 b7 / 4294967296 = swarPack4 b4 b5 b6 b7 := by
    unfold swarPack8
    rw [Nat.add_mul_div_left _ _ (by decide : 0 < 4294967296), Nat.div_eq_of_lt hlo_lt, Nat.zero_add]
  have hl0 : swarLane0 (swarPack8 b0 b1 b2 b3 b4 b5 b6 b7) = swarPack4 b0 b1 b2 b3 % 256 := by
    unfold swarLane0 swarPack8
    have h4 : 4294967296 = 256 * 16777216 := rfl
    rw [h4, Nat.mul_assoc, Nat.add_mul_mod_self_left]
  have hl1 : swarLane1 (swarPack8 b0 b1 b2 b3 b4 b5 b6 b7) = (swarPack4 b0 b1 b2 b3 / 256) % 256 := by
    unfold swarLane1 swarPack8
    exact swar_lo_div_mod _ _ 256 65536 (by decide) rfl
  have hl2 : swarLane2 (swarPack8 b0 b1 b2 b3 b4 b5 b6 b7) = (swarPack4 b0 b1 b2 b3 / 65536) % 256 := by
    unfold swarLane2 swarPack8
    exact swar_lo_div_mod _ _ 65536 256 (by decide) rfl
  have hl3 : swarLane3 (swarPack8 b0 b1 b2 b3 b4 b5 b6 b7) = (swarPack4 b0 b1 b2 b3 / 16777216) % 256 := by
    unfold swarLane3 swarPack8
    exact swar_lo_div_mod _ _ 16777216 1 (by decide) rfl
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · rw [hl0]; exact hlo_l.1
  · rw [hl1]; exact hlo_l.2.1
  · rw [hl2]; exact hlo_l.2.2.1
  · rw [hl3]; exact hlo_l.2.2.2
  · unfold swarLane4; rw [hdiv]; exact hhi_l.1
  · unfold swarLane5; rw [hdiv]; exact hhi_l.2.1
  · unfold swarLane6; rw [hdiv]; exact hhi_l.2.2.1
  · unfold swarLane7; rw [hdiv]; exact hhi_l.2.2.2

theorem p9_swar_pack8_injective (a0 a1 a2 a3 a4 a5 a6 a7 b0 b1 b2 b3 b4 b5 b6 b7 : Nat)
    (ha0 : a0 < 256) (ha1 : a1 < 256) (ha2 : a2 < 256) (ha3 : a3 < 256)
    (ha4 : a4 < 256) (ha5 : a5 < 256) (ha6 : a6 < 256) (ha7 : a7 < 256)
    (hb0 : b0 < 256) (hb1 : b1 < 256) (hb2 : b2 < 256) (hb3 : b3 < 256)
    (hb4 : b4 < 256) (hb5 : b5 < 256) (hb6 : b6 < 256) (hb7 : b7 < 256)
    (heq : swarPack8 a0 a1 a2 a3 a4 a5 a6 a7 = swarPack8 b0 b1 b2 b3 b4 b5 b6 b7) :
    a0 = b0 ∧ a1 = b1 ∧ a2 = b2 ∧ a3 = b3 ∧
    a4 = b4 ∧ a5 = b5 ∧ a6 = b6 ∧ a7 = b7 := by
  have hal := swarPack4_lt a0 a1 a2 a3 ha0 ha1 ha2 ha3
  have hbl := swarPack4_lt b0 b1 b2 b3 hb0 hb1 hb2 hb3
  unfold swarPack8 at heq
  have hmod : (swarPack4 a0 a1 a2 a3 + 4294967296 * swarPack4 a4 a5 a6 a7) % 4294967296 =
              (swarPack4 b0 b1 b2 b3 + 4294967296 * swarPack4 b4 b5 b6 b7) % 4294967296 :=
    congrArg (· % 4294967296) heq
  rw [Nat.add_mul_mod_self_left, Nat.add_mul_mod_self_left,
      Nat.mod_eq_of_lt hal, Nat.mod_eq_of_lt hbl] at hmod
  have hdiv : (swarPack4 a0 a1 a2 a3 + 4294967296 * swarPack4 a4 a5 a6 a7) / 4294967296 =
              (swarPack4 b0 b1 b2 b3 + 4294967296 * swarPack4 b4 b5 b6 b7) / 4294967296 :=
    congrArg (· / 4294967296) heq
  rw [Nat.add_mul_div_left _ _ (by decide : 0 < 4294967296),
      Nat.add_mul_div_left _ _ (by decide : 0 < 4294967296),
      Nat.div_eq_of_lt hal, Nat.div_eq_of_lt hbl, Nat.zero_add, Nat.zero_add] at hdiv
  have hlo := swarPack4_inj a0 a1 a2 a3 b0 b1 b2 b3 ha0 ha1 ha2 ha3 hb0 hb1 hb2 hb3 hmod
  have hhi := swarPack4_inj a4 a5 a6 a7 b4 b5 b6 b7 ha4 ha5 ha6 ha7 hb4 hb5 hb6 hb7 hdiv
  exact ⟨hlo.1, hlo.2.1, hlo.2.2.1, hlo.2.2.2, hhi.1, hhi.2.1, hhi.2.2.1, hhi.2.2.2⟩

theorem p9_swar_broadcast_lane_exact (b : Nat) (hb : b < 256) :
    swarLane0 (swarBroadcast8 b) = b ∧ swarLane1 (swarBroadcast8 b) = b ∧
    swarLane2 (swarBroadcast8 b) = b ∧ swarLane3 (swarBroadcast8 b) = b ∧
    swarLane4 (swarBroadcast8 b) = b ∧ swarLane5 (swarBroadcast8 b) = b ∧
    swarLane6 (swarBroadcast8 b) = b ∧ swarLane7 (swarBroadcast8 b) = b := by
  have h4 : swarPack4 b b b b = b * 0x01010101 := by unfold swarPack4; omega
  have hsplit : (0x0101010101010101 : Nat) = 0x01010101 + 4294967296 * 0x01010101 := rfl
  have heq : swarBroadcast8 b = swarPack8 b b b b b b b b := by
    unfold swarBroadcast8 swarPack8
    rw [h4, hsplit, Nat.mul_add, Nat.mul_left_comm]
  rw [heq]
  exact p9_swar_pack8_lane_roundtrip b b b b b b b b hb hb hb hb hb hb hb hb

theorem p9_swar_first_hit_word_bounds (bytes : Nat → Nat) (base : Nat) (p : Nat → Bool) :
    swarFirstHitWord bytes base p ≤ 8 := by
  unfold swarFirstHitWord
  cases p (bytes base) <;> cases p (bytes (base + 1)) <;> cases p (bytes (base + 2)) <;>
  cases p (bytes (base + 3)) <;> cases p (bytes (base + 4)) <;> cases p (bytes (base + 5)) <;>
  cases p (bytes (base + 6)) <;> cases p (bytes (base + 7)) <;> decide

theorem scalarScanAux_step8 (bytes : Nat → Nat) (p : Nat → Bool) (pos rem : Nat) :
    scalarScanAux bytes p pos (rem + 8) =
      let lane := swarFirstHitWord bytes pos p
      if lane < 8 then pos + lane else scalarScanAux bytes p (pos + 8) rem := by
  unfold swarFirstHitWord
  cases h0 : p (bytes pos)
  · cases h1 : p (bytes (pos + 1))
    · cases h2 : p (bytes (pos + 2))
      · cases h3 : p (bytes (pos + 3))
        · cases h4 : p (bytes (pos + 4))
          · cases h5 : p (bytes (pos + 5))
            · cases h6 : p (bytes (pos + 6))
              · cases h7 : p (bytes (pos + 7))
                · simp [scalarScanAux, h0, h1, h2, h3, h4, h5, h6, h7, Nat.add_assoc]
                · simp [scalarScanAux, h0, h1, h2, h3, h4, h5, h6, h7, Nat.add_assoc]
              · simp [scalarScanAux, h0, h1, h2, h3, h4, h5, h6, Nat.add_assoc]
            · simp [scalarScanAux, h0, h1, h2, h3, h4, h5, Nat.add_assoc]
          · simp [scalarScanAux, h0, h1, h2, h3, h4, Nat.add_assoc]
        · simp [scalarScanAux, h0, h1, h2, h3, Nat.add_assoc]
      · simp [scalarScanAux, h0, h1, h2, Nat.add_assoc]
    · simp [scalarScanAux, h0, h1]
  · simp [scalarScanAux, h0]

theorem p9_swar_first_hit_word_matches_scalar8 (bytes : Nat → Nat) (base : Nat) (p : Nat → Bool) :
    base + swarFirstHitWord bytes base p = scalarScanModel bytes base (base + 8) p := by
  unfold scalarScanModel
  have hsub : base + 8 - base = 0 + 8 := by omega
  rw [hsub, scalarScanAux_step8]
  dsimp only [scalarScanAux]
  have hle := p9_swar_first_hit_word_bounds bytes base p
  split <;> omega

theorem swarScanWordsAux_eq_scalar (bytes : Nat → Nat) (p : Nat → Bool) :
    ∀ (words pos tail : Nat),
      swarScanWordsAux bytes p pos words tail = scalarScanAux bytes p pos (words * 8 + tail)
  | 0, pos, tail => by
      simp only [swarScanWordsAux, Nat.zero_mul, Nat.zero_add]
  | words + 1, pos, tail => by
      have harith : (words + 1) * 8 + tail = (words * 8 + tail) + 8 := by omega
      rw [harith, scalarScanAux_step8]
      dsimp only [swarScanWordsAux]
      split
      · rfl
      · exact swarScanWordsAux_eq_scalar bytes p words (pos + 8) tail

theorem p9_swar_scan_eq_scalar_scan (bytes : Nat → Nat) (start finish : Nat) (p : Nat → Bool) :
    swarScanModel bytes start finish p = scalarScanModel bytes start finish p := by
  unfold swarScanModel scalarScanModel
  rw [swarScanWordsAux_eq_scalar]
  have hdm : (finish - start) / 8 * 8 + (finish - start) % 8 = finish - start := by
    have h := Nat.div_add_mod (finish - start) 8
    omega
  rw [hdm]

/-- Negative control: omitting the `<8`-byte tail loop misses a match at byte index 10 in a 13-byte buffer. -/
theorem p9_negctrl_swar_unaligned_tail_missed_without_tail_loop :
    swarAlignedEnd 0 13 = 8 ∧
    scalarScanModel (fun i => if i = 10 then 10 else 65) 0 8 (fun b => b == 10) = 8 ∧
    swarScanModel (fun i => if i = 10 then 10 else 65) 0 13 (fun b => b == 10) = 10 := by
  decide

-- =========================================================================
-- 32. Injective ASCII Tag Packing, Bloom Filter & O(1) Register Dispatch
-- =========================================================================

/-- Exact mirror of `pack_ascii_tag4` (`core/swar_scan.taut`) for lengths `1..=4`. -/
def packTag4 (len b0 b1 b2 b3 : Nat) : Nat :=
  len * 4294967296 + b0 + b1 * 256 + b2 * 65536 + b3 * 16777216

/-- Exact mirror of `Amd64RegInfo.parse` `R8..R15` arithmetic dispatch. -/
def amd64RxFast (d0 : Nat) (d1Opt : Option Nat) : Option Nat :=
  match d1Opt with
  | none => if d0 = 8 ∨ d0 = 9 then some d0 else none
  | some d1 => if d0 = 1 ∧ d1 ≤ 5 then some (10 + d1) else none

/-- Exact mirror of `Riscv64GprId.parse` ABI alias arithmetic dispatch (`A0..A7`, `T0..T6`, `S0..S11`). -/
def rv64AbiA (d : Nat) : Option Nat := if d ≤ 7 then some (10 + d) else none
def rv64AbiT (d : Nat) : Option Nat := if d ≤ 2 then some (5 + d) else if d ≤ 6 then some (25 + d) else none
def rv64AbiS (d : Nat) : Option Nat := if d ≤ 1 then some (8 + d) else if d ≤ 11 then some (16 + d) else none

theorem p9_packTag4_roundtrip (len b0 b1 b2 b3 : Nat)
    (h0 : b0 < 256) (h1 : b1 < 256) (h2 : b2 < 256) (h3 : b3 < 256) :
    let t := packTag4 len b0 b1 b2 b3
    t / 4294967296 = len ∧ t % 256 = b0 ∧ (t / 256) % 256 = b1 ∧
    (t / 65536) % 256 = b2 ∧ (t / 16777216) % 256 = b3 := by
  dsimp only [packTag4]
  omega

theorem p9_packTag4_injective (l1 a0 a1 a2 a3 l2 b0 b1 b2 b3 : Nat)
    (ha0 : a0 < 256) (ha1 : a1 < 256) (ha2 : a2 < 256) (ha3 : a3 < 256)
    (hb0 : b0 < 256) (hb1 : b1 < 256) (hb2 : b2 < 256) (hb3 : b3 < 256)
    (heq : packTag4 l1 a0 a1 a2 a3 = packTag4 l2 b0 b1 b2 b3) :
    l1 = l2 ∧ a0 = b0 ∧ a1 = b1 ∧ a2 = b2 ∧ a3 = b3 := by
  unfold packTag4 at heq
  omega

theorem p9_packTag4_diff_len_ne (l1 l2 a0 a1 a2 a3 b0 b1 b2 b3 : Nat)
    (ha0 : a0 < 256) (ha1 : a1 < 256) (ha2 : a2 < 256) (ha3 : a3 < 256)
    (hb0 : b0 < 256) (hb1 : b1 < 256) (hb2 : b2 < 256) (hb3 : b3 < 256)
    (hne : l1 ≠ l2) :
    packTag4 l1 a0 a1 a2 a3 ≠ packTag4 l2 b0 b1 b2 b3 := by
  unfold packTag4
  omega

theorem p9_packTag8_nonzero_prefix_distinct (a0 b0 b1 : Nat)
    (ha0 : a0 < 256) (hb0 : b0 < 256) (hb1_pos : 1 ≤ b1) (hb1 : b1 < 256) :
    swarPack8 a0 0 0 0 0 0 0 0 ≠ swarPack8 b0 b1 0 0 0 0 0 0 := by
  unfold swarPack8 swarPack4
  omega

/-- Constructive bitset model of `MacroFilter.first_mask` (`core/swar_scan.taut`). -/
def macroBloomAdd (m : Nat → Bool) (b : Nat) : Nat → Bool :=
  fun k => m k || decide (k = b)

theorem p9_macro_bloom_single_bit_matches (m : Nat → Bool) (b : Nat) :
    macroBloomAdd m b b = true := by
  unfold macroBloomAdd
  have heq : decide (b = b) = true := decide_eq_true rfl
  rw [heq]
  cases m b <;> rfl

theorem p9_macro_bloom_union_monotone (m : Nat → Bool) (b k : Nat) (hk : m k = true) :
    macroBloomAdd m b k = true := by
  unfold macroBloomAdd
  rw [hk]
  rfl

theorem p9_amd64_rx_fast_in_range_8_15 (d0 : Nat) (d1Opt : Option Nat) (r : Nat)
    (h : amd64RxFast d0 d1Opt = some r) :
    8 ≤ r ∧ r ≤ 15 := by
  cases d1Opt with
  | none =>
      simp only [amd64RxFast] at h
      split at h
      · cases h; omega
      · cases h
  | some d1 =>
      simp only [amd64RxFast] at h
      split at h
      · cases h; omega
      · cases h

theorem p9_rv64_abi_a_regs_exact (d r : Nat) (h : rv64AbiA d = some r) :
    10 ≤ r ∧ r ≤ 17 ∧ r = 10 + d := by
  unfold rv64AbiA at h
  split at h
  · cases h; omega
  · cases h

theorem p9_rv64_abi_t_regs_exact (d r : Nat) (h : rv64AbiT d = some r) :
    ((5 ≤ r ∧ r ≤ 7) ∨ (28 ≤ r ∧ r ≤ 31)) ∧ r < 32 := by
  unfold rv64AbiT at h
  split at h
  · cases h; omega
  · split at h
    · cases h; omega
    · cases h

theorem p9_rv64_abi_s_regs_exact (d r : Nat) (h : rv64AbiS d = some r) :
    ((8 ≤ r ∧ r ≤ 9) ∨ (18 ≤ r ∧ r ≤ 27)) ∧ r < 32 := by
  unfold rv64AbiS at h
  split at h
  · cases h; omega
  · split at h
    · cases h; omega
    · cases h

/-- Negative control: omitting the length prefix causes 1-byte and 2-byte zero strings to collide. -/
theorem p9_negctrl_packTag4_truncated_len_collides :
    swarPack8 0 0 0 0 0 0 0 0 = 0 ∧ packTag4 1 0 0 0 0 ≠ packTag4 2 0 0 0 0 := by
  decide

-- =========================================================================
-- 33. Zero-CoW Flat-Arena Intrusive Block Lists, `DATA` LE Writes & Chunked Line Mapping
-- =========================================================================

/-- Exact mirror of `p9_arena_inst_idx_valid` (`core/kernels/opt_kernels.taut`). -/
def arenaIdxValid (idx poolLen : Nat) : Bool := decide (idx < poolLen)

/-- Exact mirror of `p9_chunk_global_line` (`core/kernels/opt_kernels.taut`). -/
def chunkGlobalLine (chunkLineOff localLine : Nat) : Nat := chunkLineOff + localLine

/-- Functional model of `KirFuncBuilder` flat-arena intrusive block list state. -/
structure FlatArenaState where
  poolLen : Nat
  head    : Nat → Option Nat
  tail    : Nat → Option Nat
  next    : Nat → Option Nat

def arenaAppend (st : FlatArenaState) (bi : Nat) : FlatArenaState :=
  let idx := st.poolLen
  match st.tail bi with
  | none =>
      { poolLen := idx + 1
      , head    := fun b => if b = bi then some idx else st.head b
      , tail    := fun b => if b = bi then some idx else st.tail b
      , next    := fun i => if i = idx then none else st.next i }
  | some prev =>
      { poolLen := idx + 1
      , head    := st.head
      , tail    := fun b => if b = bi then some idx else st.tail b
      , next    := fun i => if i = idx then none else if i = prev then some idx else st.next i }

/-- Bounded intrusive linked-list walk proving termination under strictly increasing `next`. -/
def arenaWalkLen (next : Nat → Option Nat) : Nat → Nat → Nat
  | _, 0 => 0
  | idx, fuel + 1 =>
      match next idx with
      | none => 1
      | some nxt => 1 + arenaWalkLen next nxt fuel

theorem p9_arena_inst_idx_valid_iff (idx poolLen : Nat) :
    arenaIdxValid idx poolLen = true ↔ idx < poolLen := by
  unfold arenaIdxValid
  exact ⟨of_decide_eq_true, decide_eq_true⟩

theorem p9_arena_append_fresh_idx_in_bounds (st : FlatArenaState) (bi : Nat) :
    arenaIdxValid st.poolLen (arenaAppend st bi).poolLen = true := by
  unfold arenaAppend arenaIdxValid
  cases st.tail bi <;> exact decide_eq_true (Nat.lt_succ_self st.poolLen)

theorem p9_arena_append_preserves_other_blocks (st : FlatArenaState) (bi b' : Nat) (hne : b' ≠ bi) :
    (arenaAppend st bi).head b' = st.head b' ∧ (arenaAppend st bi).tail b' = st.tail b' := by
  unfold arenaAppend
  cases st.tail bi with
  | none =>
      dsimp only
      constructor
      · split
        · contradiction
        · rfl
      · split
        · contradiction
        · rfl
  | some prev =>
      dsimp only
      constructor
      · rfl
      · split
        · contradiction
        · rfl

theorem p9_arena_append_sets_head_when_empty (st : FlatArenaState) (bi : Nat) (hempty : st.tail bi = none) :
    (arenaAppend st bi).head bi = some st.poolLen ∧ (arenaAppend st bi).tail bi = some st.poolLen := by
  unfold arenaAppend
  rw [hempty]
  dsimp only
  constructor
  · split
    · rfl
    · contradiction
  · split
    · rfl
    · contradiction

theorem p9_arena_append_links_prev_tail (st : FlatArenaState) (bi prev : Nat)
    (htail : st.tail bi = some prev) (hlt : prev < st.poolLen) :
    (arenaAppend st bi).next prev = some st.poolLen ∧
    (arenaAppend st bi).tail bi = some st.poolLen ∧
    prev < st.poolLen := by
  unfold arenaAppend
  rw [htail]
  dsimp only
  refine ⟨?_, ?_, hlt⟩
  · split
    · omega
    · split
      · rfl
      · contradiction
  · split
    · rfl
    · contradiction

theorem p9_arena_strict_increasing_terminates (next : Nat → Option Nat) (n : Nat)
    (hinc : ∀ i j, next i = some j → i < j ∧ j < n) :
    ∀ (fuel idx : Nat), idx < n → n - idx ≤ fuel →
      arenaWalkLen next idx fuel ≤ n - idx := by
  intro fuel
  induction fuel with
  | zero =>
      intro idx hlt hfuel
      omega
  | succ f ih =>
      intro idx hlt hfuel
      cases hnx : next idx with
      | none =>
          simp only [arenaWalkLen, hnx]
          omega
      | some nxt =>
          simp only [arenaWalkLen, hnx]
          have ⟨hgt, hnxt_lt⟩ := hinc idx nxt hnx
          have hf' : n - nxt ≤ f := by omega
          have hsub := ih nxt hnxt_lt hf'
          omega

def dataLePack2 (b0 b1 : Nat) : Nat := b0 + b1 * 256
def dataLePack4 (b0 b1 b2 b3 : Nat) : Nat := b0 + b1 * 256 + b2 * 65536 + b3 * 16777216

theorem p9_data_le16_exact_bytes (v : Nat) (hv : v < 65536) :
    dataLePack2 (v % 256) ((v / 256) % 256) = v := by
  unfold dataLePack2
  omega

theorem p9_data_le32_exact_bytes (v : Nat) (hv : v < 4294967296) :
    dataLePack4 (v % 256) ((v / 256) % 256) ((v / 65536) % 256) ((v / 16777216) % 256) = v := by
  have hlo : v % 256 + ((v / 256) % 256) * 256 = v % 65536 := by omega
  have hhi : (v / 65536) % 256 + ((v / 16777216) % 256) * 256 = v / 65536 := by omega
  unfold dataLePack4
  omega

theorem p9_chunk_global_line_ge_one (off localLine : Nat) (h : 1 ≤ localLine) :
    1 ≤ chunkGlobalLine off localLine := by
  unfold chunkGlobalLine
  omega

theorem p9_chunk_global_line_strict_mono (off l1 l2 : Nat) (h : l1 < l2) :
    chunkGlobalLine off l1 < chunkGlobalLine off l2 := by
  unfold chunkGlobalLine
  omega

/-- Negative control: a self-looping arena link `next[idx] = some idx` violates strict index monotonicity. -/
theorem p9_negctrl_arena_self_loop_violates_strict_order (idx : Nat) :
    ¬ (idx < idx) := by
  omega

-- =========================================================================
-- 34. Deterministic Multi-File Parallel Plan 9 Compilation (`1T == NT`)
-- =========================================================================

/-- Exact mirror of `p9_parallel_clamp_workers` (`core/kernels/opt_kernels.taut`). -/
def parallelClampWorkers (reqThreads nItems : Nat) : Nat :=
  if nItems ≤ 1 ∨ reqThreads ≤ 1 then 1
  else
    let c := if reqThreads > 64 then 64 else reqThreads
    if c > nItems then nItems else c

/-- Exact mirror of `p9_parallel_rr_idx` (`core/kernels/opt_kernels.taut`). -/
def parallelRrIdx (workerId slot nWorkers : Nat) : Nat :=
  workerId + slot * nWorkers

/-- Total recursive option indexing on `List α` (zero external `List` lemma dependencies). -/
def listGetOpt {α : Type} : List α → Nat → Option α
  | [], _ => none
  | x :: _, 0 => some x
  | _ :: xs, i + 1 => listGetOpt xs i

/-- Constructive model of parallel round-robin map-and-scatter merge:
    each index `i < xs.length` is computed by worker `w = i % W` at `slot = i / W` and
    placed back at `parallelRrIdx w slot W`. -/
def parallelMergeAt {α β : Type} (W : Nat) (f : α → β) (xs : List α) : Nat → Nat → List β
  | _, 0 => []
  | i, rem + 1 =>
      let idx := parallelRrIdx (i % W) (i / W) W
      match listGetOpt xs idx with
      | some x => f x :: parallelMergeAt W f xs (i + 1) rem
      | none => parallelMergeAt W f xs (i + 1) rem

def parallelMergeModel {α β : Type} (W : Nat) (f : α → β) (xs : List α) : List β :=
  parallelMergeAt W f xs 0 xs.length

def seqMapAt {α β : Type} (f : α → β) (xs : List α) : Nat → Nat → List β
  | _, 0 => []
  | i, rem + 1 =>
      match listGetOpt xs i with
      | some x => f x :: seqMapAt f xs (i + 1) rem
      | none => seqMapAt f xs (i + 1) rem

theorem p9_parallel_clamp_workers_bounds (req n : Nat) :
    1 ≤ parallelClampWorkers req n ∧ parallelClampWorkers req n ≤ 64 := by
  unfold parallelClampWorkers
  split
  · omega
  · dsimp only
    split <;> split <;> omega

theorem p9_parallel_clamp_workers_le_n (req n : Nat) (hn : 1 ≤ n) :
    parallelClampWorkers req n ≤ n := by
  unfold parallelClampWorkers
  split
  · omega
  · dsimp only
    split <;> split <;> omega

theorem p9_parallel_clamp_workers_singleton_one (req n : Nat) (hn : n ≤ 1) :
    parallelClampWorkers req n = 1 := by
  unfold parallelClampWorkers
  split
  · rfl
  · omega

theorem p9_parallel_rr_mod_worker (w slot W : Nat) (hw : w < W) :
    parallelRrIdx w slot W % W = w := by
  unfold parallelRrIdx
  rw [Nat.add_mul_mod_self_right, Nat.mod_eq_of_lt hw]

theorem p9_parallel_rr_div_slot (w slot W : Nat) (hW : 0 < W) (hw : w < W) :
    parallelRrIdx w slot W / W = slot := by
  unfold parallelRrIdx
  rw [Nat.add_mul_div_right _ _ hW, Nat.div_eq_of_lt hw, Nat.zero_add]

theorem p9_parallel_rr_right_inv (i W : Nat) :
    parallelRrIdx (i % W) (i / W) W = i := by
  unfold parallelRrIdx
  have hdm := Nat.div_add_mod i W
  have hcm : i / W * W = W * (i / W) := Nat.mul_comm (i / W) W
  omega

theorem p9_parallel_rr_injective (w1 s1 w2 s2 W : Nat)
    (hW : 0 < W) (hw1 : w1 < W) (hw2 : w2 < W)
    (heq : parallelRrIdx w1 s1 W = parallelRrIdx w2 s2 W) :
    w1 = w2 ∧ s1 = s2 := by
  have hmod : parallelRrIdx w1 s1 W % W = parallelRrIdx w2 s2 W % W := congrArg (· % W) heq
  rw [p9_parallel_rr_mod_worker w1 s1 W hw1, p9_parallel_rr_mod_worker w2 s2 W hw2] at hmod
  have hdiv : parallelRrIdx w1 s1 W / W = parallelRrIdx w2 s2 W / W := congrArg (· / W) heq
  rw [p9_parallel_rr_div_slot w1 s1 W hW hw1, p9_parallel_rr_div_slot w2 s2 W hW hw2] at hdiv
  exact ⟨hmod, hdiv⟩

theorem p9_parallel_rr_distinct_workers_disjoint (w1 s1 w2 s2 W : Nat)
    (hW : 0 < W) (hw1 : w1 < W) (hw2 : w2 < W) (hne : w1 ≠ w2) :
    parallelRrIdx w1 s1 W ≠ parallelRrIdx w2 s2 W := by
  intro heq
  exact hne (p9_parallel_rr_injective w1 s1 w2 s2 W hW hw1 hw2 heq).1

theorem p9_parallel_rr_slot_strict_mono (w s1 s2 W : Nat) (hW : 0 < W) (hs : s1 < s2) :
    parallelRrIdx w s1 W < parallelRrIdx w s2 W := by
  unfold parallelRrIdx
  have hmul : s1 * W < s2 * W := Nat.mul_lt_mul_of_pos_right hs hW
  omega

theorem p9_parallel_rr_upper_bound (w slot W : Nat)
    (hWlo : 1 ≤ W) (hWhi : W ≤ 64) (hw : w < W) (hslot : slot ≤ 1000000) :
    parallelRrIdx w slot W ≤ 64000063 := by
  unfold parallelRrIdx
  have hmul : slot * W ≤ 1000000 * 64 := Nat.mul_le_mul hslot hWhi
  omega

theorem parallelMergeAt_eq_seqMapAt {α β : Type} (W : Nat) (f : α → β) (xs : List α) :
    ∀ (rem i : Nat), parallelMergeAt W f xs i rem = seqMapAt f xs i rem
  | 0, _ => rfl
  | rem + 1, i => by
      dsimp only [parallelMergeAt, seqMapAt]
      rw [p9_parallel_rr_right_inv i W]
      cases listGetOpt xs i with
      | none => exact parallelMergeAt_eq_seqMapAt W f xs rem (i + 1)
      | some x => exact congrArg (f x :: ·) (parallelMergeAt_eq_seqMapAt W f xs rem (i + 1))

theorem seqMapAt_cons_shift {α β : Type} (f : α → β) (x : α) (xs : List α) :
    ∀ (rem i : Nat), seqMapAt f (x :: xs) (i + 1) rem = seqMapAt f xs i rem
  | 0, _ => rfl
  | rem + 1, i => by
      simp only [seqMapAt, listGetOpt]
      cases listGetOpt xs i with
      | none => exact seqMapAt_cons_shift f x xs rem (i + 1)
      | some y => exact congrArg (f y :: ·) (seqMapAt_cons_shift f x xs rem (i + 1))

theorem seqMapAt_zero_eq_map {α β : Type} (f : α → β) :
    ∀ (xs : List α), seqMapAt f xs 0 xs.length = xs.map f
  | [] => rfl
  | x :: xs => by
      simp only [List.length, seqMapAt, listGetOpt, List.map]
      rw [seqMapAt_cons_shift f x xs xs.length 0]
      exact congrArg (f x :: ·) (seqMapAt_zero_eq_map f xs)

/-- Headline determinism theorem (`1T == NT`): round-robin parallel execution and merge produces
    the EXACT same ordered output list as sequential 1-thread `List.map` for every worker count `W`. -/
theorem p9_parallel_deterministic_1T_eq_NT {α β : Type} (W : Nat) (f : α → β) (xs : List α) :
    parallelMergeModel W f xs = xs.map f := by
  unfold parallelMergeModel
  rw [parallelMergeAt_eq_seqMapAt W f xs xs.length 0]
  exact seqMapAt_zero_eq_map f xs

/-- Negative control: an out-of-range worker ID `w = W` collides with `(w = 0, slot = 1)` at index `W`. -/
theorem p9_negctrl_parallel_oob_worker_collides :
    parallelRrIdx 4 0 4 = parallelRrIdx 0 1 4 := by
  decide


-- Machine-checked `#print axioms` audit for all theorems (0 custom axioms, 0 sorry)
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
#print axioms p9_dst_operand_idx_2op
#print axioms p9_dst_operand_idx_3op
#print axioms p9_dst_operand_idx_bounds
#print axioms p9_dst_operand_idx_invalid_none
#print axioms p9_addWrap64_comm
#print axioms p9_mulWrap64_comm
#print axioms p9_addWrap64_assoc
#print axioms p9_addWrap64_zero_right
#print axioms p9_subWrap64_self_zero
#print axioms p9_subWrap64_zero_right
#print axioms p9_subWrap64_addWrap64_cancel
#print axioms p9_addWrap64_subWrap64_cancel
#print axioms p9_sub3_exact_reversal
#print axioms p9_sub3_antisym
#print axioms p9_sub3_zero_src1
#print axioms p9_madd_zero_ra_eq_mul
#print axioms p9_madd_msub_sum
#print axioms p9_madd_msub_diff
#print axioms p9_amd64_vs_arm64_cmp_polarity
#print axioms p9_amd64_cmp_zero_iff_eq
#print axioms p9_arm64_cmp_zero_iff_eq
#print axioms p9_negctrl_sub_order_not_comm
#print axioms p9_negctrl_sub3_swapped_diverges
#print axioms p9_negctrl_cmp_swapped_flips_sign
#print axioms p9_negctrl_madd_arg_swap_diverges
#print axioms amd64_addl_clears_upper32
#print axioms amd64_addl_lt_u32
#print axioms amd64_addl_indep_of_old
#print axioms amd64_addl_comm
#print axioms amd64_subl_clears_upper32
#print axioms amd64_subl_self_zero
#print axioms amd64_subl_addl_cancel
#print axioms amd64_mull_clears_upper32
#print axioms amd64_xorl_self_clears_full_64
#print axioms amd64_write64_replaces_all
#print axioms amd64_write64_lt_u64
#print axioms amd64_write8_low_then_high_disjoint
#print axioms amd64_write16_twice_last_wins
#print axioms arm64_write32_clears_upper32
#print axioms arm64_write32_zr_always_zero
#print axioms arm64_write32_non_zr_eq_zext32
#print axioms rv64_op32_nonneg_eq_zext32
#print axioms rv64_op32_neg_sets_upper32_ones
#print axioms rv64_op32_preserves_low32
#print axioms rv64_op32_lt_u64
#print axioms p9_zext32_upper_zero_iff
#print axioms sext32_low32_roundtrip
#print axioms p9_negctrl_missing_zext32_leaks_upper
#print axioms p9_negctrl_amd64_vs_rv64_op32_diverge_on_signbit
#print axioms p9_negctrl_amd64_write16_keeps_stale_upper
#print axioms invertJump_involutive
#print axioms invertJump_ne_self
#print axioms evalAmd64Jump_invert_exact
#print axioms signed64_bounds
#print axioms signed64_nonneg_iff
#print axioms signed64_eq_iff_u64_eq
#print axioms amd64_jeq_iff_eq
#print axioms amd64_jne_iff_ne
#print axioms amd64_jlo_iff_ult
#print axioms amd64_jhs_iff_uge
#print axioms amd64_jhi_iff_ugt
#print axioms amd64_jls_iff_ule
#print axioms amd64_jlt_iff_slt
#print axioms amd64_jge_iff_sge
#print axioms amd64_jgt_iff_sgt
#print axioms amd64_jle_iff_sle
#print axioms amd64_test_clears_cf_of
#print axioms amd64_test_jlt_iff_neg
#print axioms amd64_test_jgt_iff_pos
#print axioms amd64_test_jeq_iff_zero
#print axioms bit_add_pow_flips
#print axioms bit_sub_pow_flips
#print axioms amd64_bt_set_reads_true
#print axioms amd64_bt_reset_reads_false
#print axioms amd64_bt_comp_flips
#print axioms p9_negctrl_signed_vs_unsigned_jlt_jlo_diverge
#print axioms p9_negctrl_signed_vs_unsigned_jgt_jhi_diverge
#print axioms p9_shift_range_valid_32_iff
#print axioms p9_shift_range_valid_64_iff
#print axioms p9_shift_range_valid_bad_width_false
#print axioms arm32_sll_sat_ge32_zero
#print axioms arm32_srl_sat_ge32_zero
#print axioms arm32_sll_sat_zero_id
#print axioms arm32_srl_sat_zero_id
#print axioms arm32_sll_sat_lt_u32
#print axioms arm32_srl_sat_lt_u32
#print axioms arm32_barrel_lsl_carry_zero_preserves_cin
#print axioms arm32_barrel_lsr_carry_zero_preserves_cin
#print axioms arm32_barrel_ror_carry_zero_preserves_cin
#print axioms arm32_barrel_lsl_carry_gt32_false
#print axioms arm32_barrel_lsr_carry_gt32_false
#print axioms arm64_ubfx_lt_pow2
#print axioms arm64_bfi_valid_bounds
#print axioms arm64_bfi_zero_width_rejected
#print axioms arm64_bfi_overflow_rejected
#print axioms rotrNat_zero_id
#print axioms rotrNat_lt_pow2
#print axioms rotrNat_rotlNat_cancel
#print axioms bmi2_bzhi64_ge64_preserves
#print axioms bmi2_bzhi64_lt64_bounded
#print axioms bmi2_bzhi64_zero_is_zero
#print axioms revBytes2_involutive
#print axioms revBytes4_involutive
#print axioms amd64_rcl_period65_lt_65
#print axioms p9_negctrl_arm32_sat_shift_differs_from_masked
#print axioms call_ret_roundtrip_sp_pc_depth
#print axioms call_increments_depth
#print axioms call_stack_arch_decrements_sp
#print axioms call_lr_arch_preserves_sp
#print axioms ret_empty_stack_fails_closed
#print axioms tailjmp_preserves_sp_depth_retstack
#print axioms tailjmp_sets_target_pc
#print axioms tailjmp_followed_by_ret_returns_to_original_caller
#print axioms nested_two_calls_ret_ret_roundtrip
#print axioms kirTerm_unterminated_invalid
#print axioms kirTerm_jmp_valid_iff
#print axioms kirTerm_br_valid_iff
#print axioms kirTerm_ret_always_valid
#print axioms kirTerm_tailcall_always_valid
#print axioms kirTerm_trap_always_valid
#print axioms kirTerm_jmp_oob_rejected
#print axioms kirTerm_br_oob_rejected
#print axioms wasm_enter_end_balanced
#print axioms wasm_loop_end_balanced
#print axioms wasm_if_else_end_balanced
#print axioms wasm_br_valid_iff_lt_depth
#print axioms wasm_end_at_zero_fails_closed
#print axioms wasm_else_at_zero_fails_closed
#print axioms wasm_br_oob_fails_closed
#print axioms p9_negctrl_buggy_tailjmp_corrupts_sp_and_depth
#print axioms p9_negctrl_unbalanced_call_leaks_depth
#print axioms p9_nosplit_frame_ok_iff
#print axioms p9_nosplit_zero_frame_ok
#print axioms p9_nosplit_stack_small_ok
#print axioms p9_nosplit_chain_sum_safe
#print axioms p9_noframe_valid_iff
#print axioms p9_hwFrameSize_noframe_zero
#print axioms p9_hwFrameSize_aligned
#print axioms p9_hwFrameSize_covers_frame_and_lr
#print axioms p9_virt_sp_hw_sp_left_inv
#print axioms p9_virt_sp_hw_sp_right_inv
#print axioms p9_outarg_local_fp_three_way_disjoint
#print axioms p9_sb_static_disjoint_from_stack
#print axioms p9_data_spans_disjoint_symm
#print axioms p9_data_spans_disjoint_irrefl
#print axioms p9_data_spans_adjacent_disjoint
#print axioms p9_data_spans_disjoint_no_shared_byte
#print axioms p9_data_disjoint_writes_commute
#print axioms p9_data_within_globl_byte_in_bounds
#print axioms p9_data_unwritten_byte_stays_zero
#print axioms p9_textflag_rodata_noptr_orthogonal
#print axioms p9_textflag_nosplit_noframe_orthogonal
#print axioms p9_negctrl_negative_frame_offset_rejected
#print axioms p9_negctrl_overlapping_data_spans_detected
#print axioms p9_negctrl_contained_data_spans_detected
#print axioms p9_negctrl_data_exceeding_globl_rejected
#print axioms p9_negctrl_data_zero_width_rejected
#print axioms p9_negctrl_nosplit_over_limit_rejected
#print axioms p9_negctrl_noframe_nonzero_or_nonleaf_rejected
#print axioms p9_vec_lane_count_128_exact
#print axioms p9_vec_lane_count_256_exact
#print axioms p9_vec_lane_count_512_exact
#print axioms p9_vec_lane_count_mul_eq_vecBits
#print axioms p9_vec_lane_count_le_64
#print axioms p9_vec_lane_bit_offset_in_bounds
#print axioms p9_avx512_k0_always_unmasked
#print axioms p9_avx512_mask_true_writes_new
#print axioms p9_avx512_mask_false_zeroing_clears
#print axioms p9_avx512_mask_false_merging_preserves_old
#print axioms p9_vpternlog_0x96_eq_veor3
#print axioms p9_vpternlog_0xe8_eq_maj
#print axioms p9_vpternlog_0xca_eq_ch
#print axioms p9_vpternlog_0x00_false_and_0xff_true
#print axioms p9_sha3_veor3_comm_ab
#print axioms p9_sha3_veor3_self_cancel
#print axioms p9_sha3_vbcax_c_false_eq_xor
#print axioms p9_sha3_vbcax_c_true_eq_a
#print axioms p9_extended_isa_feat_bits_exact_pow2
#print axioms p9_extended_isa_feat_bits_pairwise_distinct
#print axioms p9_x86_v4_implies_avx512_avx2_sse2_and_bitmanip
#print axioms p9_riscv64_zbb_enables_bitmanip_native
#print axioms p9_wasm_simd128_gated_by_cap
#print axioms p9_def295_single_vs_double_rounding_diverges
#print axioms p9_negctrl_v3_lacks_avx512
#print axioms p9_negctrl_wasm_scalar_rejects_simd128
#print axioms p9_negctrl_rv64_base_legalizes_zbb
#print axioms p9_negctrl_vpternlog_distinct_tables
#print axioms atomic_cas_returns_old
#print axioms atomic_cas_match_updates_cell
#print axioms atomic_cas_mismatch_preserves_cell
#print axioms atomic_xadd_returns_old_masked
#print axioms atomic_xadd_zero_preserves_cell
#print axioms atomic_xadd_lt_pow2
#print axioms atomic_xchg_returns_old_and_stores_new
#print axioms atomic_xchg_twice_recovers_first
#print axioms llsc_step_equiv_atomic_cas_cell
#print axioms llsc_step_success_iff_match
#print axioms llsc_step_fail_preserves_cell
#print axioms memOrderLe_refl
#print axioms memOrderLe_trans
#print axioms memOrderLe_antisym
#print axioms memOrderLe_relaxed_bot
#print axioms memOrderLe_seqCst_top
#print axioms memOrderJoin_comm
#print axioms memOrderJoin_upper_bound
#print axioms memOrder_acq_rel_join_is_acqRel
#print axioms memOrder_acqRel_implies_both
#print axioms p9_negctrl_cas_fail_must_not_overwrite
#print axioms p9_negctrl_acquire_release_incomparable
#print axioms p9_nonnull_slot_addr_pos
#print axioms p9_nonnull_ptradd_preserves_nonnull
#print axioms p9_aligned_fact_valid_bounds
#print axioms p9_aligned_fact_preserves_under_add
#print axioms p9_aligned_16_implies_8_4_2
#print axioms p9_aligned_8_implies_4_2
#print axioms p9_bitcount_range_hi_exact
#print axioms p9_bitcount_range_hi_unknown_neg
#print axioms p9_intRange_add_sound
#print axioms p9_intRange_sub_sound
#print axioms p9_intRange_narrow_add_no_signed_overflow
#print axioms p9_intRange_narrow_sub_no_signed_overflow
#print axioms p9_nonzero_fact_guarantees_safe_sdiv_nonzero
#print axioms p9_disjoint_hoisted_slots_ordered_valid
#print axioms p9_disjoint_region_preserved_by_proven_disjoint_write
#print axioms kbc_pack_u16_pair_roundtrip
#print axioms kbc_pack_u16_pair_injective
#print axioms kbc_header_pack_roundtrip
#print axioms kbc_header_pack_injective
#print axioms kbc_fact_wire_pack_roundtrip
#print axioms kbc_fact_wire_pack_injective
#print axioms kbc_fact_target_tag_injective
#print axioms kbc_fact_evidence_tag_injective
#print axioms kbc_fact_kind_from_tag_oob_none
#print axioms kbc_fact_target_from_tag_oob_none
#print axioms kbc_fact_evidence_from_tag_oob_none
#print axioms p9_negctrl_nonnull_rejects_zero_base
#print axioms p9_negctrl_aligned_rejects_non_pow2
#print axioms p9_negctrl_wide_i64_add_sub_can_overflow
#print axioms p9_negctrl_fact_cert_payload_tamper_rejected
#print axioms x86_modrm_lt_256
#print axioms x86_modrm_pack_roundtrip
#print axioms x86_modrm_pack_injective
#print axioms x86_modrm_reg_only_iff_ge_192
#print axioms x86_rex_in_range_0x40_0x4F
#print axioms x86_rex_pack_roundtrip
#print axioms x86_rex_pack_injective
#print axioms x86_modrm_reg_idx_lt_16
#print axioms x86_modrm_reg_idx_low_iff_rex_zero
#print axioms x86_modrm_reg_idx_roundtrip
#print axioms x86_modrm_reg_idx_injective
#print axioms x86_evex_reg_idx_lt_32
#print axioms x86_evex_reg_idx_low16_iff_rp_zero
#print axioms x86_evex_reg_idx_roundtrip
#print axioms x86_evex_reg_idx_injective
#print axioms x86_decode_reg_only_mod3_some
#print axioms x86_decode_reg_only_bounds
#print axioms x86_decode_reg_only_non_mod3_none
#print axioms arm32_dp_pack_roundtrip
#print axioms arm32_dp_pack_injective
#print axioms arm32_unpack_fields_lt_16
#print axioms arm32_cond_always_is_14
#print axioms arm64_add_imm12_pack_roundtrip
#print axioms arm64_add_imm12_pack_injective
#print axioms arm64_imm12_field_lt_4096
#print axioms arm64_effective_imm12_unshifted_lt_4096
#print axioms arm64_effective_imm12_shifted_4k_aligned
#print axioms arm64_effective_imm12_shifted_bound
#print axioms arm64_nop_word_exact_value
#print axioms arm64_nop_rd_is_zr
#print axioms raw_byte_stream_len_valid_iff
#print axioms p9_negctrl_x86_modrm_mem_mod0_rejected
#print axioms p9_negctrl_arm64_udf0_word_not_nop
#print axioms p9_negctrl_raw_byte_stream_empty_and_oversized_rejected
#print axioms p9_negctrl_x86_rex_0x3F_and_0x50_outside_rex
#print axioms p9_clamped_frame_lower_bound
#print axioms p9_clamped_frame_upper_bound
#print axioms p9_clamped_frame_nonpos_is_256
#print axioms p9_clamped_frame_oversized_saturates
#print axioms p9_clamped_frame_mid_exact
#print axioms p9_clamped_frame_mono_pos
#print axioms p9_clamped_frame_sp_top_nonneg
#print axioms p9_arch_gpr_slots_positive
#print axioms p9_arch_gpr_slots_le_41
#print axioms p9_arch_gpr_slots_exact_table
#print axioms amd64_ext_vec_flat_lt_256
#print axioms amd64_ext_vec_flat_roundtrip
#print axioms amd64_ext_vec_flat_injective
#print axioms vec8_zero_get_all
#print axioms vec8_with_get_same
#print axioms vec8_with_get_other
#print axioms vec8_with_overwrite_same
#print axioms vec8_with_comm_distinct
#print axioms wasm_br_target_idx_lt_depth
#print axioms wasm_br_target_idx_zero_is_top
#print axioms wasm_br_target_idx_max_is_bottom
#print axioms wasm_br_target_idx_injective
#print axioms wasm_vsp_push_safe_iff
#print axioms wasm_vsp_push_pop_roundtrip
#print axioms x87_circ_idx_lt_8
#print axioms x87_circ_idx_zero_eq_mod8
#print axioms x87_push_pop_top_roundtrip
#print axioms x87_pop_push_top_roundtrip
#print axioms sve_vl128_lanes_mul_ew_eq_16
#print axioms sve_vl128_lanes_le_16
#print axioms sve_vl128_lanes_invalid_zero
#print axioms p9_negctrl_wasm_vsp_64_push_rejected
#print axioms p9_negctrl_amd64_ext_vec_oob_reg_exceeds_255
#print axioms p9_negctrl_unclamped_huge_frame_overflows_i64
#print axioms p9_negctrl_sve_ew3_rejected
#print axioms p9_reloc_within_blob_iff
#print axioms p9_reloc_within_blob_byte_safe
#print axioms p9_reloc_within_blob_4_aligned_safe
#print axioms p9_reloc_within_blob_8_aligned_safe
#print axioms p9_relocs_disjoint_symm
#print axioms p9_relocs_disjoint_irrefl
#print axioms p9_relocs_disjoint_adjacent
#print axioms p9_relocs_disjoint_no_shared_byte
#print axioms p9_relocs_chain_three_disjoint
#print axioms alignUp_ge_self_pow2
#print axioms alignUp_divisible_pow2
#print axioms alignUp_idempotent_pow2
#print axioms alignUp_mono_pow2
#print axioms alignUp_zero_is_zero
#print axioms alignUp_8_of_multiple_unchanged
#print axioms alignUp_16_divisible_by_8_and_4
#print axioms sysv_amd64_arg_gpr_lt_16
#print axioms sysv_amd64_arg_gpr_injective
#print axioms sysv_amd64_arg_gpr_never_sp_or_bp
#print axioms sysv_amd64_arg_gpr_never_ax
#print axioms sysv_amd64_arg_gpr_overflow_none
#print axioms sysv_amd64_arg_gpr_all_caller_saved
#print axioms darwin_arm64_arg_gpr_lt_31
#print axioms darwin_arm64_arg_gpr_injective
#print axioms darwin_arm64_arg_gpr_never_fp_or_lr
#print axioms darwin_arm64_arg_gpr_overflow_none
#print axioms p9_sysv_arg_count_valid_iff
#print axioms p9_negctrl_reloc_crossing_blob_end_rejected
#print axioms p9_negctrl_reloc_width_3_rejected
#print axioms p9_negctrl_overlapping_relocs_rejected
#print axioms minInt_comm
#print axioms maxInt_comm
#print axioms minInt_assoc
#print axioms maxInt_assoc
#print axioms minInt_idem
#print axioms maxInt_idem
#print axioms rangeJoin_comm
#print axioms rangeJoin_idem
#print axioms rangeJoin_valid_nonempty
#print axioms rangeJoin_sound_left
#print axioms rangeJoin_sound_right
#print axioms rangeJoin_preserves_nonneg
#print axioms rangeJoin_preserves_narrow_i32
#print axioms rangeJoin_preserves_u32
#print axioms rangeJoin_preserves_pos_nonzero
#print axioms rangeJoin_preserves_neg_nonzero
#print axioms rangeJoin_subsumed_by_common_bound
#print axioms nonNullJoin_comm
#print axioms nonNullJoin_assoc
#print axioms nonNullJoin_idem
#print axioms nonNullJoin_true_iff
#print axioms alignedJoin_comm
#print axioms alignedJoin_idem
#print axioms alignedJoin_le_both
#print axioms alignedJoin_pow2_divides_both
#print axioms memFactValidAt_refl
#print axioms memVersionStep_aliasing_write_invalidates
#print axioms memVersionStep_disjoint_write_preserves
#print axioms memVersionStep_monotonic
#print axioms kbc_fact_section_header_roundtrip
#print axioms kbc_fact_section_header_injective
#print axioms p9_negctrl_rangeJoin_opposite_signs_loses_nonzero
#print axioms p9_negctrl_rangeJoin_wide_loses_narrow_i32
#print axioms p9_negctrl_nonNullJoin_unknown_drops_nonnull
#print axioms p9_negctrl_stale_mem_version_rejected
#print axioms f64_pack_lt_pow2_64
#print axioms f64_pack_roundtrip
#print axioms f64_pack_injective
#print axioms f32_pack_lt_pow2_32
#print axioms f32_pack_roundtrip
#print axioms f32_pack_injective
#print axioms f64_classification_exhaustive
#print axioms f64_finite_not_inf_and_not_nan
#print axioms f64_inf_not_nan
#print axioms f64_pos_zero_classification
#print axioms f64_neg_zero_classification
#print axioms f64_pos_inf_classification
#print axioms f64_neg_inf_classification
#print axioms f64_qnan_classification
#print axioms f64_abs_clears_sign
#print axioms f64_abs_preserves_exp_mant
#print axioms f64_abs_idempotent
#print axioms f64_abs_preserves_classification
#print axioms f64_neg_flips_sign
#print axioms f64_neg_preserves_exp_mant
#print axioms f64_neg_involutive
#print axioms f64_neg_swaps_zeros
#print axioms f64_neg_preserves_classification
#print axioms f64_copysign_exact_fields
#print axioms f64_copysign_self_id
#print axioms f64_copysign_abs_recovers_self
#print axioms f64_copysign_pos_eq_abs
#print axioms arm64_fmaxd_propagates_qnan_left
#print axioms arm64_fmaxd_propagates_qnan_right
#print axioms arm64_fmaxd_signed_zeros_picks_pos
#print axioms amd64_maxsd_qnan_left_returns_second
#print axioms amd64_maxsd_signed_zeros_returns_second
#print axioms arm64_fcmp_code_injective_and_lt_16
#print axioms arm64_fcmp_unordered_is_12
#print axioms amd64_ucomisd_code_injective_and_lt_16
#print axioms amd64_ucomisd_lt_1_unordered_3
#print axioms truncSatClamp_in_bounds
#print axioms truncSatClamp_id_in_range
#print axioms truncSatClamp_idempotent
#print axioms truncSatClamp_mono
#print axioms p9_negctrl_neg_zero_bits_ne_pos_zero
#print axioms p9_negctrl_amd64_maxsd_vs_arm64_fmaxd_diverge_on_nan
#print axioms p9_negctrl_amd64_maxsd_vs_arm64_fmaxd_diverge_on_signed_zeros
#print axioms p9_negctrl_f64_abs_neg_zero_not_neg_zero
#print axioms p9_swar_aligned_end_bounds
#print axioms p9_swar_aligned_end_tail_lt_8
#print axioms p9_swar_aligned_end_div8
#print axioms p9_swar_aligned_end_partition
#print axioms p9_swar_aligned_end_short_eq_start
#print axioms p9_swar_lane_offset_bounds
#print axioms p9_swar_lane_offset_in_word
#print axioms swarPack4_lt
#print axioms swarPack4_lanes
#print axioms swarPack4_inj
#print axioms swar_lo_div_mod
#print axioms p9_swar_pack8_lane_roundtrip
#print axioms p9_swar_pack8_injective
#print axioms p9_swar_broadcast_lane_exact
#print axioms p9_swar_first_hit_word_bounds
#print axioms scalarScanAux_step8
#print axioms p9_swar_first_hit_word_matches_scalar8
#print axioms swarScanWordsAux_eq_scalar
#print axioms p9_swar_scan_eq_scalar_scan
#print axioms p9_negctrl_swar_unaligned_tail_missed_without_tail_loop
#print axioms p9_packTag4_roundtrip
#print axioms p9_packTag4_injective
#print axioms p9_packTag4_diff_len_ne
#print axioms p9_packTag8_nonzero_prefix_distinct
#print axioms p9_macro_bloom_single_bit_matches
#print axioms p9_macro_bloom_union_monotone
#print axioms p9_amd64_rx_fast_in_range_8_15
#print axioms p9_rv64_abi_a_regs_exact
#print axioms p9_rv64_abi_t_regs_exact
#print axioms p9_rv64_abi_s_regs_exact
#print axioms p9_negctrl_packTag4_truncated_len_collides
#print axioms p9_arena_inst_idx_valid_iff
#print axioms p9_arena_append_fresh_idx_in_bounds
#print axioms p9_arena_append_preserves_other_blocks
#print axioms p9_arena_append_sets_head_when_empty
#print axioms p9_arena_append_links_prev_tail
#print axioms p9_arena_strict_increasing_terminates
#print axioms p9_data_le16_exact_bytes
#print axioms p9_data_le32_exact_bytes
#print axioms p9_chunk_global_line_ge_one
#print axioms p9_chunk_global_line_strict_mono
#print axioms p9_negctrl_arena_self_loop_violates_strict_order
#print axioms p9_parallel_clamp_workers_bounds
#print axioms p9_parallel_clamp_workers_le_n
#print axioms p9_parallel_clamp_workers_singleton_one
#print axioms p9_parallel_rr_mod_worker
#print axioms p9_parallel_rr_div_slot
#print axioms p9_parallel_rr_right_inv
#print axioms p9_parallel_rr_injective
#print axioms p9_parallel_rr_distinct_workers_disjoint
#print axioms p9_parallel_rr_slot_strict_mono
#print axioms p9_parallel_rr_upper_bound
#print axioms parallelMergeAt_eq_seqMapAt
#print axioms seqMapAt_cons_shift
#print axioms seqMapAt_zero_eq_map
#print axioms p9_parallel_deterministic_1T_eq_NT
#print axioms p9_negctrl_parallel_oob_worker_collides

end P9IrMetatheory
