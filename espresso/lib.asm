// espresso/lib.asm — Espresso ECMAScript Runtime Public Embedding API
// Zero-byte-on-import (`region rodata` + `region text`) with zero-byte `alias` exports.
// Freestanding, OS-agnostic, zero libc, zero mutable global state.
//
// hydro: const ESPRESSO_VM_SIZE: u64 = 768
// hydro: const ESPRESSO_STATUS_OK: i32 = 0
// hydro: const ESPRESSO_STATUS_SYNTAX_ERR: i32 = 1
// hydro: const ESPRESSO_STATUS_RUNTIME_ERR: i32 = 2
// hydro: const ESPRESSO_STATUS_FUEL: i32 = 3
// hydro: const ESPRESSO_STATUS_OOM: i32 = 4
// hydro: const ESPRESSO_VAL_UNDEFINED: u64 = 0xFFF9000000000000
//
// hydro: function espresso_init(vm: *u8, heap_ptr: *u8, heap_bytes: u64): i32
// hydro: function espresso_eval(vm: *u8, src_ptr: *const u8, src_len: u64, strict: u32, is_module: u32): (u64, i32)
// hydro: function espresso_run_jobs(vm: *u8): i32
// hydro: function espresso_destroy(vm: *u8)
// hydro: function espresso_set_host_ctx(vm: *u8, ctx: u64)
// hydro: function espresso_set_host_native_hook(vm: *u8, fn_ptr: u64)
// hydro: function espresso_register_native(vm: *u8, name_ptr: *const u8, name_len: u64, native_id: u32, arity: i32): i32
// hydro: function espresso_call_global(vm: *u8, name_ptr: *const u8, name_len: u64, argv: *u64, argc: u32): (u64, i32)
// hydro: function espresso_set_page_hooks(vm: *u8, alloc_fn: u64, free_fn: u64)
// hydro: function espresso_set_write_hook(vm: *u8, write_fn: u64)
// hydro: function espresso_set_time_hook(vm: *u8, now_ms_fn: u64)
// hydro: function espresso_set_mono_clock_hook(vm: *u8, mono_ns_fn: u64)
// hydro: function espresso_set_sleep_hook(vm: *u8, sleep_fn: u64)
// hydro: function espresso_set_sleep_ns_hook(vm: *u8, sleep_ns_fn: u64)
// hydro: function espresso_set_random_hook(vm: *u8, random_fn: u64)
// hydro: function espresso_set_output(vm: *u8, buf: *u8, cap: u64)
// hydro: function espresso_get_output_len(vm: *const u8): u64
// hydro: function espresso_set_fuel(vm: *u8, fuel_limit: u64)
// hydro: function espresso_set_max_memory(vm: *u8, max_bytes: u64)
// hydro: function espresso_set_module_hook(vm: *u8, load_mod_fn: u64)
// hydro: function espresso_set_base_dir(vm: *u8, dir_ptr: *const u8, dir_len: u32)
// hydro: function espresso_set_module_path(vm: *u8, path_ptr: *const u8, path_len: u32)
// hydro: function espresso_gc_collect(vm: *u8)
// hydro: function espresso_format_value(vm: *u8, val: u64, dst: *u8, cap: u64): u64
// hydro: function espresso_format_exception(vm: *u8, dst: *u8, cap: u64): u64
// hydro: function espresso_enable_jit(vm: *u8, publish_fn: u64, free_fn: u64, ctx: u64)
// hydro: function espresso_install_test262(vm: *u8)
// hydro: function espresso_set_agent_hooks(vm: *u8, hooks: *const u8)
// hydro: function espresso_set_can_block(vm: *u8, can_block: u32)

module_version 1, 0, 0

