// espresso/jit_tramp.asm — Strict-W^X Baseline JIT Entry Trampoline (6-ABI contract-proven)
// Bridges portable Sapphire/Hydro ABI <-> JIT fixed physical register contract:
//   x86_64: rbx=vm, r12=fr, r13=pr, r14=stk, r15=loc, rbp=sp_end, rdi=osr_target -> (rax=val, rdx=status)

module_version 1, 0, 0

import "espresso/core.asm" as core
import "espresso/jit.asm" as jit

if_arch x86_64
	contract _jit_code_cb
		callback
		inputs    rdi
		outputs   rax, rdx
		clobbers  rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, rbp, r12, r13, r14, r15, xmm0..xmm15, flags
		stack_net 0
	end
elseif_arch aarch64
	contract _jit_code_cb
		callback
		inputs    x0
		outputs   x0, x1
		clobbers  x0..x17, x20..x25, x30, v0..v7, v16..v31, flags
		stack_net 0
	end
end

contract jit_enter
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0, abi.ret1
	clobbers  abi.volatile, flags
	stack_net 0
end

contract jit_array_hof_batch
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0, abi.ret1
	clobbers  abi.volatile, flags
	stack_net 0
end

region text, align=16

if_arch x86_64
align 16
jit_enter:
	push rbx
	push rbp
	push r12
	push r13
	push r14
	push r15
	sub rsp, 8

	mov rbx, rdi
	mov r10, rsi
	mov r9, rdx

	// Save outer jit_frame_limit + jit_min_frame_top (8-byte pair at +32) in [rsp] for re-entrancy
	mov r8, [rbx + core.VmState.jit]
	mov r11, [r8 + jit.JitState.jit_frame_limit]
	mov [rsp], r11
	// Compute jit_min_frame_top = vm.frame_top, jit_frame_limit = min(frame_cap, max_call_depth, frame_top + 256)
	mov eax, [rbx + core.VmState.frame_top]
	mov [r8 + jit.JitState.jit_min_frame_top], eax
	mov ecx, [rbx + core.VmState.frame_cap]
	mov edx, [rbx + core.VmState.max_call_depth]
	test edx, edx
	jz .no_mcd
	cmp edx, ecx
	cmovb ecx, edx
.no_mcd:
	lea edx, [rax + 256]
	cmp edx, ecx
	cmovb ecx, edx
	mov [r8 + jit.JitState.jit_frame_limit], ecx

	// Load fixed JIT physical registers: fr (r12), pr (r13), stk (r14), loc (r15), sp_end (rbp)
	dec eax
	imul rax, rax, 88
	mov r12, [rbx + core.VmState.frames]
	add r12, rax
	mov r13, [r12 + core.JsCallFrame.proto]
	mov r8, [rbx + core.VmState.stack]
	mov eax, [rbx + core.VmState.stack_top]
	shl rax, 3
	lea r14, [r8 + rax]
	mov eax, [r12 + core.JsCallFrame.local_base]
	shl rax, 3
	lea r15, [r8 + rax]
	mov eax, [rbx + core.VmState.stack_cap]
	shl rax, 3
	lea rbp, [r8 + rax]

	// Invoke JIT entry (+0 for call, +8 for OSR with rdi=osr_target)
	mov rdi, r9
	call r10 // advise:contract _jit_code_cb

	// Restore outer jit_frame_limit + jit_min_frame_top (preserves rax, rdx return values)
	mov r8, [rbx + core.VmState.jit]
	mov r11, [rsp]
	mov [r8 + jit.JitState.jit_frame_limit], r11

	add rsp, 8
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbp
	pop rbx
	ret

align 16
jit_array_hof_batch:
	push rbx
	push rbp
	push r12
	push r13
	push r14
	push r15
	sub rsp, 40

	mov rbx, rdi
	mov [rsp + 8], rsi

	// Save outer jit_frame_limit + jit_min_frame_top (8-byte pair at +32) in [rsp]
	mov r8, [rbx + core.VmState.jit]
	mov r11, [r8 + jit.JitState.jit_frame_limit]
	mov [rsp], r11
	mov eax, [rbx + core.VmState.frame_top]
	mov [rsp + 32], eax
	mov [r8 + jit.JitState.jit_min_frame_top], eax
	mov ecx, [rbx + core.VmState.frame_cap]
	mov edx, [rbx + core.VmState.max_call_depth]
	test edx, edx
	jz .hof_no_mcd
	cmp edx, ecx
	cmovb ecx, edx
