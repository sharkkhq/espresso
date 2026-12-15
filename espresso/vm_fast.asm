// espresso/vm_fast.asm — Portable Dual-Arch Register-Pinned Fast-Path Bytecode Interpreter
// 100% PIC, zero data/bss/rodata, zero if_arch, 6-ABI contract-proven.

module_version 1, 0, 0

import "espresso/core.asm" as core
import "espresso/comp.asm" as comp
import "espresso/builtin_bin.asm" as bbin
import "espresso/vm.asm" as vm

assert core.JsCallFrame.SIZE == 88
assert core.PropEntry.SIZE == 32
assert core.VmState.SIZE <= 768

// VmState field offsets
VM_STACK          = core.VmState.stack
VM_STACK_TOP      = core.VmState.stack_top
VM_STACK_CAP      = core.VmState.stack_cap
VM_FRAMES         = core.VmState.frames
VM_FRAME_TOP      = core.VmState.frame_top
VM_FRAME_CAP      = core.VmState.frame_cap
VM_COMP_TOP       = core.VmState.comp_top
VM_FUEL_LIMIT     = core.VmState.fuel_limit
VM_FUEL_USED      = core.VmState.fuel_used
VM_GLOBAL_OBJ     = core.VmState.global_obj
VM_GLOBAL_ENV     = core.VmState.global_env
VM_MAX_CALL_DEPTH = core.VmState.max_call_depth

// JsCallFrame field offsets
FR_FUNC           = core.JsCallFrame.func
FR_PROTO          = core.JsCallFrame.proto
FR_ENV            = core.JsCallFrame.env
FR_THIS_VAL       = core.JsCallFrame.this_val
FR_NEW_TARGET     = core.JsCallFrame.new_target
FR_ARGS_OBJ       = core.JsCallFrame.args_obj
FR_PC             = core.JsCallFrame.pc
FR_STACK_BASE     = core.JsCallFrame.stack_base
FR_ARG_BASE       = core.JsCallFrame.arg_base
FR_ARGC           = core.JsCallFrame.argc
FR_FLAGS          = core.JsCallFrame.flags
FR_COMPLETION_SP  = core.JsCallFrame.completion_sp
FR_CALL_BASE      = core.JsCallFrame.call_base
FR_ENV_DEPTH      = core.JsCallFrame.env_depth
FR_LOCAL_BASE     = core.JsCallFrame.local_base
FR_PAD_L          = core.JsCallFrame.pad_l

// JsProto field offsets
PR_CODE           = core.JsProto.code
PR_CONSTS         = core.JsProto.consts
PR_IC_SLOTS       = core.JsProto.ic_slots
PR_HANDLER_LEN    = core.JsProto.handler_len
PR_PARAM_COUNT    = core.JsProto.param_count
PR_LOCAL_COUNT    = core.JsProto.local_count
PR_FLAGS          = core.JsProto.flags

// JsFuncData field offsets
FD_PROTO          = core.JsFuncData.proto
FD_ENV            = core.JsFuncData.env
FD_BOUND_THIS     = core.JsFuncData.bound_this

// JsObject field offsets
OBJ_GC_FLAGS      = core.JsObject.gc + core.GcHeader.flags
OBJ_GC_AUX        = core.JsObject.gc + core.GcHeader.aux
OBJ_PROPS         = core.JsObject.props
OBJ_ELEMS         = core.JsObject.elems
OBJ_AUX_PTR       = core.JsObject.aux_ptr
OBJ_PROP_LEN      = core.JsObject.prop_len
OBJ_ELEM_LEN      = core.JsObject.elem_len
OBJ_ELEM_CAP      = core.JsObject.elem_cap
OBJ_ARRAY_LENGTH  = core.JsObject.array_length
OBJ_PRIV_AUX      = core.JsObject.priv_aux

// PropEntry field offsets
PE_KEY            = core.PropEntry.key
PE_VAL            = core.PropEntry.val
PE_ATTRS          = core.PropEntry.attrs

// JsArrayBufData field offsets
ABD_BYTES         = core.JsArrayBufData.bytes
ABD_BYTE_LEN      = core.JsArrayBufData.byte_len
ABD_DETACHED      = core.JsArrayBufData.detached

// JsEnv / JsString field offsets
ENV_SLOTS         = core.JsEnv.slots
ENV_NAMES         = core.JsEnv.names
ENV_SLOT_COUNT    = core.JsEnv.slot_count
STR_LEN           = core.JsString.len
STR_HASH          = core.JsString.hash
STR_DATA          = core.JsString.data

// Bitmask constants
PROTO_SLOW_MASK   = core.PROTO_GENERATOR | core.PROTO_ASYNC | core.PROTO_CLASS_CTOR | core.PROTO_USES_ARGS | core.PROTO_NEEDS_ENV
ATTR_GET_REJECT   = core.ATTR_ACCESSOR | core.ATTR_DELETED | core.ATTR_PRIVATE
ATTR_SET_MASK     = core.ATTR_ACCESSOR | core.ATTR_DELETED | core.ATTR_PRIVATE | core.ATTR_WRITABLE

assert PROTO_SLOW_MASK == 0xE0C
assert ATTR_GET_REJECT == 56
assert ATTR_SET_MASK == 57

contract vm_fast_run
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0, abi.ret1
	clobbers  abi.volatile_gp, flags
	stack_max 256
	stack_net 0
end

region text, align=16

