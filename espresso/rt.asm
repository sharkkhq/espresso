// espresso/rt.asm — Minimal Portable Dual-Arch Runtime Bridge (0 bytes on import)
// Provides:
//   - Indirect callback & SIMD dispatch trampolines (<=4 GP args, portable across all 6 ABIs)
//   - Zero-frame IEEE-754 f64 arithmetic, conversions, comparisons, and std/math_f64.asm bridges
//     (contracts declare `abi.volatile, flags` so Hydro M3+ widens callers automatically)

module_version 1, 0, 0

import "std/math/float64.asm" as mf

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

if_arch x86
	contract _mf1_cb
		callback
		inputs    xmm0
		outputs   xmm0
		clobbers  rax, rcx, rdx, r8, r9, r10, r11, xmm0..xmm5, flags
		stack_net 0
	end
	contract _mf2_cb
		callback
		inputs    xmm0, xmm1
		outputs   xmm0
		clobbers  rax, rcx, rdx, r8, r9, r10, r11, xmm0..xmm5, flags
		stack_net 0
	end
elseif_arch aarch64
	contract _mf1_cb
		callback
		inputs    d0
		outputs   d0
		clobbers  x0..x3, x9..x11, v0..v6, flags
		stack_net 0
	end
	contract _mf2_cb
		callback
		inputs    d0, d1
		outputs   d0
		clobbers  x0..x3, x9..x11, v0..v6, flags
		stack_net 0
	end
end

contract _mf_call1
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end

contract _mf_call2
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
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

contract f64_add
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_max 0
	stack_net 0
end
contract f64_sub
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_max 0
	stack_net 0
end
contract f64_mul
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_max 0
	stack_net 0
end
contract f64_div
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_max 0
	stack_net 0
end
contract f64_sqrt
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_max 0
	stack_net 0
end
contract f64_from_i64
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_max 0
	stack_net 0
end
contract f64_to_i64
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_max 0
	stack_net 0
end
contract f64_from_u64
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_max 0
	stack_net 0
end
contract f64_to_u64
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_max 0
	stack_net 0
end
contract f64_to_f32_bits
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_max 0
	stack_net 0
end
contract f64_from_f32_bits
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_max 0
	stack_net 0
end
contract f64_cmp_lt
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_max 0
	stack_net 0
end
contract f64_cmp_le
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_max 0
	stack_net 0
end
contract f64_cmp_gt
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_max 0
	stack_net 0
end
contract f64_cmp_ge
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_max 0
	stack_net 0
end
contract f64_cmp_eq
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_max 0
	stack_net 0
end

contract f64_floor
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end
contract f64_ceil
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end
contract f64_trunc
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end
contract f64_fmod
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end
contract f64_sin
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end
contract f64_cos
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end
contract f64_tan
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end
contract f64_asin
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end
contract f64_acos
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end
contract f64_atan
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end
contract f64_atan2
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end
contract f64_exp
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end
contract f64_exp2
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end
contract f64_log
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end
contract f64_log2
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end
contract f64_pow
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end
contract f64_tanh
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end
contract f64_cbrt
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end
contract f64_hypot
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end
contract atomic_load_u8
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end
contract atomic_load_u16
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end
contract atomic_load_u32
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end
contract atomic_load_u64
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end
contract atomic_store_u8
	inputs    abi.arg0, abi.arg1
	outputs   none
	clobbers  abi.volatile_gp, flags
	stack_net 0
end
contract atomic_store_u16
	inputs    abi.arg0, abi.arg1
	outputs   none
	clobbers  abi.volatile_gp, flags
	stack_net 0
end
contract atomic_store_u32
	inputs    abi.arg0, abi.arg1
	outputs   none
	clobbers  abi.volatile_gp, flags
	stack_net 0
end
contract atomic_store_u64
	inputs    abi.arg0, abi.arg1
	outputs   none
	clobbers  abi.volatile_gp, flags
	stack_net 0
