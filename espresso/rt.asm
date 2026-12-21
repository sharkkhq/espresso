// espresso/rt.asm — Minimal Portable Dual-Arch Runtime Bridge (0 bytes on import)
// Provides:
//   - Indirect callback & SIMD dispatch trampolines (<=4 GP args, portable across all 6 ABIs)
//   - Zero-byte aliases to std/math/f64_bits.asm (IEEE-754 f64 math & std/math/float64.asm)
//     (contracts declare `abi.volatile, flags` so Hydro M3+ widens callers automatically)

module_version 1, 0, 0

import "std/math/f64_bits.asm" as f64b
import "std/atomic.asm" as atm

// hydro: function call1(fn_ptr: u64, a: u64): u64
// hydro: function call2(fn_ptr: u64, a: u64, b: u64): u64
// hydro: function call2_ret2(fn_ptr: u64, a: u64, b: u64): (u64, u64)
// hydro: function call3(fn_ptr: u64, a: u64, b: u64, c: u64): u64
// hydro: function call3_ret2(fn_ptr: u64, a: u64, b: u64, c: u64): (u64, u64)
// hydro: function call_simd_scan2(fn_ptr: u64, ptr: *const u8, len: u64): u64
// hydro: function call_simd_find_byte(fn_ptr: u64, ptr: *const u8, len: u64, b0: u8): (u64, bool)
// hydro: function call_simd_find_byte2(fn_ptr: u64, ptr: *const u8, len: u64, packed_b01: u32): (u64, bool)
// hydro: function call_simd_find_mem(fn_ptr: u64, hay: *const u8, hay_len: u64, nd: *const u8): (u64, bool)
// hydro: function call_simd_copy(fn_ptr: u64, dst: *u8, src: *const u8, len: u64): *u8
// hydro: function call_simd_eq(fn_ptr: u64, a: *const u8, b: *const u8, len: u64): bool
// hydro: function f64_add(a: u64, b: u64): u64
// hydro: function f64_sub(a: u64, b: u64): u64
// hydro: function f64_mul(a: u64, b: u64): u64
// hydro: function f64_div(a: u64, b: u64): u64
// hydro: function f64_sqrt(a: u64): u64
// hydro: function f64_from_i64(a: i64): u64
// hydro: function f64_to_i64(a: u64): i64
// hydro: function f64_from_u64(a: u64): u64
// hydro: function f64_to_u64(a: u64): u64
// hydro: function f64_to_f32_bits(a: u64): u32
// hydro: function f64_from_f32_bits(a: u32): u64
// hydro: function f64_cmp_lt(a: u64, b: u64): bool
// hydro: function f64_cmp_le(a: u64, b: u64): bool
// hydro: function f64_cmp_gt(a: u64, b: u64): bool
// hydro: function f64_cmp_ge(a: u64, b: u64): bool
// hydro: function f64_cmp_eq(a: u64, b: u64): bool
// hydro: function f64_floor(a: u64): u64
// hydro: function f64_ceil(a: u64): u64
// hydro: function f64_trunc(a: u64): u64
// hydro: function f64_fmod(a: u64, b: u64): u64
// hydro: function f64_sin(a: u64): u64
// hydro: function f64_cos(a: u64): u64
// hydro: function f64_tan(a: u64): u64
// hydro: function f64_asin(a: u64): u64
// hydro: function f64_acos(a: u64): u64
// hydro: function f64_atan(a: u64): u64
// hydro: function f64_atan2(y: u64, x: u64): u64
// hydro: function f64_exp(a: u64): u64
// hydro: function f64_exp2(a: u64): u64
// hydro: function f64_log(a: u64): u64
// hydro: function f64_log2(a: u64): u64
// hydro: function f64_pow(x: u64, y: u64): u64
// hydro: function f64_tanh(a: u64): u64
// hydro: function f64_cbrt(a: u64): u64
// hydro: function f64_hypot(x: u64, y: u64): u64
// hydro: function atomic_load_u8(ptr: *u8): u64
// hydro: function atomic_load_u16(ptr: *u8): u64
// hydro: function atomic_load_u32(ptr: *u8): u64
// hydro: function atomic_load_u64(ptr: *u8): u64
// hydro: function atomic_store_u8(ptr: *u8, val: u64)
// hydro: function atomic_store_u16(ptr: *u8, val: u64)
// hydro: function atomic_store_u32(ptr: *u8, val: u64)
// hydro: function atomic_store_u64(ptr: *u8, val: u64)
// hydro: function atomic_xchg_u8(ptr: *u8, val: u64): u64
// hydro: function atomic_xchg_u16(ptr: *u8, val: u64): u64
// hydro: function atomic_xchg_u32(ptr: *u8, val: u64): u64
// hydro: function atomic_xchg_u64(ptr: *u8, val: u64): u64
// hydro: function atomic_cas_u8(ptr: *u8, expected: u64, desired: u64): u64
// hydro: function atomic_cas_u16(ptr: *u8, expected: u64, desired: u64): u64
// hydro: function atomic_cas_u32(ptr: *u8, expected: u64, desired: u64): u64
// hydro: function atomic_cas_u64(ptr: *u8, expected: u64, desired: u64): u64
// hydro: function atomic_add_u8(ptr: *u8, delta: u64): u64
// hydro: function atomic_add_u16(ptr: *u8, delta: u64): u64
// hydro: function atomic_add_u32(ptr: *u8, delta: u64): u64
// hydro: function atomic_add_u64(ptr: *u8, delta: u64): u64
// hydro: function atomic_rmw_u8(ptr: *u8, val: u64, op: u64): u64
// hydro: function atomic_rmw_u16(ptr: *u8, val: u64, op: u64): u64
// hydro: function atomic_rmw_u32(ptr: *u8, val: u64, op: u64): u64
// hydro: function atomic_rmw_u64(ptr: *u8, val: u64, op: u64): u64
// hydro: function atomic_pause()

