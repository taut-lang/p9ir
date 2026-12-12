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
