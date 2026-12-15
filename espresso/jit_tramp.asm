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
		clobbers  rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, rbp, r12, r13, r14, r15, flags
		stack_net 0
	end
elseif_arch aarch64
	contract _jit_code_cb
		callback
		inputs    x0
		outputs   x0, x1
		clobbers  x0..x17, x20..x25, x30, flags
		stack_net 0
	end
end

contract jit_enter
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0, abi.ret1
	clobbers  abi.volatile_gp, flags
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
end

end
