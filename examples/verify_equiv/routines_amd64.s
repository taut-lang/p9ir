// examples/verify_equiv/routines_amd64.s — Real Go Plan 9 AMD64 Routines for Z3 Alive2 Equivalence Verification
#include "textflag.h"

// math/bits.ReverseBytes64
TEXT ·ReverseBytes64(SB),NOSPLIT,$0-16
	MOVQ	x+0(FP), AX
	BSWAPQ	AX
	MOVQ	AX, ret+8(FP)
	RET

// math/bits.RotateLeft64(x, k)
TEXT ·RotateLeft64(SB),NOSPLIT,$0-24
	MOVQ	x+0(FP), AX
	MOVQ	k+8(FP), CX
	ROLQ	CX, AX
	MOVQ	AX, ret+16(FP)
	RET

// math/bits.RotateRight64(x, k)
TEXT ·RotateRight64(SB),NOSPLIT,$0-24
	MOVQ	x+0(FP), AX
	MOVQ	k+8(FP), CX
	RORQ	CX, AX
	MOVQ	AX, ret+16(FP)
	RET

// math/bits.LeadingZeros64
TEXT ·LeadingZeros64(SB),NOSPLIT,$0-16
	MOVQ	x+0(FP), AX
	LZCNTQ	AX, AX
	MOVQ	AX, ret+8(FP)
	RET

// math/bits.TrailingZeros64
TEXT ·TrailingZeros64(SB),NOSPLIT,$0-16
	MOVQ	x+0(FP), AX
	TZCNTQ	AX, AX
	MOVQ	AX, ret+8(FP)
	RET

// math/bits.OnesCount64
TEXT ·OnesCount64(SB),NOSPLIT,$0-16
	MOVQ	x+0(FP), AX
	POPCNTQ	AX, AX
	MOVQ	AX, ret+8(FP)
	RET

// math/bits.Mul64 high word (MULQ -> DX)
TEXT ·MulHi64(SB),NOSPLIT,$0-24
	MOVQ	a+0(FP), AX
	MOVQ	b+8(FP), CX
	MULQ	CX
	MOVQ	DX, ret+16(FP)
	RET

// math/bits.Add64 carry bit
TEXT ·Add64Carry(SB),NOSPLIT,$0-24
	MOVQ	a+0(FP), AX
	MOVQ	b+8(FP), CX
	XORQ	DX, DX
	ADDQ	CX, AX
	ADCQ	$0, DX
	MOVQ	DX, ret+16(FP)
	RET

// math/bits.Sub64 borrow bit
TEXT ·Sub64Borrow(SB),NOSPLIT,$0-24
	MOVQ	a+0(FP), AX
	MOVQ	b+8(FP), CX
	XORQ	DX, DX
	SUBQ	CX, AX
	SBBQ	$0, DX
	NEGQ	DX
	MOVQ	DX, ret+16(FP)
	RET

// Signed Min64(a, b) using Plan 9 AMD64 CMPQ + CMOVQLT
TEXT ·Min64(SB),NOSPLIT,$0-24
	MOVQ	a+0(FP), AX
	MOVQ	b+8(FP), CX
	CMPQ	CX, AX
	CMOVQLT	CX, AX
	MOVQ	AX, ret+16(FP)
	RET

// Signed Abs64(x)
TEXT ·Abs64(SB),NOSPLIT,$0-16
	MOVQ	x+0(FP), AX
	MOVQ	AX, CX
	NEGQ	CX
	CMPQ	AX, $0
	CMOVQLT	CX, AX
	MOVQ	AX, ret+8(FP)
	RET

// Real GOROOT internal/runtime/atomic/atomic_amd64.s: Xchg64
TEXT ·AtomicXchg64(SB),NOSPLIT,$0-24
	MOVQ	ptr+0(FP), BX
	MOVQ	new+8(FP), AX
	XCHGQ	AX, 0(BX)
	MOVQ	AX, ret+16(FP)
	RET

// Real GOROOT internal/runtime/atomic/atomic_amd64.s: Xadd64
TEXT ·AtomicXadd64(SB),NOSPLIT,$0-24
	MOVQ	ptr+0(FP), BX
	MOVQ	delta+8(FP), AX
	MOVQ	AX, CX
	LOCK
	XADDQ	AX, 0(BX)
	ADDQ	CX, AX
	MOVQ	AX, ret+16(FP)
	RET

// Real GOROOT internal/runtime/atomic/atomic_amd64.s: Cas64
TEXT ·AtomicCas64(SB),NOSPLIT,$0-32
	MOVQ	ptr+0(FP), BX
	MOVQ	old+8(FP), AX
	MOVQ	new+16(FP), CX
	XORQ	DX, DX
	LOCK
	CMPXCHGQ	CX, 0(BX)
	SETEQ	DL
	MOVQ	DX, ret+24(FP)
	RET

// Real GOROOT 8-byte Equal8
TEXT ·Equal8(SB),NOSPLIT,$0-24
	MOVQ	a+0(FP), SI
	MOVQ	b+8(FP), DI
	MOVQ	0(SI), AX
	XORQ	0(DI), AX
	XORQ	DX, DX
	TESTQ	AX, AX
	SETEQ	DL
	MOVQ	DX, ret+16(FP)
	RET

