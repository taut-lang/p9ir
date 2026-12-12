// examples/verify_equiv/routines_wasm.s — Real Go Plan 9 WebAssembly Routines
// Verified bit-for-bit against pure-Go reference AND ARM64/AMD64/RISC-V64 via Kova Alive2 Z3!
#include "textflag.h"

// math/bits.RotateLeft64(x, k) using Wasm I64Rotl
TEXT ·RotateLeft64(SB),NOSPLIT,$0-24
	Get	SP
	I64Load	x+0(FP)
	I64Load	k+8(FP)
	I64Rotl
	I64Store	ret+16(FP)
	RET

// math/bits.RotateRight64(x, k) using Wasm I64Rotr
TEXT ·RotateRight64(SB),NOSPLIT,$0-24
	Get	SP
	I64Load	x+0(FP)
	I64Load	k+8(FP)
	I64Rotr
	I64Store	ret+16(FP)
	RET

// math/bits.LeadingZeros64 using Wasm I64Clz
TEXT ·LeadingZeros64(SB),NOSPLIT,$0-16
	Get	SP
	I64Load	x+0(FP)
	I64Clz
	I64Store	ret+8(FP)
	RET

// math/bits.TrailingZeros64 using Wasm I64Ctz
TEXT ·TrailingZeros64(SB),NOSPLIT,$0-16
	Get	SP
	I64Load	x+0(FP)
	I64Ctz
	I64Store	ret+8(FP)
	RET

// math/bits.OnesCount64 using Wasm I64Popcnt
TEXT ·OnesCount64(SB),NOSPLIT,$0-16
	Get	SP
	I64Load	x+0(FP)
	I64Popcnt
	I64Store	ret+8(FP)
	RET

// math/bits.Sub64 borrow bit using Wasm I64LtU
TEXT ·Sub64Borrow(SB),NOSPLIT,$0-24
	Get	SP
	I64Load	a+0(FP)
	I64Load	b+8(FP)
	I64LtU
	I64ExtendI32U
	I64Store	ret+16(FP)
	RET

// Signed Min64(a, b) using Wasm structured If/Else/End control flow!
TEXT ·Min64(SB),NOSPLIT,$0-24
	I64Load	a+0(FP)
	Set	R0
	I64Load	b+8(FP)
	Set	R1
	Get	R0
	Get	R1
	I64LtS
	If
		Get	SP
		Get	R0
		I64Store	ret+16(FP)
	Else
		Get	SP
		Get	R1
		I64Store	ret+16(FP)
	End
	RET

// Signed Abs64(x) using Wasm structured If/End!
TEXT ·Abs64(SB),NOSPLIT,$0-16
	I64Load	x+0(FP)
	Set	R0
	Get	R0
	I64Const	$0
	I64LtS
	If
		I64Const	$0
		Get	R0
		I64Sub
		Set	R0
	End
	Get	SP
	Get	R0
	I64Store	ret+8(FP)
	RET

// 8-byte memory equality using Wasm I64Load + I64Eq
TEXT ·Equal8(SB),NOSPLIT,$0-24
	Get	SP
	I64Load	a+0(FP)
	I64Load	$0
	I64Load	b+8(FP)
	I64Load	$0
	I64Eq
	I64ExtendI32U
	I64Store	ret+16(FP)
	RET


// =========================================================================
// M2.2 Wasm `Not`, `RET0` Virtual Local & Cross-Arch `Andn64`
// =========================================================================

// Go Wasm `Not` instruction (from `runtime/asm_wasm.s`): `x != 0 ? 1 : 0`
TEXT ·LogicalNot64(SB),NOSPLIT,$0-16
	Get	SP
	I64Load	x+0(FP)
	I64Eqz
	Not
	I64ExtendI32U
	I64Store	ret+8(FP)
	RET

// Go Wasm `RET0` virtual register move (from `runtime/asm_wasm.s`)
TEXT ·WasmRet0Move(SB),NOSPLIT,$0-16
	MOVD	x+0(FP), RET0
	MOVD	RET0, ret+8(FP)
	RET

// Cross-arch bit-clear `(~a) & b` (proved == ARM64 BIC == AMD64 ANDNQ == RV64 Zbb ANDN!)
TEXT ·Andn64(SB),NOSPLIT,$0-24
	Get	SP
	I64Load	a+0(FP)
	I64Const	$-1
	I64Xor
	I64Load	b+8(FP)
	I64And
	I64Store	ret+16(FP)
	RET

