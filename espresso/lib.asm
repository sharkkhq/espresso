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
//
// hydro: function espresso_init(vm: *u8, heap_ptr: *u8, heap_bytes: u64): i32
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

module_version 1, 0, 0

import "std/mem.asm" as mem
import "espresso/rt.asm" as rt
import "espresso/core.asm" as core

ESPRESSO_VM_SIZE            = 768
ESPRESSO_STATUS_OK          = 0
ESPRESSO_STATUS_SYNTAX_ERR  = 1
ESPRESSO_STATUS_RUNTIME_ERR = 2
ESPRESSO_STATUS_FUEL        = 3
ESPRESSO_STATUS_OOM         = 4

alias espresso_init           = core.core_init
alias espresso_destroy        = core.core_destroy
alias espresso_set_host_ctx   = core.core_set_host_ctx
alias espresso_set_page_hooks = core.core_set_page_hooks
alias espresso_set_write_hook = core.core_set_write_hook
alias espresso_set_time_hook  = core.core_set_time_hook
alias espresso_set_random_hook = core.core_set_random_hook
alias espresso_set_output     = core.core_set_output
alias espresso_get_output_len = core.core_get_output_len
alias espresso_set_fuel       = core.core_set_fuel
alias espresso_set_max_memory = core.core_set_max_memory
alias espresso_gc_collect     = core.gc_collect

region rodata
	emit core.rodata
	emit rt.rodata
end

region text
	emit core.text
	emit rt.text
	emit mem.text
end