end
contract atomic_xchg_u8
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end
contract atomic_xchg_u16
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end
contract atomic_xchg_u32
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end
contract atomic_xchg_u64
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end
contract atomic_cas_u8
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end
contract atomic_cas_u16
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end
contract atomic_cas_u32
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end
contract atomic_cas_u64
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end
contract atomic_add_u8
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end
contract atomic_add_u16
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end
contract atomic_add_u32
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end
contract atomic_add_u64
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end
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
contract atomic_pause
	inputs    none
	outputs   none
	clobbers  abi.volatile_gp, flags
	stack_net 0
end

region rodata, align=8
	emit mf.rodata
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

// ---- Zero-Frame IEEE-754 Basic Ops ----

align 4
f64_add:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, r0 @ abi.ret0
		if_arch x86
			movq xmm0, @a0
			movq xmm1, @a1
			addsd xmm0, xmm1
			movq @r0, xmm0
		elseif_arch aarch64
			fmov d0, @a0
			fmov d1, @a1
			fadd d0, d0, d1
			fmov @r0, d0
		end
		ret
	end

align 4
f64_sub:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, r0 @ abi.ret0
		if_arch x86
			movq xmm0, @a0
			movq xmm1, @a1
			subsd xmm0, xmm1
			movq @r0, xmm0
		elseif_arch aarch64
			fmov d0, @a0
			fmov d1, @a1
			fsub d0, d0, d1
			fmov @r0, d0
		end
		ret
	end

align 4
f64_mul:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, r0 @ abi.ret0
		if_arch x86
			movq xmm0, @a0
			movq xmm1, @a1
			mulsd xmm0, xmm1
			movq @r0, xmm0
		elseif_arch aarch64
			fmov d0, @a0
			fmov d1, @a1
			fmul d0, d0, d1
			fmov @r0, d0
		end
		ret
	end

align 4
f64_div:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, r0 @ abi.ret0
		if_arch x86
			movq xmm0, @a0
			movq xmm1, @a1
			divsd xmm0, xmm1
			movq @r0, xmm0
		elseif_arch aarch64
			fmov d0, @a0
			fmov d1, @a1
			fdiv d0, d0, d1
			fmov @r0, d0
		end
		ret
	end

align 4
f64_sqrt:
	do
		let a0 @ abi.arg0, r0 @ abi.ret0
		if_arch x86
			movq xmm0, @a0
			sqrtsd xmm0, xmm0
			movq @r0, xmm0
		elseif_arch aarch64
			fmov d0, @a0
			fsqrt d0, d0
			fmov @r0, d0
		end
		ret
	end

align 4
f64_from_i64:
	do
		let a0 @ abi.arg0, r0 @ abi.ret0
		if_arch x86
			cvtsi2sd xmm0, @a0
			movq @r0, xmm0
		elseif_arch aarch64
			scvtf d0, @a0
			fmov @r0, d0
		end
		ret
	end

align 4
f64_to_i64:
	do
		let a0 @ abi.arg0, r0 @ abi.ret0
		if_arch x86
			movq xmm0, @a0
			cvttsd2si @r0, xmm0
		elseif_arch aarch64
			fmov d0, @a0
			fcvtzs @r0, d0
		end
		ret
	end

align 4
f64_from_u64:
	do
		let a0 @ abi.arg0, r0 @ abi.ret0, t0 @ abi.t0, t1 @ abi.t1
		if_arch x86
			mov @t0, @a0
			test @t0, @t0
			js .u64_hi
			cvtsi2sd xmm0, @t0
			jmp .u64_done
		.u64_hi:
			mov @t1, @t0
			shr @t0, 1
			and @t1, 1
			or @t0, @t1
			cvtsi2sd xmm0, @t0
			addsd xmm0, xmm0
		.u64_done:
			movq @r0, xmm0
		elseif_arch aarch64
			ucvtf d0, @a0
			fmov @r0, d0
		end
		ret
	end

align 4
f64_to_u64:
	do
		let a0 @ abi.arg0, r0 @ abi.ret0, t0 @ abi.t0, t1 @ abi.t1
		if_arch x86
			movq xmm0, @a0
			mov @t1, 0x43E0000000000000
			movq xmm1, @t1
			ucomisd xmm0, xmm1
			jae .tu64_hi
			cvttsd2si @r0, xmm0
			ret
		.tu64_hi:
			subsd xmm0, xmm1
			cvttsd2si @r0, xmm0
			mov @t0, 1
			shl @t0, 63
			or @r0, @t0
		elseif_arch aarch64
			fmov d0, @a0
			fcvtzu @r0, d0
		end
		ret
	end