contract _cb1
	callback
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end

contract _cb2
	callback
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end

contract _cb2_ret2
	callback
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0, abi.ret1
	clobbers  abi.volatile, flags
	stack_net 0
end

contract _cb3
	callback
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end

contract _cb3_ret2
	callback
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0, abi.ret1
	clobbers  abi.volatile, flags
	stack_net 0
end

contract _cb4_ret2
	callback
	inputs    abi.arg0, abi.arg1, abi.arg2, abi.arg3
	outputs   abi.ret0, abi.ret1
	clobbers  abi.volatile, flags
	stack_net 0
end

contract call1
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end
contract call2
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end
contract call2_ret2
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0, abi.ret1
	clobbers  abi.volatile, flags
	stack_net 0
end
contract call3
	inputs    abi.arg0, abi.arg1, abi.arg2, abi.arg3
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end
contract call3_ret2
	inputs    abi.arg0, abi.arg1, abi.arg2, abi.arg3
	outputs   abi.ret0, abi.ret1
	clobbers  abi.volatile, flags
	stack_net 0
end
contract call_simd_scan2
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end
contract call_simd_find_byte
	inputs    abi.arg0, abi.arg1, abi.arg2, abi.arg3
	outputs   abi.ret0, abi.ret1
	clobbers  abi.volatile, flags
	stack_net 0
end
contract call_simd_find_byte2
	inputs    abi.arg0, abi.arg1, abi.arg2, abi.arg3
	outputs   abi.ret0, abi.ret1
	clobbers  abi.volatile, flags
	stack_net 0
end
contract call_simd_find_mem
	inputs    abi.arg0, abi.arg1, abi.arg2, abi.arg3
	outputs   abi.ret0, abi.ret1
	clobbers  abi.volatile, flags
	stack_net 0
end
contract call_simd_copy
	inputs    abi.arg0, abi.arg1, abi.arg2, abi.arg3
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end
contract call_simd_eq
	inputs    abi.arg0, abi.arg1, abi.arg2, abi.arg3
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end


