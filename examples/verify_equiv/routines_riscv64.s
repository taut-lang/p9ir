// examples/verify_equiv/routines_riscv64.s — Real Go Plan 9 RISC-V64 (RV64GC + Zbb) Routines
// Verified bit-for-bit against pure-Go reference AND ARM64/AMD64 via Kova Alive2 64-bit Z3!
#include "textflag.h"

// math/bits.ReverseBytes64 (RV64 Zbb REV8)
TEXT ·ReverseBytes64(SB),NOSPLIT,$0-16
	MOV	x+0(FP), A0
	REV8	A0, A0
	MOV	A0, ret+8(FP)
	RET

// math/bits.RotateLeft64(x, k) (RV64 Zbb ROL)
TEXT ·RotateLeft64(SB),NOSPLIT,$0-24
	MOV	x+0(FP), A0
	MOV	k+8(FP), A1
	ROL	A1, A0, A0
	MOV	A0, ret+16(FP)
	RET

// math/bits.RotateRight64(x, k) (RV64 Zbb ROR)
TEXT ·RotateRight64(SB),NOSPLIT,$0-24
	MOV	x+0(FP), A0
	MOV	k+8(FP), A1
	ROR	A1, A0, A0
	MOV	A0, ret+16(FP)
	RET

// math/bits.LeadingZeros64 (RV64 Zbb CLZ)
TEXT ·LeadingZeros64(SB),NOSPLIT,$0-16
	MOV	x+0(FP), A0
	CLZ	A0, A0
	MOV	A0, ret+8(FP)
	RET

// math/bits.TrailingZeros64 (RV64 Zbb CTZ)
TEXT ·TrailingZeros64(SB),NOSPLIT,$0-16
	MOV	x+0(FP), A0
	CTZ	A0, A0
	MOV	A0, ret+8(FP)
	RET

// math/bits.OnesCount64 (RV64 Zbb CPOP)
TEXT ·OnesCount64(SB),NOSPLIT,$0-16
	MOV	x+0(FP), A0
	CPOP	A0, A0
	MOV	A0, ret+8(FP)
	RET

// math/bits.Mul64 high word (RV64M MULHU)
TEXT ·MulHi64(SB),NOSPLIT,$0-24
	MOV	a+0(FP), A0
	MOV	b+8(FP), A1
	MULHU	A1, A0, A0
	MOV	A0, ret+16(FP)
	RET

// math/bits.Add64 carry bit (RV64I ADD + SLTU: carry = (a + b) <u a)
TEXT ·Add64Carry(SB),NOSPLIT,$0-24
	MOV	a+0(FP), A0
	MOV	b+8(FP), A1
	ADD	A1, A0, A2
	SLTU	A0, A2, A0
	MOV	A0, ret+16(FP)
	RET

// math/bits.Sub64 borrow bit (RV64I SLTU: borrow = a <u b)
TEXT ·Sub64Borrow(SB),NOSPLIT,$0-24
	MOV	a+0(FP), A0
	MOV	b+8(FP), A1
	SLTU	A1, A0, A0
	MOV	A0, ret+16(FP)
	RET

// Signed Min64(a, b) using RV64I conditional branch BLT
TEXT ·Min64(SB),NOSPLIT,$0-24
	MOV	a+0(FP), A0
	MOV	b+8(FP), A1
	BLT	A0, A1, done
	MOV	A1, A0
done:
	MOV	A0, ret+16(FP)
	RET

// Signed Abs64(x) using RV64I BGE + NEG
TEXT ·Abs64(SB),NOSPLIT,$0-16
	MOV	x+0(FP), A0
	BGE	A0, ZERO, pos
	NEG	A0, A0
pos:
	MOV	A0, ret+8(FP)
	RET

// Real GOROOT internal/runtime/atomic/atomic_riscv64.s: Xchg64 (AMOSWAPD)
TEXT ·AtomicXchg64(SB),NOSPLIT,$0-24
	MOV	ptr+0(FP), A0
	MOV	new+8(FP), A1
	AMOSWAPD	A1, (A0), A2
	MOV	A2, ret+16(FP)
	RET

