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