import "std/mem.asm" as mem
import "std/mem_simd.asm" as smem
import "std/math/ops.asm" as mops
import "std/enc/codec.asm" as codec
import "std/fmt_float.asm" as fmtf
import "std/math/f16.asm" as mf16
import "std/arch/cpu.asm" as cpu
import "std/scan.asm" as scan
import "std/regex.asm" as stdre
import "std/hash/xxhash.asm" as xxh
import "espresso/rt.asm" as rt
import "espresso/core.asm" as core
import "espresso/str.asm" as jstr
import "espresso/bigint.asm" as bi
import "espresso/lexer.asm" as lex
import "espresso/parser.asm" as par
import "espresso/regex.asm" as re
import "espresso/date.asm" as dt
import "espresso/obj.asm" as obj
import "espresso/comp.asm" as comp
import "espresso/builtin_core.asm" as bcore
import "espresso/builtin_num.asm" as bnum
import "espresso/builtin_str.asm" as bstr
import "espresso/builtin_arr.asm" as barr
import "espresso/builtin_coll.asm" as bcoll
import "espresso/builtin_bin.asm" as bbin
import "espresso/builtin_web.asm" as bweb
import "espresso/builtin_intl.asm" as bintl
import "espresso/builtin_intl_fmt.asm" as bintlf
import "espresso/temporal_cal.asm" as tcal
import "espresso/builtin_temporal_core.asm" as btcore
import "espresso/builtin_temporal_cal.asm" as btcal
import "espresso/builtin_temporal_zdt.asm" as btzdt
import "espresso/vm.asm" as vm
import "espresso/jit_t2.asm" as jitt2
import "espresso/jit.asm" as jit
import "espresso/jit_tramp.asm" as jtramp
import "espresso/vm_fast.asm" as vmf
import "std/unicode/props.asm" as uprops
import "std/unicode/case.asm" as ucase
import "std/unicode/norm.asm" as unorm
import "espresso/intl_data.asm" as idata

ESPRESSO_VM_SIZE            = 768
ESPRESSO_STATUS_OK          = 0
ESPRESSO_STATUS_SYNTAX_ERR  = 1
ESPRESSO_STATUS_RUNTIME_ERR = 2
ESPRESSO_STATUS_FUEL        = 3
ESPRESSO_STATUS_OOM         = 4
ESPRESSO_VAL_UNDEFINED      = 0xFFF9000000000000

alias espresso_eval            = vm.vm_eval
alias espresso_run_jobs        = vm.vm_run_jobs
alias espresso_format_value    = vm.vm_format_value
alias espresso_format_exception = vm.vm_format_exception
alias espresso_set_host_ctx    = core.core_set_host_ctx
alias espresso_set_host_native_hook = core.core_set_host_native_hook
alias espresso_register_native = vm.vm_register_host_native
alias espresso_call_global     = vm.vm_call_global
alias espresso_set_page_hooks  = core.core_set_page_hooks
alias espresso_set_write_hook  = core.core_set_write_hook
alias espresso_set_time_hook       = core.core_set_time_hook
alias espresso_set_mono_clock_hook = core.core_set_mono_clock_hook
alias espresso_set_sleep_hook      = core.core_set_sleep_hook
alias espresso_set_sleep_ns_hook   = core.core_set_sleep_ns_hook
alias espresso_set_random_hook = core.core_set_random_hook
alias espresso_set_output      = core.core_set_output
alias espresso_get_output_len  = core.core_get_output_len
alias espresso_set_fuel        = core.core_set_fuel
alias espresso_set_max_memory  = core.core_set_max_memory
alias espresso_set_module_hook = core.core_set_module_hook
alias espresso_set_base_dir    = core.core_set_base_dir
alias espresso_set_module_path = core.core_set_module_path
alias espresso_gc_collect      = core.gc_collect
alias espresso_enable_gc_verify = core.core_enable_gc_verify
alias espresso_install_test262 = bcore.install_test262
alias espresso_set_agent_hooks = core.core_set_agent_hooks
alias espresso_set_can_block   = core.core_set_can_block

contract espresso_destroy
	inputs    abi.arg0
	clobbers  abi.volatile, flags
	stack_net 0
end

contract espresso_init
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end

contract _wire_regex_simd
	inputs    abi.arg0
	outputs   none
	clobbers  abi.volatile_gp, flags
	stack_net 0
end

contract _wire_json_simd
	inputs    abi.arg0
	outputs   none
	clobbers  abi.volatile_gp, flags
	stack_net 0
end

contract espresso_enable_jit
	inputs    abi.arg0, abi.arg1, abi.arg2, abi.arg3
	outputs   none
	clobbers  abi.volatile, flags
	stack_net 0
end

region rodata
	emit vmf.rodata
	emit obj.rodata
	emit dt.rodata
	emit re.rodata
	emit par.rodata
	emit lex.rodata
	emit jstr.rodata
	emit core.rodata
	emit stdre.rodata
	emit scan.rodata
	emit uprops.rodata
	emit ucase.rodata
	emit unorm.rodata
	emit idata.rodata
end