.hof_no_mcd:
	lea edx, [rax + 64]
	cmp edx, ecx
	cmovb ecx, edx
	mov [r8 + jit.JitState.jit_frame_limit], ecx

	mov eax, [rsi + jit.HofBatchDesc.start_k]
	mov [rsp + 16], eax
	mov ecx, [rsi + jit.HofBatchDesc.end_k]
	mov [rsp + 24], ecx

.hof_loop:
	mov eax, [rsp + 16]
	cmp eax, [rsp + 24]
	jae .hof_done

	// 1. Fuel check
	mov rcx, [rbx + core.VmState.fuel_limit]
	test rcx, rcx
	jz .hof_no_fuel
	mov rdx, [rbx + core.VmState.fuel_used]
	inc rdx
	mov [rbx + core.VmState.fuel_used], rdx
	cmp rdx, rcx
	ja .hof_ret_exc
.hof_no_fuel:

	// 2. Reload arr state & check dense non-hole element at k
	mov r9, [rsp + 8]
	mov r8, [r9 + jit.HofBatchDesc.arr_obj]
	cmp dword [r8 + core.JsObject.prop_len], 0
	jne .hof_ret_fallback
	cmp eax, [r8 + core.JsObject.elem_len]
	jae .hof_ret_fallback
	mov r10, [r8 + core.JsObject.elems]
	mov r11, [r10 + rax * 8]
	mov rcx, core.VAL_HOLE
	cmp r11, rcx
	je .hof_ret_fallback

	// 3. Reload fr, pr, stack, pin el at stack[fr.arg_base], load loc, stk, sp_end
	mov ecx, [rsp + 32]
	dec ecx
	imul rcx, rcx, 88
	mov r12, [rbx + core.VmState.frames]
	add r12, rcx
	mov r13, [r12 + core.JsCallFrame.proto]
	mov r8, [rbx + core.VmState.stack]
	mov edx, [r12 + core.JsCallFrame.arg_base]
	mov [r8 + rdx * 8], r11
	mov edx, [r12 + core.JsCallFrame.local_base]
	lea r15, [r8 + rdx * 8]
	mov edx, [r12 + core.JsCallFrame.stack_base]
	lea r14, [r8 + rdx * 8]
	mov [rbx + core.VmState.stack_top], edx
	mov edx, [rbx + core.VmState.stack_cap]
	lea rbp, [r8 + rdx * 8]

	// 4. Populate locals [0 ..< copy_n] and clear [copy_n ..< local_count]
	mov ecx, [r9 + jit.HofBatchDesc.copy_n]
	test ecx, ecx
	jz .hof_clear_locs
	cmp dword [r9 + jit.HofBatchDesc.mode], 3
	je .hof_args_reduce
	mov [r15], r11
	cmp ecx, 1
	jbe .hof_clear_locs
	mov rdx, core.TAG_INT32
	or rdx, rax
	mov [r15 + 8], rdx
	cmp ecx, 2
	jbe .hof_clear_locs
	mov rdx, [r9 + jit.HofBatchDesc.arr_val]
	mov [r15 + 16], rdx
	jmp .hof_clear_locs
.hof_args_reduce:
	mov rdx, [r9 + jit.HofBatchDesc.acc]
	mov [r15], rdx
	cmp ecx, 1
	jbe .hof_clear_locs
	mov [r15 + 8], r11
	cmp ecx, 2
	jbe .hof_clear_locs
	mov rdx, core.TAG_INT32
	or rdx, rax
	mov [r15 + 16], rdx
	cmp ecx, 3
	jbe .hof_clear_locs
	mov rdx, [r9 + jit.HofBatchDesc.arr_val]
	mov [r15 + 24], rdx
.hof_clear_locs:
	mov edx, [r9 + jit.HofBatchDesc.local_count]
	cmp ecx, edx
	jae .hof_locs_done
	mov r10, core.VAL_UNDEFINED
.hof_clear_loop:
	mov [r15 + rcx * 8], r10
	inc ecx
	cmp ecx, edx
	jb .hof_clear_loop
