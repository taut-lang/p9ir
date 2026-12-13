// examples/verify_equiv/routines_arm64.s — Real Go Plan 9 ARM64 Routines for Z3 Alive2 Equivalence Verification
#include "textflag.h"

// math/bits.ReverseBytes64
TEXT ·ReverseBytes64(SB),NOSPLIT,$0-16
	MOVD	x+0(FP), R0
	REV	R0, R0
	MOVD	R0, ret+8(FP)
	RET

// math/bits.RotateLeft64(x, k)
TEXT ·RotateLeft64(SB),NOSPLIT,$0-24
	MOVD	x+0(FP), R0
	MOVD	k+8(FP), R1
	NEG	R1, R1
	ROR	R1, R0, R0
	MOVD	R0, ret+16(FP)
	RET

// math/bits.RotateRight64(x, k)
TEXT ·RotateRight64(SB),NOSPLIT,$0-24
	MOVD	x+0(FP), R0
	MOVD	k+8(FP), R1
	ROR	R1, R0, R0
	MOVD	R0, ret+16(FP)
	RET

// math/bits.LeadingZeros64
TEXT ·LeadingZeros64(SB),NOSPLIT,$0-16
	MOVD	x+0(FP), R0
	CLZ	R0, R0
	MOVD	R0, ret+8(FP)
	RET

// math/bits.TrailingZeros64
TEXT ·TrailingZeros64(SB),NOSPLIT,$0-16
	MOVD	x+0(FP), R0
	RBIT	R0, R0
	CLZ	R0, R0
	MOVD	R0, ret+8(FP)
	RET

// math/bits.Mul64 high word (UMULH)
TEXT ·MulHi64(SB),NOSPLIT,$0-24
	MOVD	a+0(FP), R0
	MOVD	b+8(FP), R1
	UMULH	R1, R0, R0
	MOVD	R0, ret+16(FP)
	RET

// math/bits.Add64 carry bit: returns 1 if unsigned a + b overflows 64 bits, else 0
TEXT ·Add64Carry(SB),NOSPLIT,$0-24
	MOVD	a+0(FP), R0
	MOVD	b+8(FP), R1
	ADDS	R1, R0, R2
	ADC	ZR, ZR, R0
	MOVD	R0, ret+16(FP)
	RET

// math/bits.Sub64 borrow bit: returns 1 if unsigned a < b, else 0
TEXT ·Sub64Borrow(SB),NOSPLIT,$0-24
	MOVD	a+0(FP), R0
	MOVD	b+8(FP), R1
	SUBS	R1, R0, R2
	CSET	LO, R0
	MOVD	R0, ret+16(FP)
	RET

// Signed Min64(a, b) using Plan 9 ARM64 CMP + CSEL
TEXT ·Min64(SB),NOSPLIT,$0-24
	MOVD	a+0(FP), R0
	MOVD	b+8(FP), R1
	CMP	R0, R1
	CSEL	LT, R1, R0, R0
	MOVD	R0, ret+16(FP)
	RET

// Signed Abs64(x) using CMP + CNEG
TEXT ·Abs64(SB),NOSPLIT,$0-16
	MOVD	x+0(FP), R0
	CMP	$0, R0
	CNEG	LT, R0, R0
	MOVD	R0, ret+8(FP)
	RET

// Real GOROOT internal/runtime/atomic/atomic_arm64.s: Load64
TEXT ·AtomicLoad64(SB),NOSPLIT,$0-16
	MOVD	ptr+0(FP), R0
	LDAR	(R0), R0
	MOVD	R0, ret+8(FP)
	RET

// Real GOROOT internal/runtime/atomic/atomic_arm64.s: Xchg64 (LSE)
TEXT ·AtomicXchg64(SB),NOSPLIT,$0-24
	MOVD	ptr+0(FP), R0
	MOVD	new+8(FP), R1
	SWPALD	R1, (R0), R2
	MOVD	R2, ret+16(FP)
	RET

// Real GOROOT internal/runtime/atomic/atomic_arm64.s: Xadd64 (LSE)
TEXT ·AtomicXadd64(SB),NOSPLIT,$0-24
	MOVD	ptr+0(FP), R0
	MOVD	delta+8(FP), R1
	LDADDALD	R1, (R0), R2
	ADD	R1, R2
	MOVD	R2, ret+16(FP)
	RET