region text

// Runtime-guarded SIMD prefilter wiring for std/regex (AVX2 / SSE4.1 / SSE2 / NEON)
align 4
if_arch x86_64
_wire_regex_simd:
	do
		let cfg @ abi.s0, feats @ abi.s1
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3
		let r0 @ abi.ret0, t0 @ abi.t0
		frame save abi.lr, abi.s0, abi.s1, align 16
			cfg := a0
			invoke cpu.features
			feats := r0
			t0 := feats
			t0 &= cpu.FEAT_AVX2
			if t0 ~= 0 then
				a0 := cfg
				addr @a1, scan.find_byte_avx2
				addr @a2, scan.find_byte2_avx2
				addr @a3, scan.find_byte3_avx2
				invoke stdre.config_set_find_bytes
				a0 := cfg
				addr @a1, scan.find_mem_avx2
				addr @a2, scan.teddy_1mask_avx2
				addr @a3, scan.teddy_2mask_avx2
				invoke stdre.config_set_find_multi
			else
				a0 := cfg
				addr @a1, scan.find_byte
				addr @a2, scan.find_byte2
				addr @a3, scan.find_byte3
				invoke stdre.config_set_find_bytes
				a0 := cfg
				addr @a1, scan.find_mem
				a2 = 0
				a3 = 0
				t0 := feats
				t0 &= cpu.FEAT_SSE41
				if t0 ~= 0 then
					addr @a2, scan.teddy_1mask_sse41
					addr @a3, scan.teddy_2mask_sse41
				end
				invoke stdre.config_set_find_multi
			end
		end
		ret
	end
elseif_arch aarch64
_wire_regex_simd:
	do
		let cfg @ abi.s0
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3
		frame save abi.lr, abi.s0, align 16
			cfg := a0
			a0 := cfg
			addr @a1, scan.find_byte
			addr @a2, scan.find_byte2
			addr @a3, scan.find_byte3
			invoke stdre.config_set_find_bytes
			a0 := cfg
			addr @a1, scan.find_mem
			addr @a2, scan.teddy_1mask
			addr @a3, scan.teddy_2mask
			invoke stdre.config_set_find_multi
		end
		ret
	end
end

// Runtime-guarded SIMD JSON scanner wiring (AVX2 / SSE2 / NEON / scalar)
align 4
if_arch x86_64
_wire_json_simd:
	do
		let vm_p @ abi.s0
		let a0 @ abi.arg0, r0 @ abi.ret0, t0 @ abi.t0, t1 @ abi.t1
		frame save abi.lr, abi.s0, align 16
			vm_p := a0
			invoke cpu.features
			t0 := r0
			t0 &= cpu.FEAT_AVX2
			if t0 ~= 0 then
				addr @t0, scan.scan_json_str_avx2
				addr @t1, scan.skip_json_ws_avx2
				mem64[vm_p + core.VmState.json_scan_fn] = t0
				mem64[vm_p + core.VmState.json_ws_fn] = t1
				t0 = mem64[vm_p + core.VmState.timer_st]
				if t0 ~= 0 then
					addr @t1, scan.scan_json_str_u16_avx2
					mem64[t0 + core.TimerState.json_scan_u16_fn] = t1
					addr @t1, scan.find_byte_avx2
					mem64[t0 + core.TimerState.simd_find_byte_fn] = t1
					addr @t1, scan.find_byte2_avx2
					mem64[t0 + core.TimerState.simd_find_byte2_fn] = t1
					addr @t1, scan.find_mem_avx2
					mem64[t0 + core.TimerState.simd_find_mem_fn] = t1
					addr @t1, smem.copy_avx2
					mem64[t0 + core.TimerState.simd_copy_fn] = t1
					addr @t1, smem.eq_avx2
					mem64[t0 + core.TimerState.simd_eq_fn] = t1
				end
			else
				addr @t0, scan.scan_json_str_simd
				addr @t1, scan.skip_json_ws_simd
				mem64[vm_p + core.VmState.json_scan_fn] = t0
				mem64[vm_p + core.VmState.json_ws_fn] = t1
				t0 = mem64[vm_p + core.VmState.timer_st]
				if t0 ~= 0 then
					addr @t1, scan.scan_json_str_u16_simd
					mem64[t0 + core.TimerState.json_scan_u16_fn] = t1
					addr @t1, scan.find_byte
					mem64[t0 + core.TimerState.simd_find_byte_fn] = t1
					addr @t1, scan.find_byte2
					mem64[t0 + core.TimerState.simd_find_byte2_fn] = t1
					addr @t1, scan.find_mem
					mem64[t0 + core.TimerState.simd_find_mem_fn] = t1
					addr @t1, smem.copy
					mem64[t0 + core.TimerState.simd_copy_fn] = t1
					addr @t1, smem.eq
					mem64[t0 + core.TimerState.simd_eq_fn] = t1
				end
			end
		end
		ret
	end