// Zero-byte aliases to Sapphire std/math/f64_bits.asm (Layer 1 portable GP-bit f64 math)
alias f64_add          = f64b.add
alias f64_sub          = f64b.sub
alias f64_mul          = f64b.mul
alias f64_div          = f64b.div
alias f64_sqrt         = f64b.sqrt
alias f64_from_i64     = f64b.from_i64
alias f64_to_i64       = f64b.to_i64
alias f64_from_u64     = f64b.from_u64
alias f64_to_u64       = f64b.to_u64
alias f64_to_f32_bits  = f64b.to_f32
alias f64_from_f32_bits = f64b.from_f32
alias f64_cmp_lt       = f64b.cmp_lt
alias f64_cmp_le       = f64b.cmp_le
alias f64_cmp_gt       = f64b.cmp_gt
alias f64_cmp_ge       = f64b.cmp_ge
alias f64_cmp_eq       = f64b.cmp_eq
alias f64_floor        = f64b.floor
alias f64_ceil         = f64b.ceil
alias f64_trunc        = f64b.trunc
alias f64_fmod         = f64b.fmod
alias f64_sin          = f64b.sin
alias f64_cos          = f64b.cos
alias f64_tan          = f64b.tan
alias f64_asin         = f64b.asin
alias f64_acos         = f64b.acos
alias f64_atan         = f64b.atan
alias f64_atan2        = f64b.atan2
alias f64_exp          = f64b.exp
alias f64_exp2         = f64b.exp2
alias f64_log          = f64b.log
alias f64_log2         = f64b.log2
alias f64_pow          = f64b.pow
alias f64_tanh         = f64b.tanh
alias f64_cbrt         = f64b.cbrt
alias f64_hypot        = f64b.hypot

// Zero-byte aliases to Sapphire std/atomic.asm (Layer 1 6-ABI seq-cst atomics)
alias atomic_load_u8   = atm.load_seq_cst_u8
alias atomic_load_u16  = atm.load_seq_cst_u16
alias atomic_load_u32  = atm.load_seq_cst_u32
alias atomic_load_u64  = atm.load_seq_cst_u64
alias atomic_store_u8  = atm.store_seq_cst_u8
alias atomic_store_u16 = atm.store_seq_cst_u16
alias atomic_store_u32 = atm.store_seq_cst_u32
alias atomic_store_u64 = atm.store_seq_cst_u64
alias atomic_xchg_u8   = atm.exchange_u8
alias atomic_xchg_u16  = atm.exchange_u16
alias atomic_xchg_u32  = atm.exchange_u32
alias atomic_xchg_u64  = atm.exchange_u64
alias atomic_cas_u8    = atm.compare_exchange_u8
alias atomic_cas_u16   = atm.compare_exchange_u16
alias atomic_cas_u32   = atm.compare_exchange_u32
alias atomic_cas_u64   = atm.compare_exchange_u64
alias atomic_add_u8    = atm.fetch_add_u8
alias atomic_add_u16   = atm.fetch_add_u16
alias atomic_add_u32   = atm.fetch_add_u32
alias atomic_add_u64   = atm.fetch_add_u64
alias atomic_pause     = atm.spin_hint

contract atomic_rmw_u8
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end
contract atomic_rmw_u16
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end
contract atomic_rmw_u32
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end
contract atomic_rmw_u64
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end

region text, align=16

align 4
call1:
	do
		let fn @ abi.t0, a0 @ abi.arg0, a1 @ abi.arg1, r0 @ abi.ret0
		if a0 == 0 then
			r0 = 0
			ret
		end
		frame save abi.lr, align 16
			fn := a0
			a0 := a1
			invoke_ind @fn // advise:contract _cb1
		end
		ret
	end

align 4
call2:
	do
		let fn @ abi.t0, a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, r0 @ abi.ret0
		if a0 == 0 then
			r0 = 0
			ret
		end
		frame save abi.lr, align 16
			fn := a0
			a0 := a1
			a1 := a2
			invoke_ind @fn // advise:contract _cb2
		end
		ret
	end

align 4
call2_ret2:
	do
		let fn @ abi.t0, a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, r0 @ abi.ret0, r1 @ abi.ret1
		if a0 == 0 then
			r0 = 0
			r1 = 0
			ret
		end
		frame save abi.lr, align 16
			fn := a0
			a0 := a1
			a1 := a2
			invoke_ind @fn // advise:contract _cb2_ret2
		end
		ret
	end

align 4
call3:
	do
		let fn @ abi.t0, a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, r0 @ abi.ret0
		if a0 == 0 then
			r0 = 0
			ret
		end
		frame save abi.lr, align 16
			fn := a0
			a0 := a1
			a1 := a2
			a2 := a3
			invoke_ind @fn // advise:contract _cb3
		end
		ret
	end

align 4
call3_ret2:
	do
		let fn @ abi.t0, a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, r0 @ abi.ret0, r1 @ abi.ret1
		if a0 == 0 then
			r0 = 0
			r1 = 0
			ret
		end
		frame save abi.lr, align 16
			fn := a0
			a0 := a1
			a1 := a2
			a2 := a3
			invoke_ind @fn // advise:contract _cb3_ret2
		end
		ret
	end