// Real GOROOT internal/runtime/atomic/atomic_arm64.s: Cas64 (LSE)
TEXT ·AtomicCas64(SB),NOSPLIT,$0-32
	MOVD	ptr+0(FP), R0
	MOVD	old+8(FP), R1
	MOVD	new+16(FP), R2
	MOVD	R1, R3
	CASALD	R3, (R0), R2
	CMP	R1, R3
	CSET	EQ, R0
	MOVD	R0, ret+24(FP)
	RET

// Real GOROOT internal/bytealg/equal_arm64.s 8-byte fast path
TEXT ·Equal8(SB),NOSPLIT,$0-24
	MOVD	a+0(FP), R0
	MOVD	b+8(FP), R1
	MOVD	(R0), R4
	MOVD	(R1), R5
	EOR	R4, R5
	CMP	$0, R5
	CSET	EQ, R0
	MOVD	R0, ret+16(FP)
	RET

// Real GOROOT internal/bytealg/compare_arm64.s 8-byte big-endian lexicographic compare
TEXT ·Compare8(SB),NOSPLIT,$0-24
	MOVD	a+0(FP), R0
	MOVD	b+8(FP), R1
	MOVD	(R0), R4
	MOVD	(R1), R5
	REV	R4, R4
	REV	R5, R5
	CMP	R5, R4
	CSET	NE, R0
	CNEG	LO, R0, R0
	MOVD	R0, ret+16(FP)
	RET


// =========================================================================
// M2.2 ARM64 SHA3, EXTR, MOVK, LDPW & BIC Routines
// =========================================================================

// Go 1.25 SHA3 VEOR3: a ^ b ^ c
TEXT ·Xor3_64(SB),NOSPLIT,$0-32
	MOVD	a+0(FP), R0
	MOVD	b+8(FP), R1
	MOVD	c+16(FP), R2
	VMOV	R0, V0.D[0]
	VMOV	R1, V1.D[0]
	VMOV	R2, V2.D[0]
	VEOR3	V0.B16, V1.B16, V2.B16, V3.B16
	VMOV	V3.D[0], R0
	MOVD	R0, ret+24(FP)
	RET

// Go 1.25 SHA3 VBCAX: a ^ (b & ~c)
TEXT ·Bcax64(SB),NOSPLIT,$0-32
	MOVD	a+0(FP), R0
	MOVD	b+8(FP), R1
	MOVD	c+16(FP), R2
	VMOV	R0, V0.D[0]
	VMOV	R1, V1.D[0]
	VMOV	R2, V2.D[0]
	VBCAX	V2.B16, V1.B16, V0.B16, V3.B16
	VMOV	V3.D[0], R0
	MOVD	R0, ret+24(FP)
	RET

// Go 1.25 SHA3 VRAX1: a ^ ROL64(b, 1)
TEXT ·Rax1_64(SB),NOSPLIT,$0-24
	MOVD	a+0(FP), R0
	MOVD	b+8(FP), R1
	VMOV	R0, V0.D[0]
	VMOV	R1, V1.D[0]
	VRAX1	V1.D2, V0.D2, V2.D2
	VMOV	V2.D[0], R0
	MOVD	R0, ret+16(FP)
	RET

// Go 1.25 SHA3 VXAR $13: ROR64(a ^ b, 13)
TEXT ·Xar13_64(SB),NOSPLIT,$0-24
	MOVD	a+0(FP), R0
	MOVD	b+8(FP), R1
	VMOV	R0, V0.D[0]
	VMOV	R1, V1.D[0]
	VXAR	$13, V1.D2, V0.D2, V2.D2
	VMOV	V2.D[0], R0
	MOVD	R0, ret+16(FP)
	RET

// ARM64 EXTR $17, lo, hi, Rd
TEXT ·Extr17_64(SB),NOSPLIT,$0-24
	MOVD	lo+0(FP), R0
	MOVD	hi+8(FP), R1
	EXTR	$17, R0, R1, R0
	MOVD	R0, ret+16(FP)
	RET

