// examples/verify_equiv/routines_arm.s — Real Go Plan 9 ARMv7 (32-bit) Routines
// Verified bit-for-bit against pure-Go 32-bit reference via Kova Alive2 Z3!
#include "textflag.h"

// math/bits.ReverseBytes32 (ARMv7 REV)
TEXT ·ReverseBytes32(SB),NOSPLIT,$0-8
	MOVW	x+0(FP), R0
	REV	R0, R0
	MOVW	R0, ret+4(FP)
	RET

// math/bits.RotateRight32(x, k) using ARMv7 barrel-shifter operand `R0@>R1`
TEXT ·RotateRight32(SB),NOSPLIT,$0-12
	MOVW	x+0(FP), R0
	MOVW	k+4(FP), R1
	MOVW	R0@>R1, R0
	MOVW	R0, ret+8(FP)
	RET

// math/bits.RotateLeft32(x, k) using RSB + barrel-shifter `R0@>R1`
TEXT ·RotateLeft32(SB),NOSPLIT,$0-12
	MOVW	x+0(FP), R0
	MOVW	k+4(FP), R1
	AND	$31, R1, R1
	RSB	$32, R1, R1
	MOVW	R0@>R1, R0
	MOVW	R0, ret+8(FP)
	RET

// math/bits.Add32 carry bit using ARMv7 `ADD.S` + `ADC`
TEXT ·Add32Carry(SB),NOSPLIT,$0-12
	MOVW	a+0(FP), R0
	MOVW	b+4(FP), R1
	ADD.S	R1, R0, R2
	MOVW	$0, R0
	ADC	$0, R0
	MOVW	R0, ret+8(FP)
	RET

// math/bits.Sub32 borrow bit using ARMv7 `SUB.S` + conditional `MOVW.CC`
TEXT ·Sub32Borrow(SB),NOSPLIT,$0-12
	MOVW	a+0(FP), R0
	MOVW	b+4(FP), R1
	SUB.S	R1, R0, R2
	MOVW	$0, R0
	MOVW.CC	$1, R0
	MOVW	R0, ret+8(FP)
	RET

// Signed 32-bit Min32(a, b) using ARMv7 `CMP` + conditional `MOVW.GT`
TEXT ·Min32(SB),NOSPLIT,$0-12
	MOVW	a+0(FP), R0
	MOVW	b+4(FP), R1
	CMP	R1, R0
	MOVW.GT	R1, R0
	MOVW	R0, ret+8(FP)
	RET

// Signed 32-bit Abs32(x) using ARMv7 `CMP` + conditional `RSB.LT`
TEXT ·Abs32(SB),NOSPLIT,$0-8
	MOVW	x+0(FP), R0
	CMP	$0, R0
	RSB.LT	$0, R0, R0
	MOVW	R0, ret+4(FP)
	RET

// math/bits.Mul32 high word using ARMv7 `MULLU` 32x32->64 widening multiply
TEXT ·MulHi32(SB),NOSPLIT,$0-12
	MOVW	a+0(FP), R0
	MOVW	b+4(FP), R1
	MULLU	R1, R0, (R2, R3)
	MOVW	R2, ret+8(FP)
	RET

// Bit-clear `a &^ b` using ARMv7 `BIC`
TEXT ·BitClear32(SB),NOSPLIT,$0-12
	MOVW	a+0(FP), R0
	MOVW	b+4(FP), R1
	BIC	R1, R0, R0
	MOVW	R0, ret+8(FP)
	RET

// Shifted add `a + (b << 2)` using ARMv7 barrel-shifter `R1<<2`
TEXT ·ShiftAdd32(SB),NOSPLIT,$0-12
	MOVW	a+0(FP), R0
	MOVW	b+4(FP), R1
	ADD	R1<<2, R0, R0
	MOVW	R0, ret+8(FP)
	RET

// 4-byte memory equality using ARMv7 word load + EOR + conditional `MOVW.EQ`
TEXT ·Equal4(SB),NOSPLIT,$0-12
	MOVW	a+0(FP), R0
	MOVW	b+4(FP), R1
	MOVW	(R0), R2
	MOVW	(R1), R3
	EOR	R2, R3, R2
	CMP	$0, R2
	MOVW	$0, R0
	MOVW.EQ	$1, R0
	MOVW	R0, ret+8(FP)
	RET