// Zero-XMM-save SIMD scanner & memory dispatch trampolines
align 4
call_simd_scan2:
	do
		let fn @ abi.t0, a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, r0 @ abi.ret0
		if a0 == 0 then
			r0 = 0
			ret
		end
		frame save abi.lr, align 16
			fn := a0
			a0 := a1
			a1 := a2
			invoke_ind @fn // advise:contract _cb2
		end
		ret
	end

align 4
call_simd_find_byte:
	do
		let fn @ abi.t0, a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3
		let r0 @ abi.ret0, r1 @ abi.ret1
		if a0 == 0 then
			r0 = 0
			r1 = 0
			ret
		end
		frame save abi.lr, align 16
			fn := a0
			a0 := a1
			a1 := a2
			a2 := a3
			invoke_ind @fn // advise:contract _cb3_ret2
		end
		ret
	end

align 4
call_simd_find_byte2:
	do
		let fn @ abi.t0, pk @ abi.t1, a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3
		let r0 @ abi.ret0, r1 @ abi.ret1
		if a0 == 0 then
			r0 = 0
			r1 = 0
			ret
		end
		frame save abi.lr, align 16
			fn := a0
			pk := a3
			a0 := a1
			a1 := a2
			a2 := pk
			a2 &= 255
			a3 := pk
			a3 >>= 8
			a3 &= 255
			invoke_ind @fn // advise:contract _cb4_ret2
		end
		ret
	end

align 4
call_simd_find_mem:
	do
		let fn @ abi.t0, a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3
		let r0 @ abi.ret0, r1 @ abi.ret1
		if a0 == 0 then
			r0 = 0
			r1 = 0
			ret
		end
		frame save abi.lr, align 16
			fn := a0
			a0 := a1
			a1 := a2
			a2 := a3
			invoke_ind @fn // advise:contract _cb3_ret2
		end
		ret
	end

align 4
call_simd_copy:
	do
		let fn @ abi.t0, a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, r0 @ abi.ret0
		if a0 == 0 then
			r0 := a1
			ret
		end
		frame save abi.lr, align 16
			fn := a0
			a0 := a1
			a1 := a2
			a2 := a3
			invoke_ind @fn // advise:contract _cb3
		end
		ret
	end

align 4
call_simd_eq:
	do
		let fn @ abi.t0, a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, r0 @ abi.ret0
		if a0 == 0 then
			r0 = 0
			ret
		end
		frame save abi.lr, align 16
			fn := a0
			a0 := a1
			a1 := a2
			a2 := a3
			invoke_ind @fn // advise:contract _cb3
		end
		ret
	end

// ---- Portable Atomic RMW Dispatchers -> std/atomic.asm ----
// op: 0=sub, 1=and, 2=or, 3=xor

align 4
atomic_rmw_u8:
	do
		let op @ abi.arg2
		if op == 0 then
			tail_invoke atm.fetch_sub_u8
		elseif op == 1 then
			tail_invoke atm.fetch_and_u8
		elseif op == 2 then
			tail_invoke atm.fetch_or_u8
		end
		tail_invoke atm.fetch_xor_u8
	end

align 4
atomic_rmw_u16:
	do
		let op @ abi.arg2
		if op == 0 then
			tail_invoke atm.fetch_sub_u16
		elseif op == 1 then
			tail_invoke atm.fetch_and_u16
		elseif op == 2 then
			tail_invoke atm.fetch_or_u16
		end
		tail_invoke atm.fetch_xor_u16
	end

align 4
atomic_rmw_u32:
	do
		let op @ abi.arg2
		if op == 0 then
			tail_invoke atm.fetch_sub_u32
		elseif op == 1 then
			tail_invoke atm.fetch_and_u32
		elseif op == 2 then
			tail_invoke atm.fetch_or_u32
		end
		tail_invoke atm.fetch_xor_u32
	end

align 4
atomic_rmw_u64:
	do
		let op @ abi.arg2
		if op == 0 then
			tail_invoke atm.fetch_sub_u64
		elseif op == 1 then
			tail_invoke atm.fetch_and_u64
		elseif op == 2 then
			tail_invoke atm.fetch_or_u64
		end
		tail_invoke atm.fetch_xor_u64
	end

emit atm.text
emit f64b.text

end