.hof_locs_done:

	// 5. Reset frame & invoke cb_code
	mov ecx, [rsp + 32]
	mov [rbx + core.VmState.frame_top], ecx
	mov dword [r12 + core.JsCallFrame.pc], 0
	mov dword [r12 + core.JsCallFrame.flags], 0
	mov r10, [r9 + jit.HofBatchDesc.cb_code]
	xor edi, edi
	call r10 // advise:contract _jit_code_cb

	// 6. Check return status (rdx: 0=OK, 1=DEOPT, 2=EXC)
	test rdx, rdx
	jnz .hof_ret_cb_status

	// 7. Handle return value (rax) by mode
	mov r9, [rsp + 8]
	mov ecx, [r9 + jit.HofBatchDesc.mode]
	test ecx, ecx
	jz .hof_next_k
	cmp ecx, 3
	je .hof_mode_reduce
	cmp ecx, 1
	je .hof_mode_map

	// mode == 2 (filter), 4 (every), 5 (some): fast truthy check
	mov r11d, ecx
	mov rcx, rax
	shr rcx, 48
	cmp ecx, 0xFFF9
	je .hof_flt_special
	cmp ecx, 0xFFFA
	je .hof_flt_i32
	cmp ecx, 0xFFFE
	je .hof_flt_obj
	mov [r9 + jit.HofBatchDesc.acc], rax
	jmp .hof_ret_filter_bool
.hof_flt_obj:
	mov rcx, 0x0000FFFFFFFFFFFF
	and rcx, rax
	movzx ecx, word [rcx + core.GcHeader.flags]
	test ecx, core.OBJ_FLAG_IS_HTMLDDA
	jnz .hof_flt_falsy
	jmp .hof_flt_truthy
.hof_flt_special:
	cmp eax, 3
	je .hof_flt_truthy
	jmp .hof_flt_falsy
.hof_flt_i32:
	test eax, eax
	jz .hof_flt_falsy
.hof_flt_truthy:
	cmp r11d, 4
	je .hof_next_k
	cmp r11d, 5
	je .hof_ret_early_stop
	mov ecx, [rsp + 32]
	dec ecx
	imul rcx, rcx, 88
	mov r10, [rbx + core.VmState.frames]
	mov edx, [r10 + rcx + core.JsCallFrame.arg_base]
	mov r10, [rbx + core.VmState.stack]
	mov rax, [r10 + rdx * 8]
	mov r8, [r9 + jit.HofBatchDesc.out_obj]
	test r8, r8
	jz .hof_flt_grow
	movzx ecx, word [r8 + core.GcHeader.flags]
	test ecx, core.OBJ_FLAG_EXTENSIBLE
	jz .hof_flt_grow
	test dword [r8 + core.JsObject.priv_aux], 1
	jnz .hof_flt_grow
	cmp dword [r8 + core.JsObject.prop_len], 0
	jne .hof_flt_grow
	mov r10, [rbx + core.VmState.arr_proto]
	cmp [r8 + core.JsObject.proto], r10
	jne .hof_flt_grow
	mov edx, [r9 + jit.HofBatchDesc.out_idx]
	cmp edx, [r8 + core.JsObject.elem_cap]
	jae .hof_flt_grow
	mov r10, [r8 + core.JsObject.elems]
	mov [r10 + rdx * 8], rax
	inc edx
	mov [r9 + jit.HofBatchDesc.out_idx], edx
	cmp edx, [r8 + core.JsObject.elem_len]
	jbe .hof_flt_no_elen
	mov [r8 + core.JsObject.elem_len], edx
.hof_flt_no_elen:
	cmp edx, [r8 + core.JsObject.array_length]
	jbe .hof_out_wb
	mov [r8 + core.JsObject.array_length], edx
	jmp .hof_out_wb
.hof_flt_grow:
	mov [r9 + jit.HofBatchDesc.acc], rax
	jmp .hof_ret_grow_out
.hof_flt_falsy:
	cmp r11d, 5
	je .hof_next_k
	cmp r11d, 4
	je .hof_ret_early_stop
	jmp .hof_next_k

.hof_mode_map:
	mov r8, [r9 + jit.HofBatchDesc.out_obj]
	test r8, r8
	jz .hof_map_grow
	movzx ecx, word [r8 + core.GcHeader.flags]
	test ecx, core.OBJ_FLAG_EXTENSIBLE
	jz .hof_map_grow
	test dword [r8 + core.JsObject.priv_aux], 1
	jnz .hof_map_grow
	cmp dword [r8 + core.JsObject.prop_len], 0
	jne .hof_map_grow
	mov r10, [rbx + core.VmState.arr_proto]
	cmp [r8 + core.JsObject.proto], r10
	jne .hof_map_grow
	mov edx, [rsp + 16]
	cmp edx, [r8 + core.JsObject.elem_cap]
	jae .hof_map_grow
	mov r10, [r8 + core.JsObject.elems]
	mov [r10 + rdx * 8], rax
	inc edx
	cmp edx, [r8 + core.JsObject.elem_len]
	jbe .hof_map_no_elen
	mov [r8 + core.JsObject.elem_len], edx
