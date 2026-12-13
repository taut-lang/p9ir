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

// BMI1 ANDNQ: `ANDNQ rm, vvvv, dst` => `(~vvvv) & rm` = `(~a) & b` (proved == ARM64 BIC == RV64 Zbb ANDN == Wasm!)
TEXT ·Andn64(SB),NOSPLIT,$0-24
	MOVQ	a+0(FP), AX
	MOVQ	b+8(FP), CX
	ANDNQ	CX, AX, AX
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

// =========================================================================
// M2.3 AMD64 Raw BYTE/VEX/EVEX Decoder, BMI1/BMI2, BTCQ, SHLL Pair & AVX-512
// =========================================================================

// Raw x86 BYTE sequence (`48 0F C8` = `BSWAPQ AX`) decoded to portable KIR!
TEXT ·RawWordRev64(SB),NOSPLIT,$0-16
	MOVQ	x+0(FP), AX
	BYTE	$0x48
	BYTE	$0x0f
	BYTE	$0xc8
	MOVQ	AX, ret+8(FP)
	RET

// Raw x86 BYTE sequence (`F3 48 0F BD C0` = `LZCNTQ AX, AX`) -> proved == ARM64 raw WORD CLZ!
TEXT ·RawWordClz64(SB),NOSPLIT,$0-16
	MOVQ	x+0(FP), AX
	BYTE	$0xf3
	BYTE	$0x48
	BYTE	$0x0f
	BYTE	$0xbd
	BYTE	$0xc0
	MOVQ	AX, ret+8(FP)
	RET

// Raw x86 VEX3 BYTE sequence (`C4 E2 F8 F2 C1` = `ANDNQ AX, CX, AX`)
TEXT ·RawByteAndn64(SB),NOSPLIT,$0-24
	MOVQ	a+0(FP), AX
	MOVQ	b+8(FP), CX
	BYTE	$0xc4
	BYTE	$0xe2
	BYTE	$0xf8
	BYTE	$0xf2
	BYTE	$0xc1
	MOVQ	AX, ret+16(FP)
	RET

// Raw x86 VEX3 BYTE sequence (`C4 E3 FB F0 C0 13` = `RORXQ $19, AX, AX`)
TEXT ·RawByteRorx19(SB),NOSPLIT,$0-16
	MOVQ	x+0(FP), AX
	BYTE	$0xc4
	BYTE	$0xe3
	BYTE	$0xfb
	BYTE	$0xf0
	BYTE	$0xc0
	BYTE	$0x13
	MOVQ	AX, ret+8(FP)
	RET

// Raw x86 EVEX BYTE sequence (`62 F3 F5 08 25 C2 96` = `VPTERNLOGQ $0x96, X2, X1, X0`) -> proved == ARM64 raw WORD VEOR3!
TEXT ·RawWordXor3_64(SB),NOSPLIT,$0-32
	MOVQ	a+0(FP), X0
	MOVQ	b+8(FP), X1
	MOVQ	c+16(FP), X2
	BYTE	$0x62
	BYTE	$0xf3
	BYTE	$0xf5
	BYTE	$0x08
	BYTE	$0x25
	BYTE	$0xc2
	BYTE	$0x96
	MOVQ	X0, AX
	MOVQ	AX, ret+24(FP)
	RET

// BMI1 `BLSIQ`: x & -x
TEXT ·BmiBlsi64(SB),NOSPLIT,$0-16
	MOVQ	x+0(FP), AX
	BLSIQ	AX, AX
	MOVQ	AX, ret+8(FP)
	RET

// BMI1 `BLSRQ`: x & (x - 1)
TEXT ·BmiBlsr64(SB),NOSPLIT,$0-16
	MOVQ	x+0(FP), AX
	BLSRQ	AX, AX
	MOVQ	AX, ret+8(FP)
	RET

// BMI1 `BLSMSKQ`: x ^ (x - 1)
TEXT ·BmiBlsmsk64(SB),NOSPLIT,$0-16
	MOVQ	x+0(FP), AX
	BLSMSKQ	AX, AX
	MOVQ	AX, ret+8(FP)
	RET

// BMI2 `BZHIQ`: zero high bits >= (k & 255)
TEXT ·BmiBzhi64(SB),NOSPLIT,$0-24
	MOVQ	x+0(FP), AX
	MOVQ	k+8(FP), CX
	BZHIQ	CX, AX, AX
	MOVQ	AX, ret+16(FP)
	RET

// BMI1 `BEXTRQ`: extract bitfield
TEXT ·BmiBextr64(SB),NOSPLIT,$0-24
	MOVQ	x+0(FP), AX
	MOVQ	ctrl+8(FP), CX
	BEXTRQ	CX, AX, AX
	MOVQ	AX, ret+16(FP)
	RET

// `BTCQ`: toggle bit k & 63
TEXT ·BitComp64(SB),NOSPLIT,$0-24
	MOVQ	x+0(FP), AX
	MOVQ	k+8(FP), CX
	BTCQ	CX, AX
	MOVQ	AX, ret+16(FP)
	RET

// Plan 9 legacy colon pair `SHLL CX, R11:AX`
TEXT ·ShllPair32(SB),NOSPLIT,$0-32
	MOVQ	src+0(FP), AX
	MOVQ	dst+8(FP), R11
	MOVQ	cnt+16(FP), CX
	SHLL	CX, R11:AX
	MOVQ	R11, ret+24(FP)
	RET