align 4
f64_to_f32_bits:
	do
		let a0 @ abi.arg0, r0 @ abi.ret0
		if_arch x86
			movq xmm0, @a0
			cvtsd2ss xmm0, xmm0
			movd @r0:32, xmm0
		elseif_arch aarch64
			fmov d0, @a0
			fcvt s0, d0
			fmov @r0:32, s0
		end
		ret
	end

align 4
f64_from_f32_bits:
	do
		let a0 @ abi.arg0, r0 @ abi.ret0
		if_arch x86
			movd xmm0, @a0:32
			cvtss2sd xmm0, xmm0
			movq @r0, xmm0
		elseif_arch aarch64
			fmov s0, @a0:32
			fcvt d0, s0
			fmov @r0, d0
		end
		ret
	end

align 4
f64_cmp_lt:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, r0 @ abi.ret0
		if_arch x86
			movq xmm0, @a0
			movq xmm1, @a1
			xor eax, eax
			ucomisd xmm1, xmm0
			seta al
		elseif_arch aarch64
			fmov d0, @a0
			fmov d1, @a1
			fcmp d0, d1
			cset @r0:32, mi
		end
		ret
	end

align 4
f64_cmp_le:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, r0 @ abi.ret0
		if_arch x86
			movq xmm0, @a0
			movq xmm1, @a1
			xor eax, eax
			ucomisd xmm1, xmm0
			setae al
		elseif_arch aarch64
			fmov d0, @a0
			fmov d1, @a1
			fcmp d0, d1
			cset @r0:32, ls
		end
		ret
	end

align 4
f64_cmp_gt:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, r0 @ abi.ret0
		if_arch x86
			movq xmm0, @a0
			movq xmm1, @a1
			xor eax, eax
			ucomisd xmm0, xmm1
			seta al
		elseif_arch aarch64
			fmov d0, @a0
			fmov d1, @a1
			fcmp d0, d1
			cset @r0:32, gt
		end
		ret
	end

align 4
f64_cmp_ge:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, r0 @ abi.ret0
		if_arch x86
			movq xmm0, @a0
			movq xmm1, @a1
			xor eax, eax
			ucomisd xmm0, xmm1
			setae al
		elseif_arch aarch64
			fmov d0, @a0
			fmov d1, @a1
			fcmp d0, d1
			cset @r0:32, ge
		end
		ret
	end

align 4
f64_cmp_eq:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, r0 @ abi.ret0
		if_arch x86
			movq xmm0, @a0
			movq xmm1, @a1
			ucomisd xmm0, xmm1
			sete r10b
			setnp r11b
			and r10b, r11b
			movzx eax, r10b
		elseif_arch aarch64
			fmov d0, @a0
			fmov d1, @a1
			fcmp d0, d1
			cset @r0:32, eq
		end
		ret
	end