// 4-byte big-endian lexicographic compare using ARMv7 `REV` + `CMP` + `.HI` + `MVN.LO`
TEXT ·Compare4(SB),NOSPLIT,$0-12
	MOVW	a+0(FP), R0
	MOVW	b+4(FP), R1
	MOVW	(R0), R2
	MOVW	(R1), R3
	REV	R2, R2
	REV	R3, R3
	CMP	R3, R2
	MOVW	$0, R0
	MOVW.HI	$1, R0
	MVN.LO	$0, R0
	MOVW	R0, ret+8(FP)
	RET


// =========================================================================
// M2.2 ARMv7 DIVUHW, MULAWT & Scaled-Register-Offset Memory Load
// =========================================================================

// ARMv7 hardware UDIV (`DIVUHW divisor, numerator, dst`, returns 0 on div-by-0)
TEXT ·Divuhw32(SB),NOSPLIT,$0-12
	MOVW	num+0(FP), R0
	MOVW	div+4(FP), R1
	DIVUHW	R1, R0, R0
	MOVW	R0, ret+8(FP)
	RET

// Go ARM `MULAWT` (`SMMLA`: `((int64(int32(a)) * int64(int32(b))) >> 32) + acc`)
TEXT ·Mulawt32(SB),NOSPLIT,$0-16
	MOVW	a+0(FP), R0
	MOVW	b+4(FP), R1
	MOVW	acc+8(FP), R2
	MULAWT	R0, R1, R2, R0
	MOVW	R0, ret+12(FP)
	RET

// Go 1.24/1.25 `sys_windows_arm.s` scaled-register-offset load `MOVW R1<<2(R0), R0`
TEXT ·ScaledMemLoad32(SB),NOSPLIT,$0-12
	MOVW	base+0(FP), R0
	MOVW	idx+4(FP), R1
	MOVW	R1<<2(R0), R0
	MOVW	R0, ret+8(FP)
	RET

// =========================================================================
// M2.3 ARMv7 Bitfield, Byte-Extract, DSP Multiply & Raw WORD Decoder Routines
// =========================================================================

// ARM32 `BFC $8, $4, R0`
TEXT ·Arm32Bfc(SB),NOSPLIT,$0-8
	MOVW	x+0(FP), R0
	BFC	$8, $4, R0
	MOVW	R0, ret+4(FP)
	RET

// ARM32 `BFI $8, $4, R1, R0`
TEXT ·Arm32Bfi(SB),NOSPLIT,$0-12
	MOVW	a+0(FP), R0
	MOVW	b+4(FP), R1
	BFI	$8, $4, R1, R0
	MOVW	R0, ret+8(FP)
	RET

// ARM32 `BFX $8, $4, R0, R0`
TEXT ·Arm32Bfx(SB),NOSPLIT,$0-8
	MOVW	x+0(FP), R0
	BFX	$8, $4, R0, R0
	MOVW	R0, ret+4(FP)
	RET

// ARM32 `BFXU $8, $4, R0, R0`
TEXT ·Arm32Bfxu(SB),NOSPLIT,$0-8
	MOVW	x+0(FP), R0
	BFXU	$8, $4, R0, R0
	MOVW	R0, ret+4(FP)
	RET

// ARM32 `REVSH R0, R0`
TEXT ·Arm32Revsh(SB),NOSPLIT,$0-8
	MOVW	x+0(FP), R0
	REVSH	R0, R0
	MOVW	R0, ret+4(FP)
	RET

// ARM32 `XTAB R1, R0, R0`
TEXT ·Arm32Xtab(SB),NOSPLIT,$0-12
	MOVW	a+0(FP), R0
	MOVW	b+4(FP), R1
	XTAB	R1, R0, R0
	MOVW	R0, ret+8(FP)
	RET

// ARM32 `XTABU R1, R0, R0`
TEXT ·Arm32Xtabu(SB),NOSPLIT,$0-12
	MOVW	a+0(FP), R0
	MOVW	b+4(FP), R1
	XTABU	R1, R0, R0
	MOVW	R0, ret+8(FP)
	RET

// ARM32 `MMUL R0, R1, R0`
TEXT ·Arm32Mmul(SB),NOSPLIT,$0-12
	MOVW	a+0(FP), R0
	MOVW	b+4(FP), R1
	MMUL	R0, R1, R0
	MOVW	R0, ret+8(FP)
	RET

// ARM32 raw A32 `WORD $0xe6bf0f30` (`REV R0, R0`) decoded directly to portable KIR!
TEXT ·Arm32RawRev(SB),NOSPLIT,$0-8
	MOVW	x+0(FP), R0
	WORD	$0xe6bf0f30
	MOVW	R0, ret+4(FP)
	RET