align 16
vm_fast_run:
	do
		let vm_p @ abi.s0
		let fr   @ abi.s1
		let pr   @ abi.s2
		let ip   @ abi.s3
		let stk  @ abi.s4
		let loc  @ abi.s5

		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3
		let r0 @ abi.ret0, r1 @ abi.ret1
		let t0 @ abi.t0, t1 @ abi.t1

		assert_distinct a0, a1, a2, a3, t0, t1

		frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, abi.s5, locals(stop_depth: u64, code_base: u64, stack_mem: u64, sp_end: u64, save_op: u64, call_fn: u64, call_argp: u64, call_newsp: u64), align 16
			vm_p := a0
			t0:32 := a1:32
			mem64[stack + frame.stop_depth] = t0

		.reload_state:
			t0 = mem32[vm_p + VM_FRAME_TOP]
			t1 = mem64[stack + frame.stop_depth]
			if t0 <=u t1 then
				movi @r0, core.VAL_UNDEFINED
				r1 = 0
				goto .exit
			end
			t0 -= 1
			t1 = 88
			t0 *= t1
			fr = mem64[vm_p + VM_FRAMES]
			fr += t0
			pr = mem64[fr + FR_PROTO]
			t0 = mem64[pr + PR_CODE]
			mem64[stack + frame.code_base] = t0
			t1 = mem32[fr + FR_PC]
			ip = t0
			ip += t1
			t0 = mem64[vm_p + VM_STACK]
			mem64[stack + frame.stack_mem] = t0
			t1 = mem32[vm_p + VM_STACK_CAP]
			t1 <<= 3
			t1 += t0
			mem64[stack + frame.sp_end] = t1
			t1 = mem32[vm_p + VM_STACK_TOP]
			t1 <<= 3
			stk = t0
			stk += t1
			t1 = mem32[fr + FR_LOCAL_BASE]
			t1 <<= 3
			loc = t0
			loc += t1

		.dispatch:
			// Optional instruction fuel check (0 = unlimited)
			t0 = mem64[vm_p + VM_FUEL_LIMIT]
			if t0 ~= 0 then
				t1 = mem64[vm_p + VM_FUEL_USED]
				t1 += 1
				mem64[vm_p + VM_FUEL_USED] = t1
				if t1 >u t0 then
					t0 = mem64[stack + frame.code_base]
					t1 = ip
					t1 -= t0
					mem32[fr + FR_PC] = t1
					t0 = mem64[stack + frame.stack_mem]
					t1 = stk
					t1 -= t0
					t1 >>= 3
					mem32[vm_p + VM_STACK_TOP] = t1
					movi @r0, core.VAL_EXCEPTION
					r1 = 1
					goto .exit
				end
			end

			a0 = mem8[ip]
			ip += 1
			if a0 >=u 32 then
				goto .sync_slow
			end

			// Balanced binary dispatch over hot opcodes 0..31 (max 5 compares)
			if a0 <u 16 then
				if a0 <u 8 then
					if a0 <u 4 then
						// 0..3: OP_GET_LOCAL_0..3
						t1 = mem64[stack + frame.sp_end]
						if stk >=u t1 then
							goto .sync_slow
						end
						t0 = mem64[loc + a0 * 8]
						movi @t1, core.VAL_UNINIT
						if t0 == t1 then
							goto .sync_slow
						end
						mem64[stk] = t0
						stk += 8
						goto .dispatch
					end
					if a0 <u 6 then
						if a0 == 4 then
							goto .op_4
						end
						goto .op_5
					end
					if a0 == 6 then
						goto .op_6
					end
					goto .op_7
				end
				if a0 <u 12 then
					if a0 <u 10 then
						if a0 == 8 then
							goto .op_8
						end
						goto .op_9
					end
					if a0 == 10 then
						goto .op_10
					end
					goto .op_11
				end
				if a0 <u 14 then
					if a0 == 12 then
						goto .op_12
					end
					goto .op_13
				end
				if a0 == 14 then
					goto .op_14
				end
				goto .op_15
			end
			if a0 <u 24 then
				if a0 <u 20 then
					if a0 <u 18 then
						if a0 == 16 then
							goto .op_16
						end
						goto .op_17
					end
					if a0 == 18 then
						goto .op_18
					end
					goto .op_19
				end
				if a0 <u 22 then
					if a0 == 20 then
						goto .op_20
					end
					goto .op_21
				end
				if a0 == 22 then
					goto .op_22
				end
				goto .op_23
			end
			if a0 <u 28 then
				if a0 <u 26 then
					if a0 == 24 then
						goto .op_24
					end
					goto .op_25
				end
				if a0 == 26 then
					goto .op_26
				end
				goto .op_27
			end
			if a0 <u 30 then
				if a0 == 28 then
					goto .op_28
				end
				goto .op_29
			end
			if a0 == 30 then
				goto .op_30
			end
			goto .op_31

		// 4: OP_GET_LOCAL u32
		.op_4:
			t1 = mem64[stack + frame.sp_end]
			if stk >=u t1 then
				goto .sync_slow
			end
			t0 = mem32[ip]
			t1 = mem64[loc + t0 * 8]
			movi @a1, core.VAL_UNINIT
			if t1 == a1 then
				goto .sync_slow
			end
			ip += 4
			mem64[stk] = t1
			stk += 8
			goto .dispatch

		// 5: OP_SET_LOCAL u32
		.op_5:
			t0 = mem32[ip]
			t1 = mem64[loc + t0 * 8]
			movi @a1, core.VAL_UNINIT
			if t1 == a1 then
				goto .sync_slow
			end
			t1 = mem64[stk - 8]
			mem64[loc + t0 * 8] = t1
			ip += 4
			goto .dispatch

		// 6: OP_INC_LOCAL u32
		.op_6:
			t0 = mem32[ip]
			a1 = mem64[loc + t0 * 8]
			t1 := a1
			t1 = ~t1
			t1 >>= 48
			if t1 ~= 5 then
				goto .sync_slow
			end
			a2 = sext32(a1)
			a2 += 1
			t1 = sext32(a2)
			if t1 ~= a2 then
				goto .sync_slow
			end
			a2:32 := a2:32
			movi @t1, core.TAG_INT32
			a2 |= t1
			mem64[loc + t0 * 8] = a2
			ip += 4
			goto .dispatch

		// 7: OP_DEC_LOCAL u32
		.op_7:
			t0 = mem32[ip]
			a1 = mem64[loc + t0 * 8]
			t1 := a1
			t1 = ~t1
			t1 >>= 48
			if t1 ~= 5 then
				goto .sync_slow
			end
			a2 = sext32(a1)
			a2 -= 1
			t1 = sext32(a2)
			if t1 ~= a2 then
				goto .sync_slow
			end
			a2:32 := a2:32
			movi @t1, core.TAG_INT32
			a2 |= t1
			mem64[loc + t0 * 8] = a2
			ip += 4
			goto .dispatch

		// 8: OP_I32 i32
		.op_8:
			t1 = mem64[stack + frame.sp_end]
			if stk >=u t1 then
				goto .sync_slow
			end
			t0 = mem32[ip]
			movi @t1, core.TAG_INT32
			t0 |= t1
			ip += 4
			mem64[stk] = t0
			stk += 8
			goto .dispatch

		// 9: OP_ADD
		.op_9:
			a1 = mem64[stk - 16]
			a2 = mem64[stk - 8]
			movi @t1, core.TAG_INT32
			t0 = a1
			t0 ^= t1
			a3 = a2
			a3 ^= t1
			t0 |= a3
			t0 >>= 32
			if t0 ~= 0 then
				goto .sync_slow
			end
			a1 = sext32(a1)
			a2 = sext32(a2)
			a1 += a2
			t0 = sext32(a1)
			if t0 ~= a1 then
				goto .sync_slow
			end
			a1:32 := a1:32
			a1 |= t1
			mem64[stk - 16] = a1
			stk -= 8
			goto .dispatch

		// 10: OP_SUB
		.op_10:
			a1 = mem64[stk - 16]
			a2 = mem64[stk - 8]
			movi @t1, core.TAG_INT32
			t0 = a1
			t0 ^= t1
			a3 = a2
			a3 ^= t1
			t0 |= a3
			t0 >>= 32
			if t0 ~= 0 then
				goto .sync_slow
			end
			a1 = sext32(a1)
			a2 = sext32(a2)
			a1 -= a2
			t0 = sext32(a1)
			if t0 ~= a1 then
				goto .sync_slow
			end
			a1:32 := a1:32
			a1 |= t1
			mem64[stk - 16] = a1
			stk -= 8
			goto .dispatch

		// 11: OP_MUL
		.op_11:
			a1 = mem64[stk - 16]
			a2 = mem64[stk - 8]
			movi @t1, core.TAG_INT32
			t0 = a1
			t0 ^= t1
			a3 = a2
			a3 ^= t1
			t0 |= a3
			t0 >>= 32
			if t0 ~= 0 then
				goto .sync_slow
			end
			a1 = sext32(a1)
			a2 = sext32(a2)
			a3 = a1
			a3 |= a2
			a1 *= a2
			t0 = sext32(a1)
			if t0 ~= a1 then
				goto .sync_slow
			end
			if a1 == 0 then
				if a3 <s 0 then
					goto .sync_slow
				end
			end
			a1:32 := a1:32
			a1 |= t1
			mem64[stk - 16] = a1
			stk -= 8
			goto .dispatch

		// 12: OP_BITAND
		.op_12:
			a1 = mem64[stk - 16]
			a2 = mem64[stk - 8]
			movi @t1, core.TAG_INT32
			t0 = a1
			t0 ^= t1
			a3 = a2
			a3 ^= t1
			t0 |= a3
			t0 >>= 32
			if t0 ~= 0 then
				goto .sync_slow
			end
			a1 &= a2
			mem64[stk - 16] = a1
			stk -= 8
			goto .dispatch

		// 13: OP_LT
		.op_13:
			a1 = mem64[stk - 16]
			a2 = mem64[stk - 8]
			movi @t1, core.TAG_INT32
			t0 = a1
			t0 ^= t1
			a3 = a2
			a3 ^= t1
			t0 |= a3
			t0 >>= 32
			if t0 ~= 0 then
				goto .sync_slow
			end
			a1 = sext32(a1)
			a2 = sext32(a2)
			if a1 <s a2 then
				movi @t0, core.VAL_TRUE
			else
				movi @t0, core.VAL_FALSE
			end
			mem64[stk - 16] = t0
			stk -= 8
			goto .dispatch

		// 14: OP_LE
		.op_14:
			a1 = mem64[stk - 16]
			a2 = mem64[stk - 8]
			movi @t1, core.TAG_INT32
			t0 = a1
			t0 ^= t1
			a3 = a2
			a3 ^= t1
			t0 |= a3
			t0 >>= 32
			if t0 ~= 0 then
				goto .sync_slow
			end
			a1 = sext32(a1)
			a2 = sext32(a2)
			if a1 <=s a2 then
				movi @t0, core.VAL_TRUE
			else
				movi @t0, core.VAL_FALSE
			end
			mem64[stk - 16] = t0
			stk -= 8
			goto .dispatch

		// 15: OP_GT
		.op_15:
			a1 = mem64[stk - 16]
			a2 = mem64[stk - 8]
			movi @t1, core.TAG_INT32
			t0 = a1
			t0 ^= t1
			a3 = a2
			a3 ^= t1
			t0 |= a3
			t0 >>= 32
			if t0 ~= 0 then
				goto .sync_slow
			end
			a1 = sext32(a1)
			a2 = sext32(a2)
			if a1 >s a2 then
				movi @t0, core.VAL_TRUE
			else
				movi @t0, core.VAL_FALSE
			end
			mem64[stk - 16] = t0
			stk -= 8
			goto .dispatch

		// 16: OP_JMP i32
		.op_16:
			t0 = smem32[ip]
			ip += 4
			ip += t0
			goto .dispatch

		// 17: OP_JMP_FALSE i32
		.op_17:
			a1 = mem64[stk - 8]
			movi @t1, core.VAL_FALSE
			if a1 == t1 then
				goto .op_17_take
			end
			movi @t1, core.VAL_TRUE
			if a1 == t1 then
				goto .op_17_skip
			end
			t0 := a1
			t0 = ~t0
			t0 >>= 48
			if t0 == 5 then
				a1:32 := a1:32
				if a1 == 0 then
					goto .op_17_take
				end
				goto .op_17_skip
			end
			movi @t1, core.VAL_UNDEFINED
			t0 = a1
			t0 ^= t1
			if t0 <=u 1 then
				goto .op_17_take
			end
			goto .sync_slow
		.op_17_take:
			stk -= 8
			t0 = smem32[ip]
			ip += 4
			ip += t0
			goto .dispatch
		.op_17_skip:
			stk -= 8
			ip += 4
			goto .dispatch

		// 18: OP_JMP_TRUE i32
		.op_18:
			a1 = mem64[stk - 8]
			movi @t1, core.VAL_TRUE
			if a1 == t1 then
				goto .op_18_take
			end
			movi @t1, core.VAL_FALSE
			if a1 == t1 then
				goto .op_18_skip
			end
			t0 := a1
			t0 = ~t0
			t0 >>= 48
			if t0 == 5 then
				a1:32 := a1:32
				if a1 ~= 0 then
					goto .op_18_take
				end
				goto .op_18_skip
			end
			movi @t1, core.VAL_UNDEFINED
			t0 = a1
			t0 ^= t1
			if t0 <=u 1 then
				goto .op_18_skip
			end
			goto .sync_slow
		.op_18_take:
			stk -= 8
			t0 = smem32[ip]
			ip += 4
			ip += t0
			goto .dispatch
		.op_18_skip:
			stk -= 8
			ip += 4
			goto .dispatch

		// 19: OP_LT_LOCAL_I32_JF u32, i32, i32
		.op_19:
			t0 = mem32[ip]
			a1 = mem64[loc + t0 * 8]
			t1 := a1
			t1 = ~t1
			t1 >>= 48
			if t1 ~= 5 then
				goto .sync_slow
			end
			a1 = sext32(a1)
			a2 = smem32[ip + 4]
			t1 = smem32[ip + 8]
			ip += 12
			if a1 >=s a2 then
				ip += t1
			end
			goto .dispatch

		// 20: OP_LE_LOCAL_I32_JF u32, i32, i32
		.op_20:
			t0 = mem32[ip]
			a1 = mem64[loc + t0 * 8]
			t1 := a1
			t1 = ~t1
			t1 >>= 48
			if t1 ~= 5 then
				goto .sync_slow
			end
			a1 = sext32(a1)
			a2 = smem32[ip + 4]
			t1 = smem32[ip + 8]
			ip += 12
			if a1 >s a2 then
				ip += t1
			end
			goto .dispatch

		// 21: OP_ADD_LOCAL_I32 u32, i32
		.op_21:
			t1 = mem64[stack + frame.sp_end]
			if stk >=u t1 then
				goto .sync_slow
			end
			t0 = mem32[ip]
			a1 = mem64[loc + t0 * 8]
			t1 := a1
			t1 = ~t1
			t1 >>= 48
			if t1 ~= 5 then
				goto .sync_slow
			end
			a1 = sext32(a1)
			a2 = smem32[ip + 4]
			a1 += a2
			t1 = sext32(a1)
			if t1 ~= a1 then
				goto .sync_slow
			end
			a1:32 := a1:32
			movi @t1, core.TAG_INT32
			a1 |= t1
			ip += 8
			mem64[stk] = a1
			stk += 8
			goto .dispatch

		// 22: OP_CALL u32
		.op_22:
			a1 = mem32[ip]
			t0 = a1
			t0 <<= 3
			t1 = stk
			t1 -= t0
			a2 = mem64[t1 - 8]
			t0 := a2
			t0 = ~t0
			t0 >>= 48
			if t0 ~= 1 then
				goto .sync_slow
			end
			a2 <<= 16
			a2 >>= 16
			t0 = mem32[a2 + OBJ_GC_AUX]
			if t0 ~= core.CLS_FUNCTION then
				goto .sync_slow
			end
			a3 = mem64[a2 + OBJ_AUX_PTR]
			if a3 == 0 then
				goto .sync_slow
			end
			t0 = mem64[a3 + FD_PROTO]
			mem64[stack + frame.call_fn] = a2
			mem64[stack + frame.call_argp] = t1
			a0 = mem32[t0 + PR_FLAGS]
			a2 = PROTO_SLOW_MASK
			a2 &= a0
			if a2 ~= 0 then
				goto .op_22_slow
			end
			a2 = mem32[vm_p + VM_FRAME_TOP]
			t1 = mem32[vm_p + VM_FRAME_CAP]
			if a2 >=u t1 then
				goto .op_22_slow
			end
			t1 = mem32[vm_p + VM_MAX_CALL_DEPTH]
			if t1 ~= 0 then
				if a2 >=u t1 then
					goto .op_22_slow
				end
			end
			a2 = mem32[t0 + PR_LOCAL_COUNT]
			a2 <<= 3
			a2 += stk
			mem64[stack + frame.call_newsp] = a2
			t1 = a2
			t1 += 512
			a2 = mem64[stack + frame.sp_end]
			if t1 >u a2 then
				goto .op_22_slow
			end
			// Resolve eff_this into a2
			t1 = mem64[stack + frame.call_argp]
			a2 = mem64[t1 - 16]
			t1 = a0
			t1 &= core.PROTO_ARROW
			if t1 ~= 0 then
				a2 = mem64[a3 + FD_BOUND_THIS]
			else
				t1 = a0
				t1 &= core.PROTO_STRICT
				if t1 == 0 then
					movi @t1, core.VAL_UNDEFINED
					t1 ^= a2
					if t1 <=u 1 then
						a2 = mem64[vm_p + VM_GLOBAL_OBJ]
						movi @t1, core.TAG_OBJECT
						a2 |= t1
					else
						t1 := a2
						t1 = ~t1
						t1 >>= 48
						if t1 ~= 1 then
							goto .op_22_slow
						end
					end
				end
			end
			// Point of no return: save caller pc, push new frame in place
			t1 = mem64[stack + frame.code_base]
			ip += 4
			ip -= t1
			mem32[fr + FR_PC] = ip
			fr += 88
			t1 = mem64[stack + frame.call_fn]
			mem64[fr + FR_FUNC] = t1
			mem64[fr + FR_PROTO] = t0
			t1 = mem64[a3 + FD_ENV]
			mem64[fr + FR_ENV] = t1
			mem64[fr + FR_THIS_VAL] = a2
			movi @t1, core.VAL_UNDEFINED
			mem64[fr + FR_NEW_TARGET] = t1
			a2 = 0
			mem64[fr + FR_ARGS_OBJ] = a2
			mem32[fr + FR_PC] = a2
			mem32[fr + FR_FLAGS] = a2
			mem32[fr + FR_ENV_DEPTH] = a2
			mem32[fr + FR_PAD_L] = a2
			a2 = mem32[vm_p + VM_COMP_TOP]
			mem32[fr + FR_COMPLETION_SP] = a2
			mem32[fr + FR_ARGC] = a1
			a2 = mem64[stack + frame.stack_mem]
			a3 = stk
			a3 -= a2
			a3 >>= 3
			mem32[fr + FR_LOCAL_BASE] = a3
			a3 -= a1
			mem32[fr + FR_ARG_BASE] = a3
			a3 -= 2
			mem32[fr + FR_CALL_BASE] = a3
			a3 = mem64[stack + frame.call_newsp]
			a3 -= a2
			a3 >>= 3
			mem32[fr + FR_STACK_BASE] = a3
			a2 = mem32[vm_p + VM_FRAME_TOP]
			a2 += 1
			mem32[vm_p + VM_FRAME_TOP] = a2
			pr := t0
			loc := stk
			// Copy fast params and fill remaining locals with VAL_UNDEFINED (in t1)
			a2 = mem64[stack + frame.call_newsp]
			a3 = a0
			a3 &= core.PROTO_FAST_PARAMS
			if a3 ~= 0 then
				a3 = mem32[pr + PR_PARAM_COUNT]
				if a1 <u a3 then
					a3 := a1
				end
				a0 = mem64[stack + frame.call_argp]
				while a3 ~= 0 do
					t0 = mem64[a0]
					mem64[stk] = t0
					a0 += 8
					stk += 8
					a3 -= 1
				end
			end
			while stk <u a2 do
				mem64[stk] = t1
				stk += 8
			end
			ip = mem64[pr + PR_CODE]
			mem64[stack + frame.code_base] = ip
			goto .dispatch
		.op_22_slow:
			a0 = 22
			goto .sync_slow

		// 23: OP_RETURN
		.op_23:
			t0 = mem32[fr + FR_FLAGS]
			if t0 ~= 0 then
				goto .sync_slow
			end
			t0 = mem32[pr + PR_HANDLER_LEN]
			if t0 ~= 0 then
				goto .sync_slow
			end
			t0 = mem32[vm_p + VM_COMP_TOP]
			t1 = mem32[fr + FR_COMPLETION_SP]
			if t0 ~= t1 then
				goto .sync_slow
			end
			a1 = mem64[stk - 8]
			t0 = mem32[fr + FR_CALL_BASE]
			t1 = mem32[vm_p + VM_FRAME_TOP]
			t1 -= 1
			mem32[vm_p + VM_FRAME_TOP] = t1
			a2 = mem64[stack + frame.stop_depth]
			if t1 <=u a2 then
				mem32[vm_p + VM_STACK_TOP] = t0
				r0 := a1
				r1 = 0
				goto .exit
			end
			a2 = mem64[stack + frame.stack_mem]
			t0 <<= 3
			stk = a2
			stk += t0
			mem64[stk] = a1
			stk += 8
			fr -= 88
			pr = mem64[fr + FR_PROTO]
			t0 = mem64[pr + PR_CODE]
			mem64[stack + frame.code_base] = t0
			t1 = mem32[fr + FR_PC]
			ip = t0
			ip += t1
			t1 = mem32[fr + FR_LOCAL_BASE]
			t1 <<= 3
			loc = a2
			loc += t1
			goto .dispatch

		// 24: OP_GET_ELEM
		.op_24:
			a1 = mem64[stk - 16]
			a2 = mem64[stk - 8]
			t0 := a1
			t0 = ~t0
			t0 >>= 48
			if t0 ~= 1 then
				goto .sync_slow
			end
			t0 := a2
			t0 = ~t0
			t0 >>= 48
			if t0 ~= 5 then
				goto .sync_slow
			end
			a2 = sext32(a2)
			if a2 <s 0 then
				goto .sync_slow
			end
			a1 <<= 16
			a1 >>= 16
			a3 = mem32[a1 + OBJ_GC_AUX]
			if a3 == core.CLS_ARRAY then
				t0 = mem32[a1 + OBJ_ELEM_LEN]
				if a2 >=u t0 then
					goto .sync_slow
				end
				t1 = mem64[a1 + OBJ_ELEMS]
				t0 = mem64[t1 + a2 * 8]
				movi @t1, core.VAL_HOLE
				if t0 == t1 then
					goto .sync_slow
				end
				mem64[stk - 16] = t0
				stk -= 8
				goto .dispatch
			end
			if a3 == core.CLS_TYPEDARRAY then
				t0 = mem32[a1 + OBJ_ARRAY_LENGTH]
				if a2 >=u t0 then
					goto .sync_slow
				end
				t0 = mem64[a1 + OBJ_AUX_PTR]
				if t0 == 0 then
					goto .sync_slow
				end
				t0 = mem64[t0 + OBJ_AUX_PTR]
				if t0 == 0 then
					goto .sync_slow
				end
				t1 = mem32[t0 + ABD_DETACHED]
				if t1 ~= 0 then
					goto .sync_slow
				end
				a3 = mem32[a1 + OBJ_PRIV_AUX]
				t1 = mem32[a1 + OBJ_ELEM_CAP]
				if a3 == bbin.TA_U8 then
					t1 += a2
					a3 = mem64[t0 + ABD_BYTE_LEN]
					if t1 >=u a3 then
						goto .sync_slow
					end
					a3 = mem64[t0 + ABD_BYTES]
					t0 = mem8[a3 + t1]
					movi @t1, core.TAG_INT32
					t0 |= t1
					mem64[stk - 16] = t0
					stk -= 8
					goto .dispatch
				end
				if a3 == bbin.TA_I32 then
					a2 <<= 2
					t1 += a2
					a2 = t1
					a2 += 4
					a3 = mem64[t0 + ABD_BYTE_LEN]
					if a2 >u a3 then
						goto .sync_slow
					end
					a3 = mem64[t0 + ABD_BYTES]
					t0 = mem32[a3 + t1]
					movi @t1, core.TAG_INT32
					t0 |= t1
					mem64[stk - 16] = t0
					stk -= 8
					goto .dispatch
				end
			end
			goto .sync_slow

		// 25: OP_SET_ELEM u8
		.op_25:
			a1 = mem64[stk - 24]
			a2 = mem64[stk - 16]
			t0 := a1
			t0 = ~t0
			t0 >>= 48
			if t0 ~= 1 then
				goto .sync_slow
			end
			t0 := a2
			t0 = ~t0
			t0 >>= 48
			if t0 ~= 5 then
				goto .sync_slow
			end
			a2 = sext32(a2)
			if a2 <s 0 then
				goto .sync_slow
			end
			a1 <<= 16
			a1 >>= 16
			a3 = mem32[a1 + OBJ_GC_AUX]
			if a3 == core.CLS_ARRAY then
				t0 = mem16[a1 + OBJ_GC_FLAGS]
				t0 &= core.OBJ_FLAG_EXTENSIBLE
				if t0 == 0 then
					goto .sync_slow
				end
				t0 = mem32[a1 + OBJ_ELEM_LEN]
				if a2 >=u t0 then
					goto .sync_slow
				end
				t1 = mem64[a1 + OBJ_ELEMS]
				t0 = mem64[t1 + a2 * 8]
				movi @a3, core.VAL_HOLE
				if t0 == a3 then
					goto .sync_slow
				end
				t0 = mem64[stk - 8]
				mem64[t1 + a2 * 8] = t0
				mem64[stk - 24] = t0
				stk -= 16
				ip += 1
				goto .dispatch
			end
			if a3 == core.CLS_TYPEDARRAY then
				a3 = mem64[stk - 8]
				t0 := a3
				t0 = ~t0
				t0 >>= 48
				if t0 ~= 5 then
					goto .sync_slow
				end
				t0 = mem32[a1 + OBJ_ARRAY_LENGTH]
				if a2 >=u t0 then
					goto .sync_slow
				end
				t0 = mem64[a1 + OBJ_AUX_PTR]
				if t0 == 0 then
					goto .sync_slow
				end
				t0 = mem64[t0 + OBJ_AUX_PTR]
				if t0 == 0 then
					goto .sync_slow
				end
				t1 = mem32[t0 + ABD_DETACHED]
				if t1 ~= 0 then
					goto .sync_slow
				end
				t1 = mem32[a1 + OBJ_PRIV_AUX]
				if t1 == bbin.TA_U8 then
					t1 = mem32[a1 + OBJ_ELEM_CAP]
					t1 += a2
					a2 = mem64[t0 + ABD_BYTE_LEN]
					if t1 >=u a2 then
						goto .sync_slow
					end
					a2 = mem64[t0 + ABD_BYTES]
					mem8[a2 + t1] = a3
					mem64[stk - 24] = a3
					stk -= 16
					ip += 1
					goto .dispatch
				end
				if t1 == bbin.TA_I32 then
					t1 = mem32[a1 + OBJ_ELEM_CAP]
					a2 <<= 2
					t1 += a2
					a2 = t1
					a2 += 4
					a1 = mem64[t0 + ABD_BYTE_LEN]
					if a2 >u a1 then
						goto .sync_slow
					end
					a2 = mem64[t0 + ABD_BYTES]
					mem32[a2 + t1] = a3
					mem64[stk - 24] = a3
					stk -= 16
					ip += 1
					goto .dispatch
				end
			end
			goto .sync_slow

		// 26: OP_GET_PROP u32, u16
		.op_26:
			a1 = mem64[stk - 8]
			t0 := a1
			t0 = ~t0
			t0 >>= 48
			if t0 ~= 1 then
				goto .sync_slow
			end
			a1 <<= 16
			a1 >>= 16
			a2 = mem32[a1 + OBJ_GC_AUX]
			if a2 == core.CLS_PROXY then
				goto .sync_slow
			end
			if a2 == core.CLS_ARGUMENTS then
				goto .sync_slow
			end
			t0 = mem32[ip]
			t1 = mem64[pr + PR_CONSTS]
			a3 = mem64[t1 + t0 * 8]
			// Fast path for Array .length
			if a2 == core.CLS_ARRAY then
				t0 := a3
				t0 = ~t0
				t0 >>= 48
				if t0 == 4 then
					t0 = a3
					t0 <<= 16
					t0 >>= 16
					t1 = mem16[t0 + OBJ_GC_FLAGS]
					t1 &= core.STR_FLAG_UTF16
					if t1 == 0 then
						t1 = mem32[t0 + STR_LEN]
						if t1 == 6 then
							t0 = mem64[t0 + STR_DATA]
							t1 = mem32[t0]
							movi @a2, 0x676E656C
							if t1 == a2 then
								t1 = mem16[t0 + 4]
								movi @a2, 0x6874
								if t1 == a2 then
									t0 = mem32[a1 + OBJ_ARRAY_LENGTH]
									movi @t1, 0x7FFFFFFF
									if t0 <=u t1 then
										movi @t1, core.TAG_INT32
										t0 |= t1
										mem64[stk - 8] = t0
										ip += 6
										goto .dispatch
									end
									goto .sync_slow
								end
							end
						end
					end
				end
			end
			t0 = mem16[ip + 4]
			a2 = 0xFFFF
			if t0 == a2 then
				goto .sync_slow
			end
			t1 = mem64[pr + PR_IC_SLOTS]
			if t1 == 0 then
				goto .sync_slow
			end
			t0 = mem16[t1 + t0 * 2]
			if t0 == a2 then
				goto .sync_slow
			end
			t1 = mem32[a1 + OBJ_PROP_LEN]
			if t0 >=u t1 then
				goto .sync_slow
			end
			t0 <<= 5
			t1 = mem64[a1 + OBJ_PROPS]
			t1 += t0
			t0 = mem64[t1 + PE_KEY]
			if t0 ~= a3 then
				goto .sync_slow
			end
			t0 = mem32[t1 + PE_ATTRS]
			a2 = ATTR_GET_REJECT
			t0 &= a2
			if t0 ~= 0 then
				goto .sync_slow
			end
			t0 = mem64[t1 + PE_VAL]
			mem64[stk - 8] = t0
			ip += 6
			goto .dispatch

		// 27: OP_SET_PROP u32, u8, u16
		.op_27:
			a1 = mem64[stk - 16]
			t0 := a1
			t0 = ~t0
			t0 >>= 48
			if t0 ~= 1 then
				goto .sync_slow
			end
			a1 <<= 16
			a1 >>= 16
			a2 = mem32[a1 + OBJ_GC_AUX]
			if a2 == core.CLS_PROXY then
				goto .sync_slow
			end
			if a2 == core.CLS_ARGUMENTS then
				goto .sync_slow
			end
			t0 = mem16[ip + 5]
			a2 = 0xFFFF
			if t0 == a2 then
				goto .sync_slow
			end
			t1 = mem64[pr + PR_IC_SLOTS]
			if t1 == 0 then
				goto .sync_slow
			end
			t0 = mem16[t1 + t0 * 2]
			if t0 == a2 then
				goto .sync_slow
			end
			t1 = mem32[a1 + OBJ_PROP_LEN]
			if t0 >=u t1 then
				goto .sync_slow
			end
			t0 <<= 5
			t1 = mem64[a1 + OBJ_PROPS]
			t1 += t0
			t0 = mem32[ip]
			a2 = mem64[pr + PR_CONSTS]
			a3 = mem64[a2 + t0 * 8]
			t0 = mem64[t1 + PE_KEY]
			if t0 ~= a3 then
				goto .sync_slow
			end
			t0 = mem32[t1 + PE_ATTRS]
			a2 = ATTR_SET_MASK
			t0 &= a2
			if t0 ~= core.ATTR_WRITABLE then
				goto .sync_slow
			end
			t0 = mem64[stk - 8]
			mem64[t1 + PE_VAL] = t0
			mem64[stk - 16] = t0
			stk -= 8
			ip += 7
			goto .dispatch

		// 28: OP_GET_VAR u32, u16
		.op_28:
			t1 = mem64[stack + frame.sp_end]
			if stk >=u t1 then
				goto .sync_slow
			end
			a1 = mem64[fr + FR_ENV]
			a2 = mem64[vm_p + VM_GLOBAL_ENV]
			if a1 ~= a2 then
				goto .sync_slow
			end
			t0 = mem32[ip]
			a3 = mem64[pr + PR_CONSTS]
			a3 = mem64[a3 + t0 * 8]
			// Check global_env lexical bindings first (handles top-level let/const directly!)
			a2 = mem32[a1 + ENV_SLOT_COUNT]
			if a2 ~= 0 then
				t1 = a3
				t1 <<= 16
				t1 >>= 16
				a0 = mem64[a1 + ENV_NAMES]
				t0 = 0
				while t0 <u a2 do
					a3 = mem64[a0 + t0 * 8]
					if a3 == t1 then
						a0 = mem64[a1 + ENV_SLOTS]
						t0 = mem64[a0 + t0 * 8]
						movi @t1, core.VAL_UNINIT
						if t0 == t1 then
							goto .op_28_slow
						end
						mem64[stk] = t0
						stk += 8
						ip += 6
						goto .dispatch
					end
					if a3 ~= 0 then
						a3 = mem32[a3 + STR_HASH]
						mem64[stack + frame.save_op] = t0
						t0 = mem32[t1 + STR_HASH]
						if a3 == t0 then
							goto .op_28_slow
						end
						t0 = mem64[stack + frame.save_op]
					end
					t0 += 1
				end
				// Restore a3 = key_val (consts[kc])
				t0 = mem32[ip]
				a3 = mem64[pr + PR_CONSTS]
				a3 = mem64[a3 + t0 * 8]
			end
			t0 = mem16[ip + 4]
			a2 = 0xFFFF
			if t0 == a2 then
				goto .op_28_slow
			end
			t1 = mem64[pr + PR_IC_SLOTS]
			if t1 == 0 then
				goto .op_28_slow
			end
			t0 = mem16[t1 + t0 * 2]
			if t0 == a2 then
				goto .op_28_slow
			end
			a1 = mem64[vm_p + VM_GLOBAL_OBJ]
			if a1 == 0 then
				goto .op_28_slow
			end
			t1 = mem32[a1 + OBJ_PROP_LEN]
			if t0 >=u t1 then
				goto .op_28_slow
			end
			t0 <<= 5
			t1 = mem64[a1 + OBJ_PROPS]
			t1 += t0
			t0 = mem64[t1 + PE_KEY]
			if t0 ~= a3 then
				goto .op_28_slow
			end
			t0 = mem32[t1 + PE_ATTRS]
			a2 = ATTR_GET_REJECT
			t0 &= a2
			if t0 ~= 0 then
				goto .op_28_slow
			end
			t0 = mem64[t1 + PE_VAL]
			mem64[stk] = t0
			stk += 8
			ip += 6
			goto .dispatch
		.op_28_slow:
			a0 = 28
			goto .sync_slow

		// 29: OP_CONST u32
		.op_29:
			t1 = mem64[stack + frame.sp_end]
			if stk >=u t1 then
				goto .sync_slow
			end
			t0 = mem32[ip]
			t1 = mem64[pr + PR_CONSTS]
			t0 = mem64[t1 + t0 * 8]
			ip += 4
			mem64[stk] = t0
			stk += 8
			goto .dispatch

		// 30: OP_POP
		.op_30:
			stk -= 8
			goto .dispatch

		// 31: OP_DUP
		.op_31:
			t1 = mem64[stack + frame.sp_end]
			if stk >=u t1 then
				goto .sync_slow
			end
			t0 = mem64[stk - 8]
			mem64[stk] = t0
			stk += 8
			goto .dispatch

		.sync_slow:
			mem64[stack + frame.save_op] = a0
			t0 = mem64[stack + frame.code_base]
			t1 = ip
			t1 -= t0
			mem32[fr + FR_PC] = t1
			t0 = mem64[stack + frame.stack_mem]
			t1 = stk
			t1 -= t0
			t1 >>= 3
			mem32[vm_p + VM_STACK_TOP] = t1
			a0 := vm_p
			a1 = mem64[stack + frame.save_op]
			a2 = mem64[stack + frame.stop_depth]
			invoke vm.vm_exec_slow_step
			if r1 ~= 0 then
				r1 -= 1
				goto .exit
			end
			goto .reload_state

		.exit:
		end
		ret
	end

end