elseif_arch aarch64
_wire_json_simd:
	do
		let a0 @ abi.arg0, t0 @ abi.t0, t1 @ abi.t1
		addr @t0, scan.scan_json_str_simd
		addr @t1, scan.skip_json_ws_simd
		mem64[a0 + core.VmState.json_scan_fn] = t0
		mem64[a0 + core.VmState.json_ws_fn] = t1
		t0 = mem64[a0 + core.VmState.timer_st]
		if t0 ~= 0 then
			addr @t1, scan.scan_json_str_u16_simd
			mem64[t0 + core.TimerState.json_scan_u16_fn] = t1
			addr @t1, scan.find_byte
			mem64[t0 + core.TimerState.simd_find_byte_fn] = t1
			addr @t1, scan.find_byte2
			mem64[t0 + core.TimerState.simd_find_byte2_fn] = t1
			addr @t1, scan.find_mem
			mem64[t0 + core.TimerState.simd_find_mem_fn] = t1
			addr @t1, smem.copy
			mem64[t0 + core.TimerState.simd_copy_fn] = t1
			addr @t1, smem.eq
			mem64[t0 + core.TimerState.simd_eq_fn] = t1
		end
		ret
	end
else
_wire_json_simd:
	do
		let a0 @ abi.arg0, t0 @ abi.t0, t1 @ abi.t1
		addr @t0, scan.scan_json_str
		addr @t1, scan.skip_json_ws
		mem64[a0 + core.VmState.json_scan_fn] = t0
		mem64[a0 + core.VmState.json_ws_fn] = t1
		t0 = mem64[a0 + core.VmState.timer_st]
		if t0 ~= 0 then
			addr @t1, scan.scan_json_str_u16
			mem64[t0 + core.TimerState.json_scan_u16_fn] = t1
			addr @t1, scan.find_byte_scalar
			mem64[t0 + core.TimerState.simd_find_byte_fn] = t1
			addr @t1, scan.find_byte2_scalar
			mem64[t0 + core.TimerState.simd_find_byte2_fn] = t1
			addr @t1, scan.find_mem_scalar
			mem64[t0 + core.TimerState.simd_find_mem_fn] = t1
			addr @t1, mem.copy
			mem64[t0 + core.TimerState.simd_copy_fn] = t1
			addr @t1, mem.eq
			mem64[t0 + core.TimerState.simd_eq_fn] = t1
		end
		ret
	end
end

align 4
espresso_destroy:
	do
		let vm_p @ abi.s0
		let a0 @ abi.arg0
		frame save abi.lr, abi.s0, align 16
			vm_p := a0
			invoke jit.jit_destroy
			a0 := vm_p
			invoke core.core_destroy
		end
		ret
	end

align 4
espresso_init:
	do
		let vm_p @ abi.s0, rc @ abi.s1, cfg_p @ abi.s2
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4
		let r0 @ abi.ret0
		frame save abi.lr, abi.s0, abi.s1, abi.s2, align 16
			vm_p := a0
			addr @a3, vm.vm_call_trampoline
			addr @a4, vm.vm_eval_trampoline
			invoke vm.vm_init
			rc := r0
			if rc == ESPRESSO_STATUS_OK then
				addr @a0, vmf.vm_fast_run
				mem64[vm_p + core.VmState.fast_run_fn] = a0
				a0 := vm_p
				invoke _wire_json_simd
				a0 := vm_p
				invoke core.core_get_re_cfg
				cfg_p := r0
				if cfg_p ~= 0 then
					a0 := cfg_p
					a1 := vm_p
					addr @a2, core.raw_alloc_no_gc
					addr @a3, core.raw_free_sized
					invoke stdre.config_init
					a0 := cfg_p
					addr @a1, core.raw_realloc_no_gc
					invoke stdre.config_set_realloc
					a0 := cfg_p
					invoke _wire_regex_simd
				end
			end
			r0 := rc
		end
		ret
	end