.hof_map_no_elen:
	cmp edx, [r8 + core.JsObject.array_length]
	jbe .hof_out_wb
	mov [r8 + core.JsObject.array_length], edx
.hof_out_wb:
	cmp byte [r8 + core.GcHeader.mark], core.GC_BLACK
	jne .hof_next_k
	mov rdi, rbx
	mov rsi, r8
	mov rdx, rax
	call core.gc_barrier_val
	jmp .hof_next_k
.hof_map_grow:
	mov [r9 + jit.HofBatchDesc.acc], rax
	jmp .hof_ret_grow_out

.hof_mode_reduce:
	mov [r9 + jit.HofBatchDesc.acc], rax

.hof_next_k:
	mov eax, [rsp + 16]
	inc eax
	mov [rsp + 16], eax
	jmp .hof_loop

.hof_done:
	xor edx, edx
	jmp .hof_epilogue
.hof_ret_exc:
	mov edx, 2
	jmp .hof_epilogue
.hof_ret_fallback:
	mov edx, 3
	jmp .hof_epilogue
.hof_ret_grow_out:
	mov edx, 4
	jmp .hof_epilogue
.hof_ret_early_stop:
	mov edx, 6
	jmp .hof_epilogue
.hof_ret_filter_bool:
	mov edx, 5
.hof_ret_cb_status:
.hof_epilogue:
	mov eax, [rsp + 16]
	mov r8, [rbx + core.VmState.jit]
	mov r11, [rsp]
	mov [r8 + jit.JitState.jit_frame_limit], r11
	add rsp, 40
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbp
	pop rbx
	ret