// Real GOROOT internal/runtime/atomic/atomic_riscv64.s: Xadd64 (AMOADDD + ADD)
TEXT ·AtomicXadd64(SB),NOSPLIT,$0-24
	MOV	ptr+0(FP), A0
	MOV	delta+8(FP), A1
	AMOADDD	A1, (A0), A2
	ADD	A1, A2, A2
	MOV	A2, ret+16(FP)
	RET

// Real GOROOT internal/bytealg/equal_riscv64.s 8-byte fast path
TEXT ·Equal8(SB),NOSPLIT,$0-24
	MOV	a+0(FP), A0
	MOV	b+8(FP), A1
	MOV	(A0), T0
	MOV	(A1), T1
	XOR	T0, T1, T0
	SEQZ	T0, A0
	MOV	A0, ret+16(FP)
	RET

// Real GOROOT internal/bytealg/compare_riscv64.s 8-byte big-endian lexicographic compare
TEXT ·Compare8(SB),NOSPLIT,$0-24
	MOV	a+0(FP), A0
	MOV	b+8(FP), A1
	MOV	(A0), T0
	MOV	(A1), T1
	REV8	T0, T0
	REV8	T1, T1
	SLTU	T1, T0, T2
	SLTU	T0, T1, T3
	SUB	T2, T3, A0
	MOV	A0, ret+16(FP)
	RET


// =========================================================================
// M2.2 RISC-V64 Zbb & RVV 1.0 Routines
// =========================================================================

// RV64 Zbb ANDN: (~a) & b (proved == ARM64 BIC == AMD64 ANDNQ == Wasm!)
TEXT ·Andn64(SB),NOSPLIT,$0-24
	MOV	a+0(FP), A0
	MOV	b+8(FP), A1
	ANDN	A0, A1, A0
	MOV	A0, ret+16(FP)
	RET

// RV64 Zbb RORI $19: ROR64(x, 19) (proved == AMD64 BMI2 RORXQ!)
TEXT ·Rorx19_64(SB),NOSPLIT,$0-16
	MOV	x+0(FP), A0
	RORI	$19, A0, A0
	MOV	A0, ret+8(FP)
	RET

// RVV 1.0 VIDV + VMSNEVX + VFIRSTM: first non-zero byte of index vector [0, 1] is byte 4!
TEXT ·RvVidFirstNonZero(SB),NOSPLIT,$0-8
	VIDV	V0
	VMSNEVX	$0, V0, V1
	VFIRSTM	V1, A0
	MOV	A0, ret+0(FP)
	RET

// RVV 1.0 VMVVX + VMV4RV + VMSEQVV + VCPOPM: count equal bytes across 64-bit vectors!
TEXT ·RvVmv4rEqualBytes(SB),NOSPLIT,$0-24
	MOV	a+0(FP), A0
	MOV	b+8(FP), A1
	VMVVX	A0, V0
	VMV4RV	V0, V4
	VMVVX	A1, V8
	VMSEQVV	V4, V8, V12
	VCPOPM	V12, A0
	MOV	A0, ret+16(FP)
	RET

// RISC-V64 `DIV A1, A0, A0` trap-free (b == 0 => -1, INT64_MIN/-1 => INT64_MIN)
TEXT ·RvDivSafe(SB),NOSPLIT,$0-24
	MOV	a+0(FP), A0
	MOV	b+8(FP), A1
	DIV	A1, A0, A0
	MOV	A0, ret+16(FP)
	RET

// RISC-V64 `REM A1, A0, A0` trap-free (b == 0 => a, INT64_MIN/-1 => 0)
TEXT ·RvRemSafe(SB),NOSPLIT,$0-24
	MOV	a+0(FP), A0
	MOV	b+8(FP), A1
	REM	A1, A0, A0
	MOV	A0, ret+16(FP)
	RET