// ARM32 raw A32 `WORD $0xe6bf0fb0` (`REV16 R0, R0`) decoded directly to portable KIR!
TEXT ·Arm32RawRev16(SB),NOSPLIT,$0-8
	MOVW	x+0(FP), R0
	WORD	$0xe6bf0fb0
	MOVW	R0, ret+4(FP)
	RET

// ARM32 `SLL R1, R0, R0` with ARMv7 Rs[7:0] >= 32 saturation (Z3 cross-impl regression)
TEXT ·Arm32SllSat(SB),NOSPLIT,$0-12
	MOVW	a+0(FP), R0
	MOVW	k+4(FP), R1
	SLL	R1, R0, R0
	MOVW	R0, ret+8(FP)
	RET

// ARM32 `SRA R1, R0, R0` with ARMv7 Rs[7:0] >= 32 saturation (Z3 cross-impl regression)
TEXT ·Arm32SraSat(SB),NOSPLIT,$0-12
	MOVW	a+0(FP), R0
	MOVW	k+4(FP), R1
	SRA	R1, R0, R0
	MOVW	R0, ret+8(FP)
	RET

// ARM32 `MMULS R0, R1, R2, R0` (ARMv7 SMMLS: `((Ra << 32) - SInt(Rn)*SInt(Rm)) >>> 32`, bit-31 borrow regression!)
TEXT ·Arm32MmulsBorrow(SB),NOSPLIT,$0-16
	MOVW	a+0(FP), R0
	MOVW	b+4(FP), R1
	MOVW	acc+8(FP), R2
	MMULS	R0, R1, R2, R0
	MOVW	R0, ret+12(FP)
	RET

// ARM32 `MMULA R0, R1, R2, R0` (ARMv7 SMMLA: `((Ra << 32) + SInt(Rn)*SInt(Rm)) >>> 32`)
TEXT ·Arm32MmulaExact(SB),NOSPLIT,$0-16
	MOVW	a+0(FP), R0
	MOVW	b+4(FP), R1
	MOVW	acc+8(FP), R2
	MMULA	R0, R1, R2, R0
	MOVW	R0, ret+12(FP)
	RET

// ARM32 `MOVW.S R0<<R1, R2` barrel-shifter LSL carry-out (preserves C=1 when R1[7:0]==0!)
TEXT ·Arm32BarrelLslCarry(SB),NOSPLIT,$0-12
	MOVW	a+0(FP), R0
	MOVW	k+4(FP), R1
	CMP	R0, R0
	MOVW.S	R0<<R1, R2
	MOVW	$0, R3
	ADC	$0, R3, R3
	MOVW	R3, ret+8(FP)
	RET

// ARM32 `MOVW.S R0>>R1, R2` barrel-shifter LSR carry-out (preserves C=1 when R1[7:0]==0!)
TEXT ·Arm32BarrelLsrCarry(SB),NOSPLIT,$0-12
	MOVW	a+0(FP), R0
	MOVW	k+4(FP), R1
	CMP	R0, R0
	MOVW.S	R0>>R1, R2
	MOVW	$0, R3
	ADC	$0, R3, R3
	MOVW	R3, ret+8(FP)
	RET

// ARM32 `MOVW.S R0->R1, R2` barrel-shifter ASR carry-out (preserves C=1 when R1[7:0]==0!)
TEXT ·Arm32BarrelAsrCarry(SB),NOSPLIT,$0-12
	MOVW	a+0(FP), R0
	MOVW	k+4(FP), R1
	CMP	R0, R0
	MOVW.S	R0->R1, R2
	MOVW	$0, R3
	ADC	$0, R3, R3
	MOVW	R3, ret+8(FP)
	RET

// ARM32 `MOVW.S R0@>R1, R2` barrel-shifter ROR carry-out (bit 31 of rotated out; preserves C=1 when R1[7:0]==0!)
TEXT ·Arm32BarrelRorCarry(SB),NOSPLIT,$0-12
	MOVW	a+0(FP), R0
	MOVW	k+4(FP), R1
	CMP	R0, R0
	MOVW.S	R0@>R1, R2
	MOVW	$0, R3
	ADC	$0, R3, R3
	MOVW	R3, ret+8(FP)
	RET

// ARM32 `DIVHW R1, R0, R0` hardware signed 32-bit division (b == 0 => 0, INT32_MIN/-1 => 0x80000000)
TEXT ·Arm32DivhwSafe(SB),NOSPLIT,$0-12
	MOVW	a+0(FP), R0
	MOVW	b+4(FP), R1
	DIVHW	R1, R0, R0
	MOVW	R0, ret+8(FP)
	RET