elseif_arch aarch64
align 4
jit_enter:
	stp x29, x30, [sp, #-80]!
	stp x19, x20, [sp, #16]
	stp x21, x22, [sp, #32]
	stp x23, x24, [sp, #48]
	stp x25, x26, [sp, #64]

	mov x19, x0
	mov x10, x1
	mov x9, x2

	// Save outer jit_frame_limit + jit_min_frame_top (8-byte pair at +32) in callee-saved x26 for re-entrancy
	ldr x8, [x19, #core.VmState.jit]
	ldr x26, [x8, #jit.JitState.jit_frame_limit]
	// Compute jit_min_frame_top = vm.frame_top, jit_frame_limit = min(frame_cap, max_call_depth, frame_top + 256)
	ldr w0, [x19, #core.VmState.frame_top]
	str w0, [x8, #jit.JitState.jit_min_frame_top]
	ldr w1, [x19, #core.VmState.frame_cap]
	ldr w2, [x19, #core.VmState.max_call_depth]
	cbz w2, .no_mcd_a64
	cmp w2, w1
	csel w1, w2, w1, lo
.no_mcd_a64:
	add w2, w0, #256
	cmp w2, w1
	csel w1, w2, w1, lo
	str w1, [x8, #jit.JitState.jit_frame_limit]

	// Load fixed JIT physical registers:
	//   x19=vm, x20=fr, x21=pr, x22=stk, x23=loc, x24=sp_end, x25=TAG_INT32 (never touch x18!)
	sub w0, w0, #1
	mov w1, #88
	mul x0, x0, x1
	ldr x20, [x19, #core.VmState.frames]
	add x20, x20, x0
	ldr x21, [x20, #core.JsCallFrame.proto]
	ldr x8, [x19, #core.VmState.stack]
	ldr w0, [x19, #core.VmState.stack_top]
	add x22, x8, x0, lsl #3
	ldr w0, [x20, #core.JsCallFrame.local_base]
	add x23, x8, x0, lsl #3
	ldr w0, [x19, #core.VmState.stack_cap]
	add x24, x8, x0, lsl #3
	movz x25, #0xFFFA, lsl #48

	// Invoke JIT entry (+0 for call, +8 for OSR with x0=osr_target)
	mov x0, x9
	blr x10 // advise:contract _jit_code_cb

	// Restore outer jit_frame_limit + jit_min_frame_top (preserves x0, x1 return values)
	ldr x8, [x19, #core.VmState.jit]
	str x26, [x8, #jit.JitState.jit_frame_limit]

	ldp x25, x26, [sp, #64]
	ldp x23, x24, [sp, #48]
	ldp x21, x22, [sp, #32]
	ldp x19, x20, [sp, #16]
	ldp x29, x30, [sp], #80
	ret

align 4
jit_array_hof_batch:
	stp x29, x30, [sp, #-112]!
	stp x19, x20, [sp, #16]
	stp x21, x22, [sp, #32]
	stp x23, x24, [sp, #48]
	stp x25, x26, [sp, #64]
	stp x27, x28, [sp, #80]

	mov x19, x0
	mov x26, x1

	// Save outer jit_frame_limit + jit_min_frame_top (8-byte pair at +32) in [sp, #96]
	ldr x8, [x19, #core.VmState.jit]
	ldr x9, [x8, #jit.JitState.jit_frame_limit]
	str x9, [sp, #96]
	ldr w28, [x19, #core.VmState.frame_top]
	str w28, [x8, #jit.JitState.jit_min_frame_top]
	ldr w1, [x19, #core.VmState.frame_cap]
	ldr w2, [x19, #core.VmState.max_call_depth]
	cbz w2, .hof_no_mcd_a64
	cmp w2, w1
	csel w1, w2, w1, lo
.hof_no_mcd_a64:
	add w2, w28, #64
	cmp w2, w1
	csel w1, w2, w1, lo
	str w1, [x8, #jit.JitState.jit_frame_limit]

	ldr w27, [x26, #jit.HofBatchDesc.start_k]
	ldr w1, [x26, #jit.HofBatchDesc.end_k]
	str w1, [sp, #104]

.hof_loop_a64:
	ldr w1, [sp, #104]
	cmp w27, w1
	b.hs .hof_done_a64

	// 1. Fuel check
	ldr x2, [x19, #core.VmState.fuel_limit]
	cbz x2, .hof_no_fuel_a64
	ldr x3, [x19, #core.VmState.fuel_used]
	add x3, x3, #1
	str x3, [x19, #core.VmState.fuel_used]
	cmp x3, x2
	b.hi .hof_ret_exc_a64
.hof_no_fuel_a64:

	// 2. Reload arr state & check dense non-hole element at k
	ldr x8, [x26, #jit.HofBatchDesc.arr_obj]
	ldr w1, [x8, #core.JsObject.prop_len]
	cbnz w1, .hof_ret_fallback_a64
	ldr w1, [x8, #core.JsObject.elem_len]
	cmp w27, w1
	b.hs .hof_ret_fallback_a64
	ldr x9, [x8, #core.JsObject.elems]
	ldr x11, [x9, x27, lsl #3]
	movz x2, #5
	movk x2, #0xFFF9, lsl #48
	cmp x11, x2
	b.eq .hof_ret_fallback_a64

	// 3. Reload fr, pr, stack, pin el at stack[fr.arg_base], load loc, stk, sp_end, TAG_INT32
	sub w0, w28, #1
	mov w1, #88
	mul x0, x0, x1
	ldr x20, [x19, #core.VmState.frames]
	add x20, x20, x0
	ldr x21, [x20, #core.JsCallFrame.proto]
	ldr x8, [x19, #core.VmState.stack]
	ldr w0, [x20, #core.JsCallFrame.arg_base]
	str x11, [x8, x0, lsl #3]
	ldr w0, [x20, #core.JsCallFrame.local_base]
	add x23, x8, x0, lsl #3
	ldr w0, [x20, #core.JsCallFrame.stack_base]
	add x22, x8, x0, lsl #3
	str w0, [x19, #core.VmState.stack_top]
	ldr w0, [x19, #core.VmState.stack_cap]
	add x24, x8, x0, lsl #3
	movz x25, #0xFFFA, lsl #48

	// 4. Populate locals [0 ..< copy_n] and clear [copy_n ..< local_count]
	ldr w1, [x26, #jit.HofBatchDesc.copy_n]
	cbz w1, .hof_clear_locs_a64
	ldr w2, [x26, #jit.HofBatchDesc.mode]
	cmp w2, #3
	b.eq .hof_args_reduce_a64
	str x11, [x23]
	cmp w1, #1
	b.ls .hof_clear_locs_a64
	orr x3, x25, x27
	str x3, [x23, #8]
	cmp w1, #2
	b.ls .hof_clear_locs_a64
	ldr x3, [x26, #jit.HofBatchDesc.arr_val]
	str x3, [x23, #16]
	b .hof_clear_locs_a64
.hof_args_reduce_a64:
	ldr x3, [x26, #jit.HofBatchDesc.acc]
	str x3, [x23]
	cmp w1, #1
	b.ls .hof_clear_locs_a64
	str x11, [x23, #8]
	cmp w1, #2
	b.ls .hof_clear_locs_a64
	orr x3, x25, x27
	str x3, [x23, #16]
	cmp w1, #3
	b.ls .hof_clear_locs_a64
	ldr x3, [x26, #jit.HofBatchDesc.arr_val]
	str x3, [x23, #24]
.hof_clear_locs_a64:
	ldr w2, [x26, #jit.HofBatchDesc.local_count]
	cmp w1, w2
	b.hs .hof_locs_done_a64
	movz x3, #0xFFF9, lsl #48
.hof_clear_loop_a64:
	str x3, [x23, x1, lsl #3]
	add w1, w1, #1
	cmp w1, w2
	b.lo .hof_clear_loop_a64
.hof_locs_done_a64:

	// 5. Reset frame & invoke cb_code
	str w28, [x19, #core.VmState.frame_top]
	str wzr, [x20, #core.JsCallFrame.pc]
	str wzr, [x20, #core.JsCallFrame.flags]
	ldr x10, [x26, #jit.HofBatchDesc.cb_code]
	mov x0, #0
	blr x10 // advise:contract _jit_code_cb

	// 6. Check return status (x1: 0=OK, 1=DEOPT, 2=EXC)
	cbnz x1, .hof_ret_cb_status_a64

	// 7. Handle return value (x0) by mode
	ldr w2, [x26, #jit.HofBatchDesc.mode]
	cbz w2, .hof_next_k_a64
	cmp w2, #3
	b.eq .hof_mode_reduce_a64
	cmp w2, #1
	b.eq .hof_mode_map_a64

	// mode == 2 (filter), 4 (every), 5 (some): fast truthy check
	mov w5, w2
	lsr x3, x0, #48
	movz w4, #0xFFF9
	cmp w3, w4
	b.eq .hof_flt_special_a64
	movz w4, #0xFFFA
	cmp w3, w4
	b.eq .hof_flt_i32_a64
	movz w4, #0xFFFE
	cmp w3, w4
	b.eq .hof_flt_obj_a64
	str x0, [x26, #jit.HofBatchDesc.acc]
	b .hof_ret_filter_bool_a64
.hof_flt_obj_a64:
	and x3, x0, #0x0000FFFFFFFFFFFF
	ldrh w4, [x3, #core.GcHeader.flags]
	tst w4, #core.OBJ_FLAG_IS_HTMLDDA
	b.ne .hof_flt_falsy_a64
	b .hof_flt_truthy_a64
.hof_flt_special_a64:
	cmp w0, #3
	b.eq .hof_flt_truthy_a64
	b .hof_flt_falsy_a64
.hof_flt_i32_a64:
	cbz w0, .hof_flt_falsy_a64
.hof_flt_truthy_a64:
	cmp w5, #4
	b.eq .hof_next_k_a64
	cmp w5, #5
	b.eq .hof_ret_early_stop_a64
	sub w3, w28, #1
	mov w4, #88
	mul x3, x3, x4
	ldr x9, [x19, #core.VmState.frames]
	add x9, x9, x3
	ldr w4, [x9, #core.JsCallFrame.arg_base]
	ldr x9, [x19, #core.VmState.stack]
	ldr x0, [x9, x4, lsl #3]
	ldr x8, [x26, #jit.HofBatchDesc.out_obj]
	cbz x8, .hof_flt_grow_a64
	ldrh w3, [x8, #core.GcHeader.flags]
	tst w3, #core.OBJ_FLAG_EXTENSIBLE
	b.eq .hof_flt_grow_a64
	ldr w3, [x8, #core.JsObject.priv_aux]
	tst w3, #1
	b.ne .hof_flt_grow_a64
	ldr w3, [x8, #core.JsObject.prop_len]
	cbnz w3, .hof_flt_grow_a64
	ldr x9, [x19, #core.VmState.arr_proto]
	ldr x10, [x8, #core.JsObject.proto]
	cmp x10, x9
	b.ne .hof_flt_grow_a64
	ldr w4, [x26, #jit.HofBatchDesc.out_idx]
	ldr w3, [x8, #core.JsObject.elem_cap]
	cmp w4, w3
	b.hs .hof_flt_grow_a64
	ldr x9, [x8, #core.JsObject.elems]
	str x0, [x9, x4, lsl #3]
	add w4, w4, #1
	str w4, [x26, #jit.HofBatchDesc.out_idx]
	ldr w3, [x8, #core.JsObject.elem_len]
	cmp w4, w3
	b.ls .hof_flt_no_elen_a64
	str w4, [x8, #core.JsObject.elem_len]
.hof_flt_no_elen_a64:
	ldr w3, [x8, #core.JsObject.array_length]
	cmp w4, w3
	b.ls .hof_out_wb_a64
	str w4, [x8, #core.JsObject.array_length]
	b .hof_out_wb_a64
.hof_flt_grow_a64:
	str x0, [x26, #jit.HofBatchDesc.acc]
	b .hof_ret_grow_out_a64
.hof_flt_falsy_a64:
	cmp w5, #5
	b.eq .hof_next_k_a64
	cmp w5, #4
	b.eq .hof_ret_early_stop_a64
	b .hof_next_k_a64

.hof_mode_map_a64:
	ldr x8, [x26, #jit.HofBatchDesc.out_obj]
	cbz x8, .hof_map_grow_a64
	ldrh w3, [x8, #core.GcHeader.flags]
	tst w3, #core.OBJ_FLAG_EXTENSIBLE
	b.eq .hof_map_grow_a64
	ldr w3, [x8, #core.JsObject.priv_aux]
	tst w3, #1
	b.ne .hof_map_grow_a64
	ldr w3, [x8, #core.JsObject.prop_len]
	cbnz w3, .hof_map_grow_a64
	ldr x9, [x19, #core.VmState.arr_proto]
	ldr x10, [x8, #core.JsObject.proto]
	cmp x10, x9
	b.ne .hof_map_grow_a64
	ldr w3, [x8, #core.JsObject.elem_cap]
	cmp w27, w3
	b.hs .hof_map_grow_a64
	ldr x9, [x8, #core.JsObject.elems]
	str x0, [x9, x27, lsl #3]
	add w4, w27, #1
	ldr w3, [x8, #core.JsObject.elem_len]
	cmp w4, w3
	b.ls .hof_map_no_elen_a64
	str w4, [x8, #core.JsObject.elem_len]
.hof_map_no_elen_a64:
	ldr w3, [x8, #core.JsObject.array_length]
	cmp w4, w3
	b.ls .hof_out_wb_a64
	str w4, [x8, #core.JsObject.array_length]
.hof_out_wb_a64:
	ldrb w3, [x8, #core.GcHeader.mark]
	cmp w3, #core.GC_BLACK
	b.ne .hof_next_k_a64
	mov x2, x0
	mov x1, x8
	mov x0, x19
	bl core.gc_barrier_val
	b .hof_next_k_a64
.hof_map_grow_a64:
	str x0, [x26, #jit.HofBatchDesc.acc]
	b .hof_ret_grow_out_a64

.hof_mode_reduce_a64:
	str x0, [x26, #jit.HofBatchDesc.acc]

.hof_next_k_a64:
	add w27, w27, #1
	b .hof_loop_a64

.hof_done_a64:
	mov x1, #0
	b .hof_epilogue_a64
.hof_ret_exc_a64:
	mov x1, #2
	b .hof_epilogue_a64
.hof_ret_fallback_a64:
	mov x1, #3
	b .hof_epilogue_a64
.hof_ret_grow_out_a64:
	mov x1, #4
	b .hof_epilogue_a64
.hof_ret_early_stop_a64:
	mov x1, #6
	b .hof_epilogue_a64
.hof_ret_filter_bool_a64:
	mov x1, #5
.hof_ret_cb_status_a64:
.hof_epilogue_a64:
	mov x0, x27
	ldr x8, [x19, #core.VmState.jit]
	ldr x9, [sp, #96]
	str x9, [x8, #jit.JitState.jit_frame_limit]
	ldp x27, x28, [sp, #80]
	ldp x25, x26, [sp, #64]
	ldp x23, x24, [sp, #48]
	ldp x21, x22, [sp, #32]
	ldp x19, x20, [sp, #16]
	ldp x29, x30, [sp], #112
	ret
end

end