// AVX-512 opmask `KANDNQ`: (~a) & b
TEXT ·Avx512Kandnot(SB),NOSPLIT,$0-24
	MOVQ	a+0(FP), AX
	MOVQ	b+8(FP), CX
	KMOVQ	AX, K1
	KMOVQ	CX, K2
	KANDNQ	K2, K1, K3
	KMOVQ	K3, AX
	MOVQ	AX, ret+16(FP)
	RET

// AVX-512 `VPROLQ $11`: lane-wise 64-bit rotate left by 11
TEXT ·Avx512Vprolq(SB),NOSPLIT,$0-16
	MOVQ	x+0(FP), X0
	VPROLQ	$11, X0, X1
	MOVQ	X1, AX
	MOVQ	AX, ret+8(FP)
	RET

// AVX-512 `VPOPCNTQ` (proved == Wasm `I64Popcnt`!)
TEXT ·Avx512Vpopcntq(SB),NOSPLIT,$0-16
	MOVQ	x+0(FP), X0
	VPOPCNTQ	X0, X1
	MOVQ	X1, AX
	MOVQ	AX, ret+8(FP)
	RET

// SSE2 `PSLLQ $65` saturates to 0 (Z3 cross-impl regression)
TEXT ·PsllqSat65(SB),NOSPLIT,$0-16
	MOVQ	x+0(FP), X0
	PSLLQ	$65, X0
	MOVQ	X0, AX
	MOVQ	AX, ret+8(FP)
	RET

// SSE2 `PSRAL $65` saturates each 32-bit lane to sign bit (Z3 cross-impl regression)
TEXT ·PsralSat65(SB),NOSPLIT,$0-16
	MOVQ	x+0(FP), X0
	PSRAL	$65, X0
	MOVQ	X0, AX
	MOVQ	AX, ret+8(FP)
	RET

// x86 `STC; RCLQ $3, AX` arbitrary-count 65-bit rotate through CF (Z3 cross-impl regression)
TEXT ·RclqCount3(SB),NOSPLIT,$0-16
	MOVQ	x+0(FP), AX
	STC
	RCLQ	$3, AX
	MOVQ	AX, ret+8(FP)
	RET

// SSE2 `PSHUFHW $0xb1` high-quadword 16-bit shuffle preserving low 64 bits
TEXT ·PshufhwB1(SB),NOSPLIT,$0-24
	MOVQ	a+0(FP), AX
	MOVQ	b+8(FP), CX
	MOVQ	AX, X0
	PINSRQ	$1, CX, X0
	PSHUFHW	$0xb1, X0, X0
	PEXTRQ	$0, X0, AX
	PEXTRQ	$1, X0, CX
	XORQ	CX, AX
	MOVQ	AX, ret+16(FP)
	RET

// AVX-512 `KMOVW` + `KNOTW` 16-bit opmask zero-extension
TEXT ·Avx512Knotw(SB),NOSPLIT,$0-16
	MOVQ	a+0(FP), AX
	KMOVW	AX, K1
	KNOTW	K1, K2
	KMOVW	K2, AX
	MOVQ	AX, ret+8(FP)
	RET

// SSE2 `PSRLL $5, X0` logical RIGHT shift of two 32-bit lanes (Layer-2 regression: must NOT shift left!)
TEXT ·PsrllRight5(SB),NOSPLIT,$0-16
	MOVQ	x+0(FP), X0
	PSRLL	$5, X0
	MOVQ	X0, AX
	MOVQ	AX, ret+8(FP)
	RET

// AVX2 `VPSRLQ $7, X0, X0` logical right shift of 64-bit lane
TEXT ·VpsrlqRight7(SB),NOSPLIT,$0-16
	MOVQ	x+0(FP), X0
	VPSRLQ	$7, X0, X0
	MOVQ	X0, AX
	MOVQ	AX, ret+8(FP)
	RET

// AMD64 SSE2 `MAXSD src, dst` (`dst > src ? dst : src`; returns src on NaN or +/-0.0)
TEXT ·Amd64MaxsdBits(SB),NOSPLIT,$0-24
	MOVQ	a+0(FP), AX
	MOVQ	b+8(FP), BX
	MOVQ	AX, X0
	MOVQ	BX, X1
	MAXSD	X1, X0
	MOVQ	X0, AX
	MOVQ	AX, ret+16(FP)
	RET

// AMD64 SSE2 `MINSD src, dst` (`dst < src ? dst : src`; returns src on NaN or +/-0.0)
TEXT ·Amd64MinsdBits(SB),NOSPLIT,$0-24
	MOVQ	a+0(FP), AX
	MOVQ	b+8(FP), BX
	MOVQ	AX, X0
	MOVQ	BX, X1
	MINSD	X1, X0
	MOVQ	X0, AX
	MOVQ	AX, ret+16(FP)
	RET

// AMD64 SSE2 `UCOMISD src, dst` (`bit0=CF, bit1=ZF`; compares dst vs src; unordered => CF=ZF=1 => 3)
TEXT ·Amd64UcomisdFlags(SB),NOSPLIT,$0-24
	MOVQ	a+0(FP), AX
	MOVQ	b+8(FP), BX
	MOVQ	AX, X0
	MOVQ	BX, X1
	UCOMISD	X1, X0
	SETCS	R8
	MOVBQZX	R8, R8
	SETEQ	R9
	MOVBQZX	R9, R9
	SHLQ	$1, R9
	ORQ	R9, R8
	MOVQ	R8, ret+16(FP)
	RET