// ARM64 MOVK $(0x1234<<16), R0
TEXT ·Movk64(SB),NOSPLIT,$0-16
	MOVD	x+0(FP), R0
	MOVK	$(0x1234<<16), R0
	MOVD	R0, ret+8(FP)
	RET

// ARM64 LDPW (R0), (R1, R2); ADD R2, R1, R0
TEXT ·LdpwSum64(SB),NOSPLIT,$0-16
	MOVD	ptr+0(FP), R0
	LDPW	(R0), (R1, R2)
	ADD	R2, R1, R0
	MOVD	R0, ret+8(FP)
	RET

// ARM64 BIC (~a) & b
TEXT ·Andn64(SB),NOSPLIT,$0-24
	MOVD	a+0(FP), R0
	MOVD	b+8(FP), R1
	BIC	R0, R1, R0
	MOVD	R0, ret+16(FP)
	RET

// =========================================================================
// M2.3 ARM64 Raw WORD Decoder, SVE / SVE2 & Conformance Bitfield/Cond Routines
// =========================================================================

// Raw AArch64 WORD $0xdac00c00 (`REV R0, R0`) decoded directly to portable KIR!
TEXT ·RawWordRev64(SB),NOSPLIT,$0-16
	MOVD	x+0(FP), R0
	WORD	$0xdac00c00
	MOVD	R0, ret+8(FP)
	RET

// Raw AArch64 WORD $0xdac01000 (`CLZ R0, R0`) decoded directly to portable KIR!
TEXT ·RawWordClz64(SB),NOSPLIT,$0-16
	MOVD	x+0(FP), R0
	WORD	$0xdac01000
	MOVD	R0, ret+8(FP)
	RET

// Raw AArch64 WORD $0x8b010000 (`ADD R1, R0, R0`) decoded directly to portable KIR!
TEXT ·RawWordAdd64(SB),NOSPLIT,$0-24
	MOVD	a+0(FP), R0
	MOVD	b+8(FP), R1
	WORD	$0x8b010000
	MOVD	R0, ret+16(FP)
	RET

// Raw AArch64 WORD $0xce020023 (`VEOR3 V2.B16, V1.B16, V0.B16, V3.B16`) -> proved == AMD64 raw EVEX VPTERNLOGQ!
TEXT ·RawWordXor3_64(SB),NOSPLIT,$0-32
	MOVD	a+0(FP), R0
	MOVD	b+8(FP), R1
	MOVD	c+16(FP), R2
	VMOV	R0, V0.D[0]
	VMOV	R1, V1.D[0]
	VMOV	R2, V2.D[0]
	WORD	$0xce020023
	VMOV	V3.D[0], R0
	MOVD	R0, ret+24(FP)
	RET

// ARM64 SVE scalar VL arithmetic: `RDVL $2, R1; ADDVL $3, R1, R0` -> 80
TEXT ·SveRdvlAddvl(SB),NOSPLIT,$0-8
	RDVL	$2, R1
	ADDVL	$3, R1, R0
	MOVD	R0, ret+0(FP)
	RET

// ARM64 SVE predicated 64-bit vector add: `PPTRUE P0.D; ZADD P0/M, Z1.D, Z0.D`
TEXT ·SvePredAddD(SB),NOSPLIT,$0-24
	MOVD	a+0(FP), R0
	MOVD	b+8(FP), R1
	ZDUP	R0, Z0.D
	ZDUP	R1, Z1.D
	PPTRUE	P0.D
	ZADD	P0/M, Z1.D, Z0.D
	VMOV	V0.D[0], R0
	MOVD	R0, ret+16(FP)
	RET

// ARM64 SVE `PWHILELO` + `ZSEL`: lane0 = (a <u b) ? x : y
TEXT ·SveWhileloSel(SB),NOSPLIT,$0-40
	MOVD	a+0(FP), R0
	MOVD	b+8(FP), R1
	MOVD	x+16(FP), R2
	MOVD	y+24(FP), R3
	ZDUP	R2, Z0.D
	ZDUP	R3, Z1.D
	PWHILELO	R0, R1, P0.D
	ZSEL	Z1.D, Z0.D, P0, Z2.D
	VMOV	V2.D[0], R0
	MOVD	R0, ret+32(FP)
	RET