align 4
if_arch x86_64
espresso_enable_jit:
	do
		let a0 @ abi.arg0
		let a1 @ abi.arg1
		let a4 @ abi.arg4
		let a5 @ abi.arg5
		let vm_p @ abi.s0
		frame save abi.lr, abi.s0, align 16
			vm_p := a0
			addr @a4, jit.jit_compile_x64
			addr @a5, vm.vm_call_native_fast
			invoke jit.jit_enable
			a0 = mem64[vm_p + core.VmState.jit]
			if a0 ~= 0 then
				addr @a1, jtramp.jit_enter
				mem64[a0 + jit.JitState.enter_fn] = a1
				addr @a1, vm.vm_make_closure_fast
				mem64[a0 + jit.JitState.closure_fn] = a1
				addr @a1, jtramp.jit_array_hof_batch
				mem64[a0 + jit.JitState.hof_batch_fn] = a1
				addr @a1, vm.vm_call_new_fast
				mem64[a0 + jit.JitState.new_call_fn] = a1
				addr @a1, vm.vm_call_spread_fast
				mem64[a0 + jit.JitState.spread_call_fn] = a1
				addr @a1, vm.vm_proxy_get_fast
				mem64[a0 + jit.JitState.proxy_get_fn] = a1
				addr @a1, vm.vm_proxy_set_fast
				mem64[a0 + jit.JitState.proxy_set_fn] = a1
				addr @a1, vm.vm_call_from_jit
				mem64[a0 + jit.JitState.call_from_jit_fn] = a1
				addr @a1, vm.vm_get_prop_slow
				mem64[a0 + jit.JitState.get_prop_slow_fn] = a1
				addr @a1, vm.vm_set_prop_slow
				mem64[a0 + jit.JitState.set_prop_slow_fn] = a1
				addr @a1, vm.vm_jit_push_env
				mem64[a0 + jit.JitState.push_env_fn] = a1
				addr @a1, vm.vm_jit_clone_env
				mem64[a0 + jit.JitState.clone_env_fn] = a1
				addr @a1, vm.vm_jit_bind_var
				mem64[a0 + jit.JitState.bind_var_fn] = a1
				addr @a1, vm.vm_jit_init_var
				mem64[a0 + jit.JitState.init_var_fn] = a1
				addr @a1, vm.vm_jit_for_in_init
				mem64[a0 + jit.JitState.for_in_init_fn] = a1
				addr @a1, vm.vm_jit_for_in_next
				mem64[a0 + jit.JitState.for_in_next_fn] = a1
				addr @a1, vm.vm_jit_loose_eq
				mem64[a0 + jit.JitState.loose_eq_fn] = a1
				addr @a1, vm.vm_jit_step_one
				mem64[a0 + jit.JitState.step_one_fn] = a1
				addr @a1, vm.vm_jit_get_var_slow
				mem64[a0 + jit.JitState.get_var_slow_fn] = a1
				addr @a1, vm.vm_jit_set_var_slow
				mem64[a0 + jit.JitState.set_var_slow_fn] = a1
				addr @a1, vm.vm_jit_get_elem_slow
				mem64[a0 + jit.JitState.get_elem_slow_fn] = a1
				addr @a1, vm.vm_jit_set_elem_slow
				mem64[a0 + jit.JitState.set_elem_slow_fn] = a1
				addr @a1, vm.vm_jit_binop_slow
				mem64[a0 + jit.JitState.binop_slow_fn] = a1
				addr @a1, re.regex_compile_jit_x64
				mem64[a0 + jit.JitState.re_compile_fn] = a1
			end
		end
		ret
	end