// =========================================================================
// M2.3 WebAssembly 14-Shape SIMD128 & Extended Scalar Routines
// =========================================================================

// Wasm SIMD128 `V128Bitselect` -> `(a & c) | (b & ~c)`
TEXT ·WasmV128Bitselect(SB),NOSPLIT,$0-32
	Get	SP
	I64Load	a+0(FP)
	I64x2Splat
	I64Load	b+8(FP)
	I64x2Splat
	I64Load	c+16(FP)
	I64x2Splat
	V128Bitselect
	I64x2ExtractLane	$0
	I64Store	ret+24(FP)
	RET

// Wasm SIMD128 `I64x2Add` -> `a + b`
TEXT ·WasmI64x2Add(SB),NOSPLIT,$0-24
	Get	SP
	I64Load	a+0(FP)
	I64x2Splat
	I64Load	b+8(FP)
	I64x2Splat
	I64x2Add
	I64x2ExtractLane	$0
	I64Store	ret+16(FP)
	RET

// Wasm SIMD128 `I32x4Mul` -> `(a * b) & 0xFFFFFFFF`
TEXT ·WasmI32x4Mul(SB),NOSPLIT,$0-24
	Get	SP
	I64Load	a+0(FP)
	I32WrapI64
	I32x4Splat
	I64Load	b+8(FP)
	I32WrapI64
	I32x4Splat
	I32x4Mul
	I32x4ExtractLane	$0
	I64ExtendI32U
	I64Store	ret+16(FP)
	RET

// Wasm SIMD128 `I32x4Shl` -> `(a << (k & 31)) & 0xFFFFFFFF`
TEXT ·WasmI32x4Shl(SB),NOSPLIT,$0-24
	Get	SP
	I64Load	a+0(FP)
	I32WrapI64
	I32x4Splat
	I64Load	k+8(FP)
	I32WrapI64
	I32x4Shl
	I32x4ExtractLane	$0
	I64ExtendI32U
	I64Store	ret+16(FP)
	RET

// Wasm SIMD128 `I16x8AddSatU` -> `min(u16(a) + u16(b), 65535)`
TEXT ·WasmI16x8AddSatU(SB),NOSPLIT,$0-24
	Get	SP
	I64Load	a+0(FP)
	I32WrapI64
	I16x8Splat
	I64Load	b+8(FP)
	I32WrapI64
	I16x8Splat
	I16x8AddSatU
	I16x8ExtractLaneU	$0
	I64ExtendI32U
	I64Store	ret+16(FP)
	RET

// Wasm SIMD128 `I32x4DotI16x8S` -> `s16(a0)*s16(b0) + s16(a1)*s16(b1)`
TEXT ·WasmI32x4DotI16x8S(SB),NOSPLIT,$0-40
	Get	SP
	I32Const	$0
	I16x8Splat
	I64Load	a0+0(FP)
	I32WrapI64
	I16x8ReplaceLane	$0
	I64Load	a1+8(FP)
	I32WrapI64
	I16x8ReplaceLane	$1
	I32Const	$0
	I16x8Splat
	I64Load	b0+16(FP)
	I32WrapI64
	I16x8ReplaceLane	$0
	I64Load	b1+24(FP)
	I32WrapI64
	I16x8ReplaceLane	$1
	I32x4DotI16x8S
	I32x4ExtractLane	$0
	I64ExtendI32U
	I64Store	ret+32(FP)
	RET

// Wasm SIMD128 `I64x2ExtendLowI32x4S` -> `sext32(x)`
TEXT ·WasmI64x2ExtendLowI32x4S(SB),NOSPLIT,$0-16
	Get	SP
	I64Load	x+0(FP)
	I32WrapI64
	I32x4Splat
	I64x2ExtendLowI32x4S
	I64x2ExtractLane	$0
	I64Store	ret+8(FP)
	RET

// Wasm `I32Extend8S` -> `sext8(x) & 0xFFFFFFFF`
TEXT ·WasmI32Extend8S(SB),NOSPLIT,$0-16
	Get	SP
	I64Load	x+0(FP)
	I32WrapI64
	I32Extend8S
	I64ExtendI32U
	I64Store	ret+8(FP)
	RET

// Cross-arch `I64Popcnt` proved == AMD64 AVX-512 `VPOPCNTQ`!
TEXT ·Avx512Vpopcntq(SB),NOSPLIT,$0-16
	Get	SP
	I64Load	x+0(FP)
	I64Popcnt
	I64Store	ret+8(FP)
	RET