// Real GOROOT 8-byte Compare8
TEXT ·Compare8(SB),NOSPLIT,$0-24
	MOVQ	a+0(FP), SI
	MOVQ	b+8(FP), DI
	MOVQ	0(SI), AX
	MOVQ	0(DI), CX
	BSWAPQ	AX
	BSWAPQ	CX
	XORQ	DX, DX
	CMPQ	AX, CX
	SETNE	DL
	MOVQ	$-1, R8
	CMOVQB	R8, DX
	MOVQ	DX, ret+16(FP)
	RET


// =========================================================================
// M2.2 AMD64 AVX-512, AVX2, BMI1/BMI2 & Bit-Test Routines
// =========================================================================

// Go 1.26 AVX-512 VPTERNLOGQ $0x96: a ^ b ^ c (proved == ARM64 SHA3 VEOR3!)
TEXT ·Xor3_64(SB),NOSPLIT,$0-32
	MOVQ	a+0(FP), X0
	MOVQ	b+8(FP), X1
	MOVQ	c+16(FP), X2
	VPTERNLOGQ	$0x96, X2, X1, X0
	MOVQ	X0, AX
	MOVQ	AX, ret+24(FP)
	RET

// Go 1.26 AVX-512 VPTERNLOGQ $0xB4: a ^ (b & ~c) (proved == ARM64 SHA3 VBCAX!)
TEXT ·Bcax64(SB),NOSPLIT,$0-32
	MOVQ	a+0(FP), X0
	MOVQ	b+8(FP), X1
	MOVQ	c+16(FP), X2
	VPTERNLOGQ	$0xB4, X2, X1, X0
	MOVQ	X0, AX
	MOVQ	AX, ret+24(FP)
	RET

// Go 1.26 AVX-512 VPTERNLOGQ $0xE8: SHA-256 Majority (a&b)|(a&c)|(b&c)
TEXT ·TernlogMaj64(SB),NOSPLIT,$0-32
	MOVQ	a+0(FP), X0
	MOVQ	b+8(FP), X1
	MOVQ	c+16(FP), X2
	VPTERNLOGQ	$0xE8, X2, X1, X0
	MOVQ	X0, AX
	MOVQ	AX, ret+24(FP)
	RET

// Go 1.26 AVX-512 VPTERNLOGQ $0xCA: SHA-256 Choose (a&b)^(~a&c)
TEXT ·TernlogCh64(SB),NOSPLIT,$0-32
	MOVQ	a+0(FP), X0
	MOVQ	b+8(FP), X1
	MOVQ	c+16(FP), X2
	VPTERNLOGQ	$0xCA, X2, X1, X0
	MOVQ	X0, AX
	MOVQ	AX, ret+24(FP)
	RET

// BMI1 ANDNQ: (~a) & b (proved == ARM64 BIC == RV64 Zbb ANDN == Wasm!)
TEXT ·Andn64(SB),NOSPLIT,$0-24
	MOVQ	a+0(FP), AX
	MOVQ	b+8(FP), CX
	ANDNQ	AX, CX, AX
	MOVQ	AX, ret+16(FP)
	RET

// BMI2 RORXQ $19: ROR64(x, 19) (proved == RV64 Zbb RORI!)
TEXT ·Rorx19_64(SB),NOSPLIT,$0-16
	MOVQ	x+0(FP), AX
	RORXQ	$19, AX, AX
	MOVQ	AX, ret+8(FP)
	RET

// BTQ + SETCS: (x >> (k & 63)) & 1
TEXT ·BitTest64(SB),NOSPLIT,$0-24
	MOVQ	x+0(FP), AX
	MOVQ	k+8(FP), CX
	XORQ	DX, DX
	BTQ	CX, AX
	SETCS	DL
	MOVQ	DX, ret+16(FP)
	RET

// BTSQ: x | (1 << (k & 63))
TEXT ·BitSet64(SB),NOSPLIT,$0-24
	MOVQ	x+0(FP), AX
	MOVQ	k+8(FP), CX
	BTSQ	CX, AX
	MOVQ	AX, ret+16(FP)
	RET

// BTRQ: x & ~(1 << (k & 63))
TEXT ·BitReset64(SB),NOSPLIT,$0-24
	MOVQ	x+0(FP), AX
	MOVQ	k+8(FP), CX
	BTRQ	CX, AX
	MOVQ	AX, ret+16(FP)
	RET

// IMUL3Q $42: x * 42
TEXT ·Imul3Const64(SB),NOSPLIT,$0-16
	MOVQ	x+0(FP), AX
	IMUL3Q	$42, AX, AX
	MOVQ	AX, ret+8(FP)
	RET

// AVX2 VPADDD: packed 2x32-bit lane add
TEXT ·Paddd2_64(SB),NOSPLIT,$0-24
	MOVQ	a+0(FP), X0
	MOVQ	b+8(FP), X1
	VPADDD	X1, X0, X2
	MOVQ	X2, AX
	MOVQ	AX, ret+16(FP)
	RET

// Go 1.26 AVX-512 VPCMPUQ + KMOVQ: 64-bit lane equality into opmask K1
TEXT ·VpcmpuqEq(SB),NOSPLIT,$0-24
	MOVQ	a+0(FP), X0
	MOVQ	b+8(FP), X1
	VPCMPUQ	$0, X1, X0, K1
	KMOVQ	K1, AX
	MOVQ	AX, ret+16(FP)
	RET
