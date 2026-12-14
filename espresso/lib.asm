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
// hydro: function espresso_set_page_hooks(vm: *u8, alloc_fn: u64, free_fn: u64)
// hydro: function espresso_set_write_hook(vm: *u8, write_fn: u64)
// hydro: function espresso_set_time_hook(vm: *u8, now_ms_fn: u64)
// hydro: function espresso_set_random_hook(vm: *u8, random_fn: u64)
// hydro: function espresso_set_output(vm: *u8, buf: *u8, cap: u64)
// hydro: function espresso_get_output_len(vm: *const u8): u64
// hydro: function espresso_set_fuel(vm: *u8, fuel_limit: u64)
// hydro: function espresso_set_max_memory(vm: *u8, max_bytes: u64)
// hydro: function espresso_gc_collect(vm: *u8)
// hydro: function espresso_format_value(vm: *u8, val: u64, dst: *u8, cap: u64): u64
// hydro: function espresso_format_exception(vm: *u8, dst: *u8, cap: u64): u64

module_version 1, 0, 0

import "std/mem.asm" as mem
import "std/fmt_float.asm" as fmtf
import "std/math_f16.asm" as mf16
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
import "espresso/vm.asm" as vm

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
alias espresso_destroy         = core.core_destroy
alias espresso_set_host_ctx    = core.core_set_host_ctx
alias espresso_set_page_hooks  = core.core_set_page_hooks
alias espresso_set_write_hook  = core.core_set_write_hook
alias espresso_set_time_hook   = core.core_set_time_hook
alias espresso_set_random_hook = core.core_set_random_hook
alias espresso_set_output      = core.core_set_output
alias espresso_get_output_len  = core.core_get_output_len
alias espresso_set_fuel        = core.core_set_fuel
alias espresso_set_max_memory  = core.core_set_max_memory
alias espresso_gc_collect      = core.gc_collect

contract espresso_init
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end

region rodata
	emit vm.rodata
	emit bbin.rodata
	emit bcoll.rodata
	emit barr.rodata
	emit bstr.rodata
	emit bnum.rodata
	emit bcore.rodata
	emit comp.rodata
	emit obj.rodata
	emit dt.rodata
	emit par.rodata
	emit lex.rodata
	emit jstr.rodata
	emit core.rodata
	emit rt.rodata
end

region text

align 4
espresso_init:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4
		frame save abi.lr, align 16
			addr @a3, vm.vm_call_trampoline
			addr @a4, vm.vm_eval_trampoline
			invoke vm.vm_init
		end
		ret
	end

	emit vm.text
	emit bbin.text
	emit bcoll.text
	emit barr.text
	emit bstr.text
	emit bnum.text
	emit bcore.text
	emit comp.text
	emit obj.text
	emit dt.text
	emit re.text
	emit par.text
	emit lex.text
	emit bi.text
	emit jstr.text
	emit core.text
	emit rt.text
	emit mf16.text
	emit fmtf.text
	emit mem.text
end
