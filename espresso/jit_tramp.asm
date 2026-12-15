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
		clobbers  rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, rbx, rbp, r12, r13, r14, r15, flags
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

	// Compute jit_min_frame_top = vm.frame_top, jit_frame_limit = min(frame_cap, max_call_depth, frame_top + 256)
	mov r8, [rbx + core.VmState.jit]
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
	mov x0, 0
	mov x1, 1
	ret
end

end
