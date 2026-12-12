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