elseif_arch aarch64
espresso_enable_jit:
	do
		let a0 @ abi.arg0
		let a1 @ abi.arg1
		let a4 @ abi.arg4
		let a5 @ abi.arg5
		let vm_p @ abi.s0
		frame save abi.lr, abi.s0, align 16
			vm_p := a0
			addr @a4, jit.jit_compile_a64
			addr @a5, vm.vm_call_native_fast
			invoke jit.jit_enable
			a0 = mem64[vm_p + core.VmState.jit]
			if a0 ~= 0 then
				addr @a1, jtramp.jit_enter
				mem64[a0 + jit.JitState.enter_fn] = a1
				addr @a1, vm.vm_make_closure_fast
				mem64[a0 + jit.JitState.closure_fn] = a1
				addr @a1, jtramp.jit_array_hof_batch
				mem64[a0 + jit.JitState.hof_batch_fn] = a1
				addr @a1, vm.vm_call_new_fast
				mem64[a0 + jit.JitState.new_call_fn] = a1
				addr @a1, vm.vm_call_spread_fast
				mem64[a0 + jit.JitState.spread_call_fn] = a1
				addr @a1, vm.vm_proxy_get_fast
				mem64[a0 + jit.JitState.proxy_get_fn] = a1
				addr @a1, vm.vm_proxy_set_fast
				mem64[a0 + jit.JitState.proxy_set_fn] = a1
				addr @a1, vm.vm_call_from_jit
				mem64[a0 + jit.JitState.call_from_jit_fn] = a1
				addr @a1, vm.vm_get_prop_slow
				mem64[a0 + jit.JitState.get_prop_slow_fn] = a1
				addr @a1, vm.vm_set_prop_slow
				mem64[a0 + jit.JitState.set_prop_slow_fn] = a1
				addr @a1, vm.vm_jit_push_env
				mem64[a0 + jit.JitState.push_env_fn] = a1
				addr @a1, vm.vm_jit_clone_env
				mem64[a0 + jit.JitState.clone_env_fn] = a1
				addr @a1, vm.vm_jit_bind_var
				mem64[a0 + jit.JitState.bind_var_fn] = a1
				addr @a1, vm.vm_jit_init_var
				mem64[a0 + jit.JitState.init_var_fn] = a1
				addr @a1, vm.vm_jit_for_in_init
				mem64[a0 + jit.JitState.for_in_init_fn] = a1
				addr @a1, vm.vm_jit_for_in_next
				mem64[a0 + jit.JitState.for_in_next_fn] = a1
				addr @a1, vm.vm_jit_loose_eq
				mem64[a0 + jit.JitState.loose_eq_fn] = a1
				addr @a1, vm.vm_jit_step_one
				mem64[a0 + jit.JitState.step_one_fn] = a1
				addr @a1, vm.vm_jit_get_var_slow
				mem64[a0 + jit.JitState.get_var_slow_fn] = a1
				addr @a1, vm.vm_jit_set_var_slow
				mem64[a0 + jit.JitState.set_var_slow_fn] = a1
				addr @a1, vm.vm_jit_get_elem_slow
				mem64[a0 + jit.JitState.get_elem_slow_fn] = a1
				addr @a1, vm.vm_jit_set_elem_slow
				mem64[a0 + jit.JitState.set_elem_slow_fn] = a1
				addr @a1, vm.vm_jit_binop_slow
				mem64[a0 + jit.JitState.binop_slow_fn] = a1
			end
		end
		ret
	end
end

	emit vmf.text
	emit jtramp.text
	emit bweb.text
	emit bintl.text
	emit bintlf.text
	emit tcal.text
	emit btcore.text
	emit btcal.text
	emit btzdt.text
	emit bbin.text
	emit bcoll.text
	emit barr.text
	align 8
	emit bweb.rodata
	emit bintl.rodata
	emit bintlf.rodata
	emit tcal.rodata
	emit btcore.rodata
	emit btcal.rodata
	emit btzdt.rodata
	emit bbin.rodata
	emit bcoll.rodata
	emit barr.rodata
	emit vm.rodata
	emit bstr.rodata
	emit bnum.rodata
	emit bcore.rodata
	emit comp.rodata
	emit jitt2.rodata
	align 4
	emit vm.text
	emit bstr.text
	emit bnum.text
	emit bcore.text
	emit comp.text
	emit jitt2.text
	emit jit.text
	emit core.text
	emit jstr.text
	emit obj.text
	emit dt.text
	emit re.text
	emit par.text
	emit lex.text
	emit bi.text
	emit rt.text
	emit stdre.text
	emit cpu.text
	emit scan.text
	emit scan.text_simd
	emit smem.text
	if_arch x86_64
		emit scan.text_sse41
		emit scan.text_avx2
		emit smem.text_avx2
	end
	emit mf16.text
	emit fmtf.text
	emit mem.text
	emit mops.text
	align 16
	emit xxh.rodata
	emit codec.rodata
	align 16
	emit xxh.text
	emit codec.text
	emit uprops.text
	emit ucase.text
	emit unorm.text
	emit idata.text
end