// ARM64 SVE `ZDUP` + `ZLSR $7`
TEXT ·SveDupLsr(SB),NOSPLIT,$0-16
	MOVD	x+0(FP), R0
	ZDUP	R0, Z0.D
	ZLSR	$7, Z0.D, Z0.D
	VMOV	V0.D[0], R0
	MOVD	R0, ret+8(FP)
	RET

// ARM64 SVE `PPTRUE P0.D; PCNTP P0, P0.D, R0` -> 2
TEXT ·SveCntpAll(SB),NOSPLIT,$0-8
	PPTRUE	P0.D
	PCNTP	P0, P0.D, R0
	MOVD	R0, ret+0(FP)
	RET

// ARM64 Conformance `BFI $8, src, $16, dst`
TEXT ·Arm64Bfi(SB),NOSPLIT,$0-24
	MOVD	dst+0(FP), R0
	MOVD	src+8(FP), R1
	BFI	$8, R1, $16, R0
	MOVD	R0, ret+16(FP)
	RET

// ARM64 Conformance `BFXIL $12, src, $20, dst`
TEXT ·Arm64Bfxil(SB),NOSPLIT,$0-24
	MOVD	dst+0(FP), R0
	MOVD	src+8(FP), R1
	BFXIL	$12, R1, $20, R0
	MOVD	R0, ret+16(FP)
	RET

// ARM64 Conformance `SBFIZ $8, x, $16, dst`
TEXT ·Arm64Sbfiz(SB),NOSPLIT,$0-16
	MOVD	x+0(FP), R0
	SBFIZ	$8, R0, $16, R0
	MOVD	R0, ret+8(FP)
	RET

// ARM64 Conformance `UBFXW $4, x, $12, dst`
TEXT ·Arm64Ubfxw(SB),NOSPLIT,$0-16
	MOVD	x+0(FP), R0
	UBFXW	$4, R0, $12, R0
	MOVD	R0, ret+8(FP)
	RET

// ARM64 Conformance `CMP b, a; CINV EQ, c, r`
TEXT ·Arm64CinvEq(SB),NOSPLIT,$0-32
	MOVD	a+0(FP), R0
	MOVD	b+8(FP), R1
	MOVD	c+16(FP), R2
	CMP	R1, R0
	CINV	EQ, R2, R0
	MOVD	R0, ret+24(FP)
	RET

// ARM64 `MADD Rm, Ra, Rn, Rd` => `Ra + Rn*Rm` (Z3 cross-impl regression)
TEXT ·Arm64MaddOrder(SB),NOSPLIT,$0-32
	MOVD	a+0(FP), R0
	MOVD	b+8(FP), R1
	MOVD	c+16(FP), R2
	MADD	R0, R2, R1, R0
	MOVD	R0, ret+24(FP)
	RET

// ARM64 `CCMP cond, Rn, Rm, $nzcv` => `Rn - Rm` (Z3 cross-impl regression)
TEXT ·Arm64CcmpOrder(SB),NOSPLIT,$0-32
	MOVD	a+0(FP), R0
	MOVD	b+8(FP), R1
	MOVD	c+16(FP), R2
	CMP	R1, R0
	CCMP	EQ, R2, R0, $0
	CSET	LT, R0
	MOVD	R0, ret+24(FP)
	RET

// ARM64 NEON `VADD V1.B16, V0.B16, V0.B16` exact 8-bit lane add (Z3 cross-impl regression)
TEXT ·NeonVaddB16(SB),NOSPLIT,$0-24
	MOVD	a+0(FP), R0
	MOVD	b+8(FP), R1
	VMOV	R0, V0.D[0]
	VMOV	R1, V1.D[0]
	VADD	V1.B16, V0.B16, V0.B16
	VMOV	V0.D[0], R0
	MOVD	R0, ret+16(FP)
	RET

// ARM64 NEON `VREV64 V0.H8, V0.H8` halfword reversal (Z3 cross-impl regression)
TEXT ·NeonVrev64H8(SB),NOSPLIT,$0-16
	MOVD	x+0(FP), R0
	VMOV	R0, V0.D[0]
	VREV64	V0.H8, V0.H8
	VMOV	V0.D[0], R0
	MOVD	R0, ret+8(FP)
	RET