// ---- Shared std/math_f64.asm Trampolines (Zero XMM/Q Save Overhead) ----
// _mf_call1(fn_addr, x_bits) -> res_bits
align 4
_mf_call1:
	do
		let fn @ abi.arg0, x @ abi.arg1, r0 @ abi.ret0
		if_arch x86
			sub rsp, 8
			movq xmm0, @x
			call @fn // advise:contract _mf1_cb
			movq @r0, xmm0
			add rsp, 8
		elseif_arch aarch64
			stp x29, x30, [sp, #-16]!
			fmov d0, @x
			blr @fn // advise:contract _mf1_cb
			fmov @r0, d0
			ldp x29, x30, [sp], #16
		end
		ret
	end

// _mf_call2(fn_addr, x_bits, y_bits) -> res_bits
align 4
_mf_call2:
	do
		let fn @ abi.arg0, x @ abi.arg1, y @ abi.arg2, r0 @ abi.ret0
		if_arch x86
			sub rsp, 8
			movq xmm0, @x
			movq xmm1, @y
			call @fn // advise:contract _mf2_cb
			movq @r0, xmm0
			add rsp, 8
		elseif_arch aarch64
			stp x29, x30, [sp, #-16]!
			fmov d0, @x
			fmov d1, @y
			blr @fn // advise:contract _mf2_cb
			fmov @r0, d0
			ldp x29, x30, [sp], #16
		end
		ret
	end

align 4
f64_floor:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1
		a1 := a0
		addr @a0, mf.floor_f64
		tail_invoke _mf_call1
	end

align 4
f64_ceil:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1
		a1 := a0
		addr @a0, mf.ceil_f64
		tail_invoke _mf_call1
	end

align 4
f64_trunc:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1
		a1 := a0
		addr @a0, mf.trunc_f64
		tail_invoke _mf_call1
	end

align 4
f64_fmod:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2
		a2 := a1
		a1 := a0
		addr @a0, mf.fmod_f64
		tail_invoke _mf_call2
	end

align 4
f64_sin:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1
		a1 := a0
		addr @a0, mf.sin_f64
		tail_invoke _mf_call1
	end

align 4
f64_cos:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1
		a1 := a0
		addr @a0, mf.cos_f64
		tail_invoke _mf_call1
	end

align 4
f64_tan:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1
		a1 := a0
		addr @a0, mf.tan_f64
		tail_invoke _mf_call1
	end

align 4
f64_asin:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1
		a1 := a0
		addr @a0, mf.asin_f64
		tail_invoke _mf_call1
	end

align 4
f64_acos:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1
		a1 := a0
		addr @a0, mf.acos_f64
		tail_invoke _mf_call1
	end

align 4
f64_atan:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1
		a1 := a0
		addr @a0, mf.atan_f64
		tail_invoke _mf_call1
	end

align 4
f64_atan2:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2
		a2 := a1
		a1 := a0
		addr @a0, mf.atan2_f64
		tail_invoke _mf_call2
	end

align 4
f64_exp:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1
		a1 := a0
		addr @a0, mf.exp_f64
		tail_invoke _mf_call1
	end

align 4
f64_exp2:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1
		a1 := a0
		addr @a0, mf.exp2_f64
		tail_invoke _mf_call1
	end

align 4
f64_log:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1
		a1 := a0
		addr @a0, mf.log_f64
		tail_invoke _mf_call1
	end

align 4
f64_log2:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1
		a1 := a0
		addr @a0, mf.log2_f64
		tail_invoke _mf_call1
	end

align 4
f64_pow:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2
		a2 := a1
		a1 := a0
		addr @a0, mf.pow_f64
		tail_invoke _mf_call2
	end

align 4
f64_tanh:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1
		a1 := a0
		addr @a0, mf.tanh_f64
		tail_invoke _mf_call1
	end

align 4
f64_cbrt:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1
		a1 := a0
		addr @a0, mf.cbrt_f64
		tail_invoke _mf_call1
	end

align 4
f64_hypot:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2
		a2 := a1
		a1 := a0
		addr @a0, mf.hypot_f64
		tail_invoke _mf_call2
	end

// ---- Dual-Arch Freestanding Seq-Cst Hardware Atomics ----

align 4
atomic_load_u8:
	do
		let p @ abi.arg0
		if_arch x86
			movzx eax, byte [@p]
		elseif_arch aarch64
			ldarb w0, [x0]
		end
		ret
	end

align 4
atomic_load_u16:
	do
		let p @ abi.arg0
		if_arch x86
			movzx eax, word [@p]
		elseif_arch aarch64
			ldarh w0, [x0]
		end
		ret
	end

align 4
atomic_load_u32:
	do
		let p @ abi.arg0
		if_arch x86
			mov eax, dword [@p]
		elseif_arch aarch64
			ldar w0, [x0]
		end
		ret
	end

align 4
atomic_load_u64:
	do
		let p @ abi.arg0
		if_arch x86
			mov rax, qword [@p]
		elseif_arch aarch64
			ldar x0, [x0]
		end
		ret
	end

align 4
atomic_store_u8:
	do
		let p @ abi.arg0, v @ abi.arg1
		if_arch x86
			mov rax, @v
			xchg byte [@p], al
		elseif_arch aarch64
			stlrb w1, [x0]
		end
		ret
	end

align 4
atomic_store_u16:
	do
		let p @ abi.arg0, v @ abi.arg1
		if_arch x86
			mov rax, @v
			xchg word [@p], ax
		elseif_arch aarch64
			stlrh w1, [x0]
		end
		ret
	end

align 4
atomic_store_u32:
	do
		let p @ abi.arg0, v @ abi.arg1
		if_arch x86
			mov rax, @v
			xchg dword [@p], eax
		elseif_arch aarch64
			stlr w1, [x0]
		end
		ret
	end

align 4
atomic_store_u64:
	do
		let p @ abi.arg0, v @ abi.arg1
		if_arch x86
			mov rax, @v
			xchg qword [@p], rax
		elseif_arch aarch64
			stlr x1, [x0]
		end
		ret
	end

align 4
atomic_xchg_u8:
	do
		let p @ abi.arg0, v @ abi.arg1
		if_arch x86
			mov rax, @v
			xchg byte [@p], al
			movzx eax, al
		elseif_arch aarch64
		.xchg8:
			ldaxrb w9, [x0]
			stlxrb w10, w1, [x0]
			cbnz w10, .xchg8
			mov w0, w9
		end
		ret
	end

align 4
atomic_xchg_u16:
	do
		let p @ abi.arg0, v @ abi.arg1
		if_arch x86
			mov rax, @v
			xchg word [@p], ax
			movzx eax, ax
		elseif_arch aarch64
		.xchg16:
			ldaxrh w9, [x0]
			stlxrh w10, w1, [x0]
			cbnz w10, .xchg16
			mov w0, w9
		end
		ret
	end

align 4
atomic_xchg_u32:
	do
		let p @ abi.arg0, v @ abi.arg1
		if_arch x86
			mov rax, @v
			xchg dword [@p], eax
		elseif_arch aarch64
		.xchg32:
			ldaxr w9, [x0]
			stlxr w10, w1, [x0]
			cbnz w10, .xchg32
			mov w0, w9
		end
		ret
	end

align 4
atomic_xchg_u64:
	do
		let p @ abi.arg0, v @ abi.arg1
		if_arch x86
			mov rax, @v
			xchg qword [@p], rax
		elseif_arch aarch64
		.xchg64:
			ldaxr x9, [x0]
			stlxr w10, x1, [x0]
			cbnz w10, .xchg64
			mov x0, x9
		end
		ret
	end

align 4
atomic_cas_u8:
	do
		let p @ abi.arg0, exp @ abi.arg1, des @ abi.arg2
		if_arch x86
			mov rax, @exp
			mov r10, @des
			lock cmpxchg byte [@p], r10b
			movzx eax, al
		elseif_arch aarch64
			and w1, w1, #0xFF
		.cas8:
			ldaxrb w9, [x0]
			cmp w9, w1
			b.ne .cas8_fail
			stlxrb w10, w2, [x0]
			cbnz w10, .cas8
			mov w0, w9
			ret
		.cas8_fail:
			clrex
			mov w0, w9
		end
		ret
	end

align 4
atomic_cas_u16:
	do
		let p @ abi.arg0, exp @ abi.arg1, des @ abi.arg2
		if_arch x86
			mov rax, @exp
			mov r10, @des
			lock cmpxchg word [@p], r10w
			movzx eax, ax
		elseif_arch aarch64
			and w1, w1, #0xFFFF
		.cas16:
			ldaxrh w9, [x0]
			cmp w9, w1
			b.ne .cas16_fail
			stlxrh w10, w2, [x0]
			cbnz w10, .cas16
			mov w0, w9
			ret
		.cas16_fail:
			clrex
			mov w0, w9
		end
		ret
	end

align 4
atomic_cas_u32:
	do
		let p @ abi.arg0, exp @ abi.arg1, des @ abi.arg2, t0 @ abi.t0
		if_arch x86
			mov eax, @exp:32
			mov @t0:32, @des:32
			lock cmpxchg dword [@p], @t0:32
		elseif_arch aarch64
		.cas32:
			ldaxr w9, [x0]
			cmp w9, w1
			b.ne .cas32_fail
			stlxr w10, w2, [x0]
			cbnz w10, .cas32
			mov w0, w9
			ret
		.cas32_fail:
			clrex
			mov w0, w9
		end
		ret
	end

align 4
atomic_cas_u64:
	do
		let p @ abi.arg0, exp @ abi.arg1, des @ abi.arg2, t0 @ abi.t0
		if_arch x86
			mov rax, @exp
			mov @t0, @des
			lock cmpxchg qword [@p], @t0
		elseif_arch aarch64
		.cas64:
			ldaxr x9, [x0]
			cmp x9, x1
			b.ne .cas64_fail
			stlxr w10, x2, [x0]
			cbnz w10, .cas64
			mov x0, x9
			ret
		.cas64_fail:
			clrex
			mov x0, x9
		end
		ret
	end

align 4
atomic_add_u8:
	do
		let p @ abi.arg0, v @ abi.arg1
		if_arch x86
			mov rax, @v
			lock xadd byte [@p], al
			movzx eax, al
		elseif_arch aarch64
		.add8:
			ldaxrb w9, [x0]
			add w11, w9, w1
			stlxrb w10, w11, [x0]
			cbnz w10, .add8
			mov w0, w9
		end
		ret
	end

align 4
atomic_add_u16:
	do
		let p @ abi.arg0, v @ abi.arg1
		if_arch x86
			mov rax, @v
			lock xadd word [@p], ax
			movzx eax, ax
		elseif_arch aarch64
		.add16:
			ldaxrh w9, [x0]
			add w11, w9, w1
			stlxrh w10, w11, [x0]
			cbnz w10, .add16
			mov w0, w9
		end
		ret
	end

align 4
atomic_add_u32:
	do
		let p @ abi.arg0, v @ abi.arg1
		if_arch x86
			mov eax, @v:32
			lock xadd dword [@p], eax
		elseif_arch aarch64
		.add32:
			ldaxr w9, [x0]
			add w11, w9, w1
			stlxr w10, w11, [x0]
			cbnz w10, .add32
			mov w0, w9
		end
		ret
	end

align 4
atomic_add_u64:
	do
		let p @ abi.arg0, v @ abi.arg1
		if_arch x86
			mov rax, @v
			lock xadd qword [@p], rax
		elseif_arch aarch64
		.add64:
			ldaxr x9, [x0]
			add x11, x9, x1
			stlxr w10, x11, [x0]
			cbnz w10, .add64
			mov x0, x9
		end
		ret
	end

// op: 0=sub, 1=and, 2=or, 3=xor
align 4
atomic_rmw_u8:
	do
		let p @ abi.arg0, v @ abi.arg1, op @ abi.arg2
		if_arch x86
			movzx eax, byte [@p]
		.rmw8:
			mov r10, rax
			cmp @op, 0
			je .rmw8_sub
			cmp @op, 1
			je .rmw8_and
			cmp @op, 2
			je .rmw8_or
			xor r10, @v
			jmp .rmw8_cas
		.rmw8_sub:
			sub r10, @v
			jmp .rmw8_cas
		.rmw8_and:
			and r10, @v
			jmp .rmw8_cas
		.rmw8_or:
			or r10, @v
		.rmw8_cas:
			lock cmpxchg byte [@p], r10b
			jne .rmw8
			movzx eax, al
		elseif_arch aarch64
		.rmw8:
			ldaxrb w9, [x0]
			cmp x2, 0
			b.eq .rmw8_sub
			cmp x2, 1
			b.eq .rmw8_and
			cmp x2, 2
			b.eq .rmw8_or
			eor w11, w9, w1
			b .rmw8_st
		.rmw8_sub:
			sub w11, w9, w1
			b .rmw8_st
		.rmw8_and:
			and w11, w9, w1
			b .rmw8_st
		.rmw8_or:
			orr w11, w9, w1
		.rmw8_st:
			stlxrb w10, w11, [x0]
			cbnz w10, .rmw8
			mov w0, w9
		end
		ret
	end

align 4
atomic_rmw_u16:
	do
		let p @ abi.arg0, v @ abi.arg1, op @ abi.arg2
		if_arch x86
			movzx eax, word [@p]
		.rmw16:
			mov r10, rax
			cmp @op, 0
			je .rmw16_sub
			cmp @op, 1
			je .rmw16_and
			cmp @op, 2
			je .rmw16_or
			xor r10, @v
			jmp .rmw16_cas
		.rmw16_sub:
			sub r10, @v
			jmp .rmw16_cas
		.rmw16_and:
			and r10, @v
			jmp .rmw16_cas
		.rmw16_or:
			or r10, @v
		.rmw16_cas:
			lock cmpxchg word [@p], r10w
			jne .rmw16
			movzx eax, ax
		elseif_arch aarch64
		.rmw16:
			ldaxrh w9, [x0]
			cmp x2, 0
			b.eq .rmw16_sub
			cmp x2, 1
			b.eq .rmw16_and
			cmp x2, 2
			b.eq .rmw16_or
			eor w11, w9, w1
			b .rmw16_st
		.rmw16_sub:
			sub w11, w9, w1
			b .rmw16_st
		.rmw16_and:
			and w11, w9, w1
			b .rmw16_st
		.rmw16_or:
			orr w11, w9, w1
		.rmw16_st:
			stlxrh w10, w11, [x0]
			cbnz w10, .rmw16
			mov w0, w9
		end
		ret
	end

align 4
atomic_rmw_u32:
	do
		let p @ abi.arg0, v @ abi.arg1, op @ abi.arg2, t0 @ abi.t0
		if_arch x86
			mov eax, dword [@p]
		.rmw32:
			mov @t0:32, eax
			cmp @op, 0
			je .rmw32_sub
			cmp @op, 1
			je .rmw32_and
			cmp @op, 2
			je .rmw32_or
			xor @t0:32, @v:32
			jmp .rmw32_cas
		.rmw32_sub:
			sub @t0:32, @v:32
			jmp .rmw32_cas
		.rmw32_and:
			and @t0:32, @v:32
			jmp .rmw32_cas
		.rmw32_or:
			or @t0:32, @v:32
		.rmw32_cas:
			lock cmpxchg dword [@p], @t0:32
			jne .rmw32
		elseif_arch aarch64
		.rmw32:
			ldaxr w9, [x0]
			cmp x2, 0
			b.eq .rmw32_sub
			cmp x2, 1
			b.eq .rmw32_and
			cmp x2, 2
			b.eq .rmw32_or
			eor w11, w9, w1
			b .rmw32_st
		.rmw32_sub:
			sub w11, w9, w1
			b .rmw32_st
		.rmw32_and:
			and w11, w9, w1
			b .rmw32_st
		.rmw32_or:
			orr w11, w9, w1
		.rmw32_st:
			stlxr w10, w11, [x0]
			cbnz w10, .rmw32
			mov w0, w9
		end
		ret
	end

align 4
atomic_rmw_u64:
	do
		let p @ abi.arg0, v @ abi.arg1, op @ abi.arg2, t0 @ abi.t0
		if_arch x86
			mov rax, qword [@p]
		.rmw64:
			mov @t0, rax
			cmp @op, 0
			je .rmw64_sub
			cmp @op, 1
			je .rmw64_and
			cmp @op, 2
			je .rmw64_or
			xor @t0, @v
			jmp .rmw64_cas
		.rmw64_sub:
			sub @t0, @v
			jmp .rmw64_cas
		.rmw64_and:
			and @t0, @v
			jmp .rmw64_cas
		.rmw64_or:
			or @t0, @v
		.rmw64_cas:
			lock cmpxchg qword [@p], @t0
			jne .rmw64
		elseif_arch aarch64
		.rmw64:
			ldaxr x9, [x0]
			cmp x2, 0
			b.eq .rmw64_sub
			cmp x2, 1
			b.eq .rmw64_and
			cmp x2, 2
			b.eq .rmw64_or
			eor x11, x9, x1
			b .rmw64_st
		.rmw64_sub:
			sub x11, x9, x1
			b .rmw64_st
		.rmw64_and:
			and x11, x9, x1
			b .rmw64_st
		.rmw64_or:
			orr x11, x9, x1
		.rmw64_st:
			stlxr w10, x11, [x0]
			cbnz w10, .rmw64
			mov x0, x9
		end
		ret
	end

align 4
atomic_pause:
	do
		if_arch x86
			pause
		elseif_arch aarch64
			yield
		end
		ret
	end

emit mf.text

end