// ARM64 NEON `VZIP1 V1.B16, V0.B16, V0.B16` byte interleave (Z3 cross-impl regression)
TEXT ·NeonVzip1B16(SB),NOSPLIT,$0-24
	MOVD	a+0(FP), R0
	MOVD	b+8(FP), R1
	VMOV	R0, V0.D[0]
	VMOV	R1, V1.D[0]
	VZIP1	V1.B16, V0.B16, V0.B16
	VMOV	V0.D[0], R0
	MOVD	R0, ret+16(FP)
	RET

// ARM64 `UDIV R1, R0, R0` trap-free (b == 0 => 0)
TEXT ·Arm64UdivSafe(SB),NOSPLIT,$0-24
	MOVD	a+0(FP), R0
	MOVD	b+8(FP), R1
	UDIV	R1, R0, R0
	MOVD	R0, ret+16(FP)
	RET

// ARM64 `SDIV R1, R0, R0` trap-free (b == 0 => 0, INT64_MIN/-1 => INT64_MIN)
TEXT ·Arm64SdivSafe(SB),NOSPLIT,$0-24
	MOVD	a+0(FP), R0
	MOVD	b+8(FP), R1
	SDIV	R1, R0, R0
	MOVD	R0, ret+16(FP)
	RET

// ARM64 `UDIVW R1, R0, R0` trap-free 32-bit zero-extended
TEXT ·Arm64UdivwSafe(SB),NOSPLIT,$0-24
	MOVD	a+0(FP), R0
	MOVD	b+8(FP), R1
	UDIVW	R1, R0, R0
	MOVD	R0, ret+16(FP)
	RET

// ARM64 `SDIVW R1, R0, R0` trap-free 32-bit zero-extended (INT32_MIN/-1 => 0x80000000)
TEXT ·Arm64SdivwSafe(SB),NOSPLIT,$0-24
	MOVD	a+0(FP), R0
	MOVD	b+8(FP), R1
	SDIVW	R1, R0, R0
	MOVD	R0, ret+16(FP)
	RET

// ARM64 IEEE-754 `FMAXD` (NaN-propagating & +0.0 > -0.0; verified via `kova run` oracle!)
TEXT ·Arm64FmaxdBits(SB),NOSPLIT,$0-24
	MOVD	a+0(FP), R0
	MOVD	b+8(FP), R1
	FMOVD	R0, F0
	FMOVD	R1, F1
	FMAXD	F1, F0, F2
	FMOVD	F2, R0
	MOVD	R0, ret+16(FP)
	RET

// ARM64 IEEE-754 `FMIND` (NaN-propagating & -0.0 < +0.0; verified via `kova run` oracle!)
TEXT ·Arm64FmindBits(SB),NOSPLIT,$0-24
	MOVD	a+0(FP), R0
	MOVD	b+8(FP), R1
	FMOVD	R0, F0
	FMOVD	R1, F1
	FMIND	F1, F0, F2
	FMOVD	F2, R0
	MOVD	R0, ret+16(FP)
	RET

// ARM64 `FCMPD` NZCV packing (`bit0=N, bit1=Z, bit2=C, bit3=V`; unordered NaN => 0b1100 = 12)
TEXT ·Arm64FcmpdFlags(SB),NOSPLIT,$0-24
	MOVD	a+0(FP), R0
	MOVD	b+8(FP), R1
	FMOVD	R0, F0
	FMOVD	R1, F1
	FCMPD	F1, F0
	CSET	MI, R4
	CSET	EQ, R5
	CSET	CS, R6
	CSET	VS, R7
	ORR	R5<<1, R4, R4
	ORR	R6<<2, R4, R4
	ORR	R7<<3, R4, R4
	MOVD	R4, ret+16(FP)
	RET

// ARM64 `FCMPD` + `FCSELD LT` on NaN (unordered sets V=1, N=0 => LT(N!=V) is TRUE!)
TEXT ·Arm64FcseldLtBits(SB),NOSPLIT,$0-24
	MOVD	a+0(FP), R0
	MOVD	b+8(FP), R1
	FMOVD	R0, F0
	FMOVD	R1, F1
	FCMPD	F1, F0
	FCSELD	LT, F0, F1, F2
	FMOVD	F2, R0
	MOVD	R0, ret+16(FP)
	RET
