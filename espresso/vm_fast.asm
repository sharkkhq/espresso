// espresso/vm_fast.asm — Dual-Arch Threaded Jump-Table Register-Pinned Fast-Path Interpreter
// 100% PIC, strict-W^X (`region rodata` relative dword jump table), 6-ABI contract-proven.

module_version 1, 0, 0

import "espresso/core.asm" as core
import "espresso/comp.asm" as comp
import "espresso/builtin_bin.asm" as bbin
import "espresso/vm.asm" as vm
import "espresso/jit.asm" as jit
import "espresso/jit_tramp.asm" as jtramp

assert core.JsCallFrame.SIZE == 88
assert core.PropEntry.SIZE == 32
assert core.PropIC.SIZE == 40
assert core.JsObject.SIZE == 80
assert core.VmState.SIZE <= 768

// Opcode number assertions matching vmf_jt layout
assert comp.OP_GET_LOCAL_0 == 0
assert comp.OP_GET_LOCAL_1 == 1
assert comp.OP_GET_LOCAL_2 == 2
assert comp.OP_GET_LOCAL_3 == 3
assert comp.OP_GET_LOCAL == 4
assert comp.OP_SET_LOCAL == 5
assert comp.OP_INC_LOCAL == 6
assert comp.OP_DEC_LOCAL == 7
assert comp.OP_I32 == 8
assert comp.OP_ADD == 9
assert comp.OP_SUB == 10
assert comp.OP_MUL == 11
assert comp.OP_BITAND == 12
assert comp.OP_LT == 13
assert comp.OP_LE == 14
assert comp.OP_GT == 15
assert comp.OP_JMP == 16
assert comp.OP_JMP_FALSE == 17
assert comp.OP_JMP_TRUE == 18
assert comp.OP_LT_LOCAL_I32_JF == 19
assert comp.OP_LE_LOCAL_I32_JF == 20
assert comp.OP_ADD_LOCAL_I32 == 21
assert comp.OP_CALL == 22
assert comp.OP_RETURN == 23
assert comp.OP_GET_ELEM == 24
assert comp.OP_SET_ELEM == 25
assert comp.OP_GET_PROP == 26
assert comp.OP_SET_PROP == 27
assert comp.OP_GET_VAR == 28
assert comp.OP_CONST == 29
assert comp.OP_POP == 30
assert comp.OP_DUP == 31
assert comp.OP_UNDEF == 33
assert comp.OP_NULL == 34
assert comp.OP_TRUE == 35
assert comp.OP_FALSE == 36
assert comp.OP_THIS == 38
assert comp.OP_SET_VAR == 52
assert comp.OP_INIT_LOCAL == 55
assert comp.OP_UNINIT_LOCAL == 56
assert comp.OP_DIV == 76
assert comp.OP_NEG == 79
assert comp.OP_NOT == 82
assert comp.OP_BITOR == 85
assert comp.OP_BITXOR == 86
assert comp.OP_SHL == 87
assert comp.OP_SHR == 88
assert comp.OP_USHR == 89
assert comp.OP_SEQ == 92
assert comp.OP_SNE == 93
assert comp.OP_GE == 94
assert comp.OP_SWITCH_I32 == 171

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
VM_PROTO_EPOCH    = core.VmState.proto_epoch
VM_JIT            = core.VmState.jit
VM_CUR_REALM      = core.VmState.cur_realm
VM_TIMER_ST       = core.VmState.timer_st
TS_ASCII_CHARS    = core.TimerState.ascii_chars
TS_EVAL_VAR_EPOCH = core.TimerState.eval_var_epoch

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
PR_IC_LEN         = core.JsProto.ic_len
PR_JIT_BASE       = core.JsProto.jit_base
PR_JIT_CODE       = core.JsProto.jit_code
PR_HOT_COUNT      = core.JsProto.hot_count
PR_DEOPT_COUNT    = core.JsProto.deopt_count
PR_SW_DATA        = core.JsProto.sw_data
JIT_THRESHOLD     = jit.JitState.threshold

// JsFuncData field offsets
FD_PROTO          = core.JsFuncData.proto
FD_ENV            = core.JsFuncData.env
FD_BOUND_THIS     = core.JsFuncData.bound_this
FD_BOUND_FN       = core.JsFuncData.bound_fn
FD_REALM          = core.JsFuncData.realm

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
OBJ_SHAPE_ID      = core.JsObject.shape_id

// PropIC field offsets
PIC_SHAPES        = core.PropIC.shapes
PIC_SLOTS         = core.PropIC.slots
PIC_PROTO_EPOCH   = core.PropIC.proto_epoch
PIC_PROTO_VAL     = core.PropIC.proto_val

// PropEntry field offsets
PE_KEY            = core.PropEntry.key
PE_VAL            = core.PropEntry.val
PE_ATTRS          = core.PropEntry.attrs

// JsArrayBufData field offsets
ABD_BYTES         = core.JsArrayBufData.bytes
ABD_BYTE_LEN      = core.JsArrayBufData.byte_len
ABD_DETACHED      = core.JsArrayBufData.detached

// JsEnv / JsString field offsets
ENV_PARENT        = core.JsEnv.parent
ENV_SLOTS         = core.JsEnv.slots
ENV_NAMES         = core.JsEnv.names
ENV_WITH_OBJ      = core.JsEnv.with_obj
ENV_SLOT_COUNT    = core.JsEnv.slot_count
ENV_SLOT_FLAGS    = core.JsEnv.slot_flags
STR_LEN           = core.JsString.len
STR_HASH          = core.JsString.hash
STR_DATA          = core.JsString.data

// Bitmask constants
PROTO_SLOW_MASK   = core.PROTO_GENERATOR | core.PROTO_ASYNC | core.PROTO_CLASS_CTOR | core.PROTO_USES_ARGS | core.PROTO_NEEDS_ENV | core.PROTO_LAZY
ATTR_GET_REJECT   = core.ATTR_ACCESSOR | core.ATTR_DELETED | core.ATTR_PRIVATE
ATTR_SET_MASK     = core.ATTR_ACCESSOR | core.ATTR_DELETED | core.ATTR_PRIVATE | core.ATTR_WRITABLE

assert PROTO_SLOW_MASK == 0x8E0C
assert ATTR_GET_REJECT == 56
assert ATTR_SET_MASK == 57

contract vm_fast_run
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0, abi.ret1
	clobbers  abi.volatile, flags
	stack_max 256
	stack_net 0
end

region rodata, align=4
end

// 100% PIC-safe, strict-W^X, same-section 256-entry read-only relative jump table (0..255)
// Placed in read-only `region text` so `dword (vmf_op_N - vmf_jt)` is a same-section constant
// in BOTH flat binaries (`cli/espresso.asm`) AND ELF64 relocatable objects (`tests/exe_smoke.asm` / EXE1).
region text, align=16
vmf_jt:
	// 0..31: Core hot opcodes
	dword (vmf_op_0 - vmf_jt)
	dword (vmf_op_1 - vmf_jt)
	dword (vmf_op_2 - vmf_jt)
	dword (vmf_op_3 - vmf_jt)
	dword (vmf_op_4 - vmf_jt)
	dword (vmf_op_5 - vmf_jt)
	dword (vmf_op_6 - vmf_jt)
	dword (vmf_op_7 - vmf_jt)
	dword (vmf_op_8 - vmf_jt)
	dword (vmf_op_9 - vmf_jt)
	dword (vmf_op_10 - vmf_jt)
	dword (vmf_op_11 - vmf_jt)
	dword (vmf_op_12 - vmf_jt)
	dword (vmf_op_13 - vmf_jt)
	dword (vmf_op_14 - vmf_jt)
	dword (vmf_op_15 - vmf_jt)
	dword (vmf_op_16 - vmf_jt)
	dword (vmf_op_17 - vmf_jt)
	dword (vmf_op_18 - vmf_jt)
	dword (vmf_op_19 - vmf_jt)
	dword (vmf_op_20 - vmf_jt)
	dword (vmf_op_21 - vmf_jt)
	dword (vmf_op_22 - vmf_jt)
	dword (vmf_op_23 - vmf_jt)
	dword (vmf_op_24 - vmf_jt)
	dword (vmf_op_25 - vmf_jt)
	dword (vmf_op_26 - vmf_jt)
	dword (vmf_op_27 - vmf_jt)
	dword (vmf_op_28 - vmf_jt)
	dword (vmf_op_29 - vmf_jt)
	dword (vmf_op_30 - vmf_jt)
	dword (vmf_op_31 - vmf_jt)
	// 32: OP_NOP (slow)
	dword (vmf_slow - vmf_jt)
	// 33..36: Literal pushes (UNDEF, NULL, TRUE, FALSE)
	dword (vmf_op_33 - vmf_jt)
	dword (vmf_op_34 - vmf_jt)
	dword (vmf_op_35 - vmf_jt)
	dword (vmf_op_36 - vmf_jt)
	// 37: slow, 38: OP_THIS, 39..51: slow (13 entries)
	dword (vmf_slow - vmf_jt)
	dword (vmf_op_38 - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	// 52: OP_SET_VAR
	dword (vmf_op_52 - vmf_jt)
	// 53..54: Slow path (2 entries)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	// 55..56: OP_INIT_LOCAL, OP_UNINIT_LOCAL
	dword (vmf_op_55 - vmf_jt)
	dword (vmf_op_56 - vmf_jt)
	// 57..75: Slow path (19 entries)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	// 76: OP_DIV, 77..78: slow, 79: OP_NEG, 80..81: slow, 82: OP_NOT, 83..84: slow
	dword (vmf_op_76 - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_op_79 - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_op_82 - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	// 85..89: Bitwise / shift fast paths (BITOR, BITXOR, SHL, SHR, USHR)
	dword (vmf_op_85 - vmf_jt)
	dword (vmf_op_86 - vmf_jt)
	dword (vmf_op_87 - vmf_jt)
	dword (vmf_op_88 - vmf_jt)
	dword (vmf_op_89 - vmf_jt)
	// 90..91: OP_EQ, OP_NE (slow)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	// 92..94: Strict equality & GE (SEQ, SNE, GE)
	dword (vmf_op_92 - vmf_jt)
	dword (vmf_op_93 - vmf_jt)
	dword (vmf_op_94 - vmf_jt)
	// 95..255: Slow path (161 entries)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_op_171 - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
	dword (vmf_slow - vmf_jt)
vmf_jt_end:

assert (vmf_jt_end - vmf_jt) == 1024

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

		frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, abi.s5, locals(stop_depth: u64, code_base: u64, stack_mem: u64, sp_end: u64, save_op: u64, save_ft: u64, _save_pad: u64, call_fn: u64, call_argp: u64, call_newsp: u64, save_fp: u8[32]), align 16
			if_arch x86
				movdqu [rsp + frame.save_fp], xmm0
				movdqu [rsp + frame.save_fp + 16], xmm1
			elseif_arch aarch64
				stp q0, q1, [sp, #frame.save_fp]
			end
			vm_p := a0
			t0:32 := a1:32
			mem64[stack + frame.stop_depth] = t0

			// Native-to-JIT Callback Entry (ONLY on initial entry or new frame push, BEFORE vmf_reload so deopt at pc==0 never loops!)
		vmf_check_entry_jit:
			t0 = mem32[vm_p + VM_FRAME_TOP]
			t1 = mem64[stack + frame.stop_depth]
			if t0 <=u t1 then
				movi @r0, core.VAL_UNDEFINED
				r1 = 0
				goto vmf_exit
			end
			t0 -= 1
			t1 = 88
			t0 *= t1
			fr = mem64[vm_p + VM_FRAMES]
			fr += t0
			pr = mem64[fr + FR_PROTO]
			t0 = mem32[fr + FR_PC]
			t1 = mem32[fr + FR_FLAGS]
			t1 >>= 1 // allow FR_IS_CTOR (1), reject all other frame flags
			t0 |= t1
			if t0 == 0 then
				t0 = mem64[fr + FR_FUNC]
				if t0 ~= 0 then
					a1 = mem64[pr + PR_JIT_CODE]
					if a1 ~= 0 then
						goto .vmf_entry_jit
					end
					t0 = mem64[vm_p + VM_JIT]
					if t0 ~= 0 then
						a2 = mem32[pr + PR_FLAGS]
						a3 = core.PROTO_GENERATOR | core.PROTO_ASYNC | core.PROTO_DERIVED_CTOR | core.PROTO_JIT_SKIP
						a2 &= a3
						if a2 == 0 then
							a3 = mem32[pr + PR_HOT_COUNT]
							a3 += 1
							mem32[pr + PR_HOT_COUNT] = a3
							t1 = mem32[t0 + JIT_THRESHOLD]
							if a3 >=u t1 then
								a0 := vm_p
								a1 := pr
								invoke jit.jit_try_compile
								if r0 ~= 0 then
									a1 := r0
									goto .vmf_entry_jit
								end
							end
						end
					end
				end
			end
			goto vmf_load_rest

		.vmf_entry_jit:
			// Inline VM_FUEL_LIMIT check before entering jit_enter (prevents leaf callbacks bypassing --fuel!)
			t0 = mem64[vm_p + VM_FUEL_LIMIT]
			if t0 ~= 0 then
				t1 = mem64[vm_p + VM_FUEL_USED]
				t1 += 1
				mem64[vm_p + VM_FUEL_USED] = t1
				if t1 >u t0 then
					movi @r0, core.VAL_EXCEPTION
					r1 = 1
					goto vmf_exit
				end
			end
			a0 := vm_p
			a2 = 0
			invoke jtramp.jit_enter
			goto vmf_jit_handle_ret

		vmf_reload:
			t0 = mem32[vm_p + VM_FRAME_TOP]
			t1 = mem64[stack + frame.stop_depth]
			if t0 <=u t1 then
				movi @r0, core.VAL_UNDEFINED
				r1 = 0
				goto vmf_exit
			end
			t0 -= 1
			t1 = 88
			t0 *= t1
			fr = mem64[vm_p + VM_FRAMES]
			fr += t0
			pr = mem64[fr + FR_PROTO]
		vmf_load_rest:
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

		vmf_dispatch_fuel:
			// Fuel check at reload_state and control-flow opcodes (0 = unlimited)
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
					goto vmf_exit
				end
			end
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 0: OP_GET_LOCAL_0
		vmf_op_0:
			t1 = mem64[stack + frame.sp_end]
			if stk >=u t1 then
				goto vmf_slow
			end
			t0 = mem64[loc]
			movi @t1, core.VAL_UNINIT
			if t0 == t1 then
				goto vmf_slow
			end
			mem64[stk] = t0
			stk += 8
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 1: OP_GET_LOCAL_1
		vmf_op_1:
			t1 = mem64[stack + frame.sp_end]
			if stk >=u t1 then
				goto vmf_slow
			end
			t0 = mem64[loc + 8]
			movi @t1, core.VAL_UNINIT
			if t0 == t1 then
				goto vmf_slow
			end
			mem64[stk] = t0
			stk += 8
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 2: OP_GET_LOCAL_2
		vmf_op_2:
			t1 = mem64[stack + frame.sp_end]
			if stk >=u t1 then
				goto vmf_slow
			end
			t0 = mem64[loc + 16]
			movi @t1, core.VAL_UNINIT
			if t0 == t1 then
				goto vmf_slow
			end
			mem64[stk] = t0
			stk += 8
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 3: OP_GET_LOCAL_3
		vmf_op_3:
			t1 = mem64[stack + frame.sp_end]
			if stk >=u t1 then
				goto vmf_slow
			end
			t0 = mem64[loc + 24]
			movi @t1, core.VAL_UNINIT
			if t0 == t1 then
				goto vmf_slow
			end
			mem64[stk] = t0
			stk += 8
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 4: OP_GET_LOCAL u32
		vmf_op_4:
			t1 = mem64[stack + frame.sp_end]
			if stk >=u t1 then
				goto vmf_slow
			end
			t0 = mem32[ip]
			t1 = mem64[loc + t0 * 8]
			movi @a1, core.VAL_UNINIT
			if t1 == a1 then
				goto vmf_slow
			end
			ip += 4
			mem64[stk] = t1
			stk += 8
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 5: OP_SET_LOCAL u32
		vmf_op_5:
			t0 = mem32[ip]
			t1 = mem64[loc + t0 * 8]
			movi @a1, core.VAL_UNINIT
			if t1 == a1 then
				goto vmf_slow
			end
			t1 = mem64[stk - 8]
			mem64[loc + t0 * 8] = t1
			ip += 4
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 6: OP_INC_LOCAL u32
		vmf_op_6:
			t0 = mem32[ip]
			a1 = mem64[loc + t0 * 8]
			t1 := a1
			t1 = ~t1
			t1 >>= 48
			if t1 ~= 5 then
				goto vmf_slow
			end
			a2 = sext32(a1)
			a2 += 1
			t1 = sext32(a2)
			if t1 ~= a2 then
				goto vmf_slow
			end
			a2:32 := a2:32
			movi @t1, core.TAG_INT32
			a2 |= t1
			mem64[loc + t0 * 8] = a2
			ip += 4
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 7: OP_DEC_LOCAL u32
		vmf_op_7:
			t0 = mem32[ip]
			a1 = mem64[loc + t0 * 8]
			t1 := a1
			t1 = ~t1
			t1 >>= 48
			if t1 ~= 5 then
				goto vmf_slow
			end
			a2 = sext32(a1)
			a2 -= 1
			t1 = sext32(a2)
			if t1 ~= a2 then
				goto vmf_slow
			end
			a2:32 := a2:32
			movi @t1, core.TAG_INT32
			a2 |= t1
			mem64[loc + t0 * 8] = a2
			ip += 4
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 8: OP_I32 i32
		vmf_op_8:
			t1 = mem64[stack + frame.sp_end]
			if stk >=u t1 then
				goto vmf_slow
			end
			t0 = mem32[ip]
			movi @t1, core.TAG_INT32
			t0 |= t1
			ip += 4
			mem64[stk] = t0
			stk += 8
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 9: OP_ADD
		vmf_op_9:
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
				goto vmf_f64_bin
			end
			a1 = sext32(a1)
			a2 = sext32(a2)
			a1 += a2
			t0 = sext32(a1)
			if t0 ~= a1 then
				goto vmf_f64_bin
			end
			a1:32 := a1:32
			a1 |= t1
			mem64[stk - 16] = a1
			stk -= 8
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 10: OP_SUB
		vmf_op_10:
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
				goto vmf_f64_bin
			end
			a1 = sext32(a1)
			a2 = sext32(a2)
			a1 -= a2
			t0 = sext32(a1)
			if t0 ~= a1 then
				goto vmf_f64_bin
			end
			a1:32 := a1:32
			a1 |= t1
			mem64[stk - 16] = a1
			stk -= 8
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 11: OP_MUL
		vmf_op_11:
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
				goto vmf_f64_bin
			end
			a1 = sext32(a1)
			a2 = sext32(a2)
			a3 = a1
			a3 |= a2
			a1 *= a2
			t0 = sext32(a1)
			if t0 ~= a1 then
				goto vmf_f64_bin
			end
			if a1 == 0 then
				if a3 <s 0 then
					goto vmf_f64_bin
				end
			end
			a1:32 := a1:32
			a1 |= t1
			mem64[stk - 16] = a1
			stk -= 8
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 12: OP_BITAND
		vmf_op_12:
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
				t0 := a1
				t0 = ~t0
				t0 >>= 48
				if t0 ~= 5 then
					if t0 <=u 6 then
						goto vmf_slow
					end
					t0 := a1
					movi @a3, 0x7FFFFFFFFFFFFFFF
					t0 &= a3
					movi @a3, 0x43D0000000000000
					if t0 >=u a3 then
						goto vmf_slow
					end
					if_arch x86
						movq xmm0, @a1
						cvttsd2si @a1, xmm0
					elseif_arch aarch64
						fmov d0, @a1
						fcvtzs @a1, d0
					end
				end
				t0 := a2
				t0 = ~t0
				t0 >>= 48
				if t0 ~= 5 then
					if t0 <=u 6 then
						goto vmf_slow
					end
					t0 := a2
					movi @a3, 0x7FFFFFFFFFFFFFFF
					t0 &= a3
					movi @a3, 0x43D0000000000000
					if t0 >=u a3 then
						goto vmf_slow
					end
					if_arch x86
						movq xmm0, @a2
						cvttsd2si @a2, xmm0
					elseif_arch aarch64
						fmov d0, @a2
						fcvtzs @a2, d0
					end
				end
				a1 &= a2
				a1:32 := a1:32
				a1 |= t1
				goto vmf_op12_st
			end
			a1 &= a2
vmf_op12_st:
			mem64[stk - 16] = a1
			stk -= 8
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 13: OP_LT
		vmf_op_13:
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
				goto vmf_f64_bin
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
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 14: OP_LE
		vmf_op_14:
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
				goto vmf_f64_bin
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
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 15: OP_GT
		vmf_op_15:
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
				goto vmf_f64_bin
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
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 16: OP_JMP i32
		vmf_op_16:
			t0 = smem32[ip]
			ip += 4
			ip += t0
			if t0 <s 0 then
				t1 = mem64[vm_p + VM_JIT]
				if t1 ~= 0 then
					goto vmf_try_osr
				end
			end
			goto vmf_dispatch_fuel

		// 17: OP_JMP_FALSE i32
		vmf_op_17:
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
			goto vmf_slow
		.op_17_take:
			stk -= 8
			t0 = smem32[ip]
			ip += 4
			ip += t0
			goto vmf_dispatch_fuel
		.op_17_skip:
			stk -= 8
			ip += 4
			goto vmf_dispatch_fuel

		// 18: OP_JMP_TRUE i32
		vmf_op_18:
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
			goto vmf_slow
		.op_18_take:
			stk -= 8
			t0 = smem32[ip]
			ip += 4
			ip += t0
			if t0 <s 0 then
				t1 = mem64[vm_p + VM_JIT]
				if t1 ~= 0 then
					goto vmf_try_osr
				end
			end
			goto vmf_dispatch_fuel
		.op_18_skip:
			stk -= 8
			ip += 4
			goto vmf_dispatch_fuel

		// 19: OP_LT_LOCAL_I32_JF u32, i32, i32
		vmf_op_19:
			t0 = mem32[ip]
			a1 = mem64[loc + t0 * 8]
			t1 := a1
			t1 = ~t1
			t1 >>= 48
			if t1 ~= 5 then
				if t1 <=u 6 then
					goto vmf_slow
				end
				a2 = smem32[ip + 4]
				t1 = smem32[ip + 8]
				ip += 12
				t0 = 0
				if_arch x86
					movq xmm0, @a1
					cvtsi2sd xmm1, @a2:32
					ucomisd xmm1, xmm0
					cmovbe @t0, @t1
				elseif_arch aarch64
					fmov d0, @a1
					scvtf d1, @a2:32
					fcmp d0, d1
					csel @t0, @t0, @t1, mi
				end
				ip += t0
				goto vmf_dispatch_fuel
			end
			a1 = sext32(a1)
			a2 = smem32[ip + 4]
			t1 = smem32[ip + 8]
			ip += 12
			if a1 >=s a2 then
				ip += t1
			end
			goto vmf_dispatch_fuel

		// 20: OP_LE_LOCAL_I32_JF u32, i32, i32
		vmf_op_20:
			t0 = mem32[ip]
			a1 = mem64[loc + t0 * 8]
			t1 := a1
			t1 = ~t1
			t1 >>= 48
			if t1 ~= 5 then
				if t1 <=u 6 then
					goto vmf_slow
				end
				a2 = smem32[ip + 4]
				t1 = smem32[ip + 8]
				ip += 12
				t0 = 0
				if_arch x86
					movq xmm0, @a1
					cvtsi2sd xmm1, @a2:32
					ucomisd xmm1, xmm0
					cmovb @t0, @t1
				elseif_arch aarch64
					fmov d0, @a1
					scvtf d1, @a2:32
					fcmp d0, d1
					csel @t0, @t0, @t1, ls
				end
				ip += t0
				goto vmf_dispatch_fuel
			end
			a1 = sext32(a1)
			a2 = smem32[ip + 4]
			t1 = smem32[ip + 8]
			ip += 12
			if a1 >s a2 then
				ip += t1
			end
			goto vmf_dispatch_fuel

		// 21: OP_ADD_LOCAL_I32 u32, i32
		vmf_op_21:
			t1 = mem64[stack + frame.sp_end]
			if stk >=u t1 then
				goto vmf_slow
			end
			t0 = mem32[ip]
			a1 = mem64[loc + t0 * 8]
			t1 := a1
			t1 = ~t1
			t1 >>= 48
			if t1 ~= 5 then
				goto vmf_slow
			end
			a1 = sext32(a1)
			a2 = smem32[ip + 4]
			a1 += a2
			t1 = sext32(a1)
			if t1 ~= a1 then
				goto vmf_slow
			end
			a1:32 := a1:32
			movi @t1, core.TAG_INT32
			a1 |= t1
			ip += 8
			mem64[stk] = a1
			stk += 8
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 22: OP_CALL u32
		vmf_op_22:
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
				goto vmf_slow
			end
			a2 <<= 16
			a2 >>= 16
			t0 = mem32[a2 + OBJ_GC_AUX]
			if t0 == core.CLS_NATIVE_FN then
				if a1 >u 8 then
					goto vmf_slow
				end
				a2 = mem32[vm_p + VM_FRAME_TOP]
				a3 = mem32[vm_p + VM_FRAME_CAP]
				if a2 >=u a3 then
					goto vmf_slow
				end
				a3 = mem32[vm_p + VM_MAX_CALL_DEPTH]
				if a3 ~= 0 then
					if a2 >=u a3 then
						goto vmf_slow
					end
				end
				// Sync fr.pc = (ip + 4) - code_base and vm.stack_top = (stk - stack_mem) >> 3
				t0 = mem64[stack + frame.code_base]
				a2 = ip
				a2 += 4
				a2 -= t0
				mem32[fr + FR_PC] = a2
				a3 = mem64[stack + frame.stack_mem]
				t0 = stk
				t0 -= a3
				t0 >>= 3
				mem32[vm_p + VM_STACK_TOP] = t0
				// call_base = ((arg_ptr - 16) - stack_mem) >> 3
				t1 -= 16
				t1 -= a3
				t1 >>= 3
				mem64[stack + frame.call_newsp] = t1
				a2 := a1
				a1 := t1
				a0 := vm_p
				a3 = mem64[stack + frame.stop_depth]
				invoke vm.vm_call_native_fast
				if r1 ~= 0 then
					if r1 == 1 then
						goto vmf_reload
					end
					r1 -= 1
					goto vmf_exit
				end
				// Reload fr, stack_mem, sp_end, loc, stk (in case native call grew vm.stack or vm.frames!)
				t0 = mem32[vm_p + VM_FRAME_TOP]
				t0 -= 1
				t1 = 88
				t0 *= t1
				fr = mem64[vm_p + VM_FRAMES]
				fr += t0
				t0 = mem64[vm_p + VM_STACK]
				mem64[stack + frame.stack_mem] = t0
				t1 = mem32[vm_p + VM_STACK_CAP]
				t1 <<= 3
				t1 += t0
				mem64[stack + frame.sp_end] = t1
				t1 = mem32[fr + FR_LOCAL_BASE]
				t1 <<= 3
				loc = t0
				loc += t1
				t1 = mem64[stack + frame.call_newsp]
				t1 <<= 3
				stk = t0
				stk += t1
				mem64[stk] = r0
				stk += 8
				ip += 4
				goto vmf_dispatch_fuel
			end
			if t0 ~= core.CLS_FUNCTION then
				goto vmf_slow
			end
			a3 = mem64[a2 + OBJ_AUX_PTR]
			if a3 == 0 then
				goto vmf_slow
			end
			t0 = mem64[a3 + FD_REALM]
			a0 = mem64[vm_p + VM_CUR_REALM]
			if t0 ~= a0 then
				goto .op_22_slow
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
				t1 = mem64[a3 + FD_BOUND_FN]
				if t1 ~= 0 then
					goto .op_22_slow
				end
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
			// Baseline JIT direct call entry or hot-count compilation trigger
			a1 = mem64[pr + PR_JIT_CODE]
			if a1 ~= 0 then
				t0 = mem64[stack + frame.stack_mem]
				t1 = stk
				t1 -= t0
				t1 >>= 3
				mem32[vm_p + VM_STACK_TOP] = t1
				a0 := vm_p
				a2 = 0
				invoke jtramp.jit_enter
				goto vmf_jit_handle_ret
			end
			t0 = mem64[vm_p + VM_JIT]
			if t0 ~= 0 then
				a2 = mem32[pr + PR_FLAGS]
				a2 &= core.PROTO_JIT_SKIP
				if a2 == 0 then
					a3 = mem32[pr + PR_HOT_COUNT]
					a3 += 1
					mem32[pr + PR_HOT_COUNT] = a3
					t1 = mem32[t0 + JIT_THRESHOLD]
					if a3 >=u t1 then
						t0 = mem64[stack + frame.stack_mem]
						t1 = stk
						t1 -= t0
						t1 >>= 3
						mem32[vm_p + VM_STACK_TOP] = t1
						a0 := vm_p
						a1 := pr
						invoke jit.jit_try_compile
						if r0 ~= 0 then
							a1 := r0
							a0 := vm_p
							a2 = 0
							invoke jtramp.jit_enter
							goto vmf_jit_handle_ret
						end
					end
				end
			end
			goto vmf_dispatch_fuel
		.op_22_slow:
			a0 = 22
			goto vmf_slow

		// 23: OP_RETURN
		vmf_op_23:
			t0 = mem32[fr + FR_FLAGS]
			if t0 ~= 0 then
				goto vmf_slow
			end
			t0 = mem32[pr + PR_HANDLER_LEN]
			if t0 ~= 0 then
				goto vmf_slow
			end
			t0 = mem32[vm_p + VM_COMP_TOP]
			t1 = mem32[fr + FR_COMPLETION_SP]
			if t0 ~= t1 then
				goto vmf_slow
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
				goto vmf_exit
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
			goto vmf_dispatch_fuel

		// 24: OP_GET_ELEM
		vmf_op_24:
			a1 = mem64[stk - 16]
			a2 = mem64[stk - 8]
			t0 := a1
			t0 = ~t0
			t0 >>= 48
			if t0 == 4 then
				// Fast path for Latin-1 ASCII string indexing s[i] via 128-entry ascii_chars cache
				t0 := a2
				t0 = ~t0
				t0 >>= 48
				if t0 ~= 5 then
					goto vmf_slow
				end
				a2 = sext32(a2)
				if a2 <s 0 then
					goto vmf_slow
				end
				a1 <<= 16
				a1 >>= 16
				t0 = mem32[a1 + STR_LEN]
				if a2 >=u t0 then
					goto vmf_slow
				end
				t0 = mem16[a1 + OBJ_GC_FLAGS]
				t0 &= core.STR_FLAG_UTF16
				if t0 ~= 0 then
					goto vmf_slow
				end
				t1 = mem64[a1 + STR_DATA]
				t0 = mem8[t1 + a2]
				if t0 >=u 128 then
					goto vmf_slow
				end
				t1 = mem64[vm_p + VM_TIMER_ST]
				if t1 == 0 then
					goto vmf_slow
				end
				t1 = mem64[t1 + TS_ASCII_CHARS]
				if t1 == 0 then
					goto vmf_slow
				end
				t0 = mem64[t1 + t0 * 8]
				movi @t1, core.TAG_STRING
				t0 |= t1
				mem64[stk - 16] = t0
				stk -= 8
				a0 = mem8[ip]
				ip += 1
				addr.near @t0, vmf_jt
				t1 = smem32[t0 + a0 * 4]
				t1 += t0
				if_arch x86
					jmp @t1  // advise:jumptable vmf_jt
				elseif_arch aarch64
					br @t1  // advise:jumptable vmf_jt
				end
			end
			if t0 ~= 1 then
				goto vmf_slow
			end
			t0 := a2
			t0 = ~t0
			t0 >>= 48
			if t0 ~= 5 then
				goto vmf_slow
			end
			a2 = sext32(a2)
			if a2 <s 0 then
				goto vmf_slow
			end
			a1 <<= 16
			a1 >>= 16
			a3 = mem32[a1 + OBJ_GC_AUX]
			if a3 == core.CLS_ARRAY then
				t0 = mem32[a1 + OBJ_ELEM_LEN]
				if a2 >=u t0 then
					goto vmf_slow
				end
				t1 = mem64[a1 + OBJ_ELEMS]
				t0 = mem64[t1 + a2 * 8]
				movi @t1, core.VAL_HOLE
				if t0 == t1 then
					goto vmf_slow
				end
				mem64[stk - 16] = t0
				stk -= 8
				a0 = mem8[ip]
				ip += 1
				addr.near @t0, vmf_jt
				t1 = smem32[t0 + a0 * 4]
				t1 += t0
				if_arch x86
					jmp @t1  // advise:jumptable vmf_jt
				elseif_arch aarch64
					br @t1  // advise:jumptable vmf_jt
				end
			end
			if a3 == core.CLS_TYPEDARRAY then
				t0 = mem32[a1 + OBJ_ARRAY_LENGTH]
				if a2 >=u t0 then
					goto vmf_slow
				end
				t0 = mem64[a1 + OBJ_AUX_PTR]
				if t0 == 0 then
					goto vmf_slow
				end
				t0 = mem64[t0 + OBJ_AUX_PTR]
				if t0 == 0 then
					goto vmf_slow
				end
				t1 = mem32[t0 + ABD_DETACHED]
				if t1 ~= 0 then
					goto vmf_slow
				end
				t1 = mem16[t0 + OBJ_GC_FLAGS]
				t1 &= core.AB_FLAG_RESIZABLE
				if t1 ~= 0 then
					goto vmf_slow
				end
				a3 = mem32[a1 + OBJ_PRIV_AUX]
				t1 = mem32[a1 + OBJ_ELEM_CAP]
				if a3 == bbin.TA_U8 then
					t1 += a2
					a3 = mem64[t0 + ABD_BYTE_LEN]
					if t1 >=u a3 then
						goto vmf_slow
					end
					a3 = mem64[t0 + ABD_BYTES]
					t0 = mem8[a3 + t1]
					movi @t1, core.TAG_INT32
					t0 |= t1
					goto vmf_op24_ta_done
				end
				if a3 == bbin.TA_U8C then
					t1 += a2
					a3 = mem64[t0 + ABD_BYTE_LEN]
					if t1 >=u a3 then
						goto vmf_slow
					end
					a3 = mem64[t0 + ABD_BYTES]
					t0 = mem8[a3 + t1]
					movi @t1, core.TAG_INT32
					t0 |= t1
					goto vmf_op24_ta_done
				end
				if a3 == bbin.TA_I8 then
					t1 += a2
					a3 = mem64[t0 + ABD_BYTE_LEN]
					if t1 >=u a3 then
						goto vmf_slow
					end
					a3 = mem64[t0 + ABD_BYTES]
					t0 = smem8[a3 + t1]
					t0:32 := t0:32
					movi @t1, core.TAG_INT32
					t0 |= t1
					goto vmf_op24_ta_done
				end
				if a3 == bbin.TA_U16 then
					a2 <<= 1
					t1 += a2
					a2 = t1
					a2 += 2
					a3 = mem64[t0 + ABD_BYTE_LEN]
					if a2 >u a3 then
						goto vmf_slow
					end
					a3 = mem64[t0 + ABD_BYTES]
					t0 = mem16[a3 + t1]
					movi @t1, core.TAG_INT32
					t0 |= t1
					goto vmf_op24_ta_done
				end
				if a3 == bbin.TA_I16 then
					a2 <<= 1
					t1 += a2
					a2 = t1
					a2 += 2
					a3 = mem64[t0 + ABD_BYTE_LEN]
					if a2 >u a3 then
						goto vmf_slow
					end
					a3 = mem64[t0 + ABD_BYTES]
					t0 = smem16[a3 + t1]
					t0:32 := t0:32
					movi @t1, core.TAG_INT32
					t0 |= t1
					goto vmf_op24_ta_done
				end
				if a3 == bbin.TA_I32 then
					a2 <<= 2
					t1 += a2
					a2 = t1
					a2 += 4
					a3 = mem64[t0 + ABD_BYTE_LEN]
					if a2 >u a3 then
						goto vmf_slow
					end
					a3 = mem64[t0 + ABD_BYTES]
					t0 = mem32[a3 + t1]
					movi @t1, core.TAG_INT32
					t0 |= t1
					goto vmf_op24_ta_done
				end
				if a3 == bbin.TA_U32 then
					a2 <<= 2
					t1 += a2
					a2 = t1
					a2 += 4
					a3 = mem64[t0 + ABD_BYTE_LEN]
					if a2 >u a3 then
						goto vmf_slow
					end
					a3 = mem64[t0 + ABD_BYTES]
					t0 = mem32[a3 + t1]
					movi @t1, 0x7FFFFFFF
					if t0 <=u t1 then
						movi @t1, core.TAG_INT32
						t0 |= t1
					else
						if_arch x86
							cvtsi2sd xmm0, @t0
							movq @t0, xmm0
						elseif_arch aarch64
							ucvtf d0, @t0:32
							fmov @t0, d0
						end
					end
					goto vmf_op24_ta_done
				end
				if a3 == bbin.TA_F32 then
					a2 <<= 2
					t1 += a2
					a2 = t1
					a2 += 4
					a3 = mem64[t0 + ABD_BYTE_LEN]
					if a2 >u a3 then
						goto vmf_slow
					end
					a3 = mem64[t0 + ABD_BYTES]
					t0 = mem32[a3 + t1]
					if_arch x86
						movd xmm0, @t0:32
						cvtss2sd xmm0, xmm0
						movq @t0, xmm0
					elseif_arch aarch64
						fmov s0, @t0:32
						fcvt d0, s0
						fmov @t0, d0
					end
					// SECURITY INVARIANT: canonicalize any NaN to +qNaN!
					a2 := t0
					movi @t1, 0x7FFFFFFFFFFFFFFF
					a2 &= t1
					movi @t1, 0x7FF0000000000000
					if a2 >u t1 then
						movi @t0, core.VAL_NAN
					end
					goto vmf_op24_ta_done
				end
				if a3 == bbin.TA_F64 then
					a2 <<= 3
					t1 += a2
					a2 = t1
					a2 += 8
					a3 = mem64[t0 + ABD_BYTE_LEN]
					if a2 >u a3 then
						goto vmf_slow
					end
					a3 = mem64[t0 + ABD_BYTES]
					t0 = mem64[a3 + t1]
					// Canonicalize any NaN to +qNaN (blocks NaN-boxing tag forgery!)
					a2 := t0
					movi @t1, 0x7FFFFFFFFFFFFFFF
					a2 &= t1
					movi @t1, 0x7FF0000000000000
					if a2 >u t1 then
						movi @t0, core.VAL_NAN
					end
vmf_op24_ta_done:
					mem64[stk - 16] = t0
					stk -= 8
					a0 = mem8[ip]
					ip += 1
					addr.near @t0, vmf_jt
					t1 = smem32[t0 + a0 * 4]
					t1 += t0
					if_arch x86
						jmp @t1  // advise:jumptable vmf_jt
					elseif_arch aarch64
						br @t1  // advise:jumptable vmf_jt
					end
				end
			end
			goto vmf_slow

		// 25: OP_SET_ELEM u8
		vmf_op_25:
			a1 = mem64[stk - 24]
			a2 = mem64[stk - 16]
			t0 := a1
			t0 = ~t0
			t0 >>= 48
			if t0 ~= 1 then
				goto vmf_slow
			end
			t0 := a2
			t0 = ~t0
			t0 >>= 48
			if t0 ~= 5 then
				goto vmf_slow
			end
			a2 = sext32(a2)
			if a2 <s 0 then
				goto vmf_slow
			end
			a1 <<= 16
			a1 >>= 16
			a3 = mem32[a1 + OBJ_GC_AUX]
			if a3 == core.CLS_ARRAY then
				t0 = mem16[a1 + OBJ_GC_FLAGS]
				t0 &= core.OBJ_FLAG_EXTENSIBLE
				if t0 == 0 then
					goto vmf_slow
				end
				t0 = mem32[a1 + OBJ_ELEM_LEN]
				if a2 >=u t0 then
					goto vmf_slow
				end
				t1 = mem64[a1 + OBJ_ELEMS]
				t0 = mem64[t1 + a2 * 8]
				movi @a3, core.VAL_HOLE
				if t0 == a3 then
					goto vmf_slow
				end
				t0 = mem64[stk - 8]
				mem64[t1 + a2 * 8] = t0
				mem64[stk - 24] = t0
				stk -= 16
				ip += 1
				t1 = mem8[a1 + core.GcHeader.mark]
				if t1 == core.GC_BLACK then
					a2 := t0
					a0 := vm_p
					invoke core.gc_barrier_val
				end
				a0 = mem8[ip]
				ip += 1
				addr.near @t0, vmf_jt
				t1 = smem32[t0 + a0 * 4]
				t1 += t0
				if_arch x86
					jmp @t1  // advise:jumptable vmf_jt
				elseif_arch aarch64
					br @t1  // advise:jumptable vmf_jt
				end
			end
			if a3 == core.CLS_TYPEDARRAY then
				a3 = mem64[stk - 8]
				t0 = mem32[a1 + OBJ_ARRAY_LENGTH]
				if a2 >=u t0 then
					goto vmf_slow
				end
				t0 = mem64[a1 + OBJ_AUX_PTR]
				if t0 == 0 then
					goto vmf_slow
				end
				t0 = mem64[t0 + OBJ_AUX_PTR]
				if t0 == 0 then
					goto vmf_slow
				end
				t1 = mem32[t0 + ABD_DETACHED]
				if t1 ~= 0 then
					goto vmf_slow
				end
				t1 = mem16[t0 + OBJ_GC_FLAGS]
				t1 &= core.AB_FLAG_RESIZABLE | core.AB_FLAG_IMMUTABLE
				if t1 ~= 0 then
					goto vmf_slow
				end
				t1 = mem32[a1 + OBJ_PRIV_AUX]
				if t1 == bbin.TA_F64 then
					t1 = mem32[a1 + OBJ_ELEM_CAP]
					a2 <<= 3
					t1 += a2
					a2 = t1
					a2 += 8
					a1 = mem64[t0 + ABD_BYTE_LEN]
					if a2 >u a1 then
						goto vmf_slow
					end
					// Unbox a3 (f64 or i32) into a1
					a1 := a3
					a1 = ~a1
					a1 >>= 48
					if a1 >u 6 then
						a1 := a3
					elseif a1 == 5 then
						if_arch x86
							cvtsi2sd xmm0, @a3:32
							movq @a1, xmm0
						elseif_arch aarch64
							scvtf d0, @a3:32
							fmov @a1, d0
						end
					else
						goto vmf_slow
					end
					a2 = mem64[t0 + ABD_BYTES]
					mem64[a2 + t1] = a1
					goto vmf_op25_ta_done
				end
				if t1 == bbin.TA_F32 then
					t1 = mem32[a1 + OBJ_ELEM_CAP]
					a2 <<= 2
					t1 += a2
					a2 = t1
					a2 += 4
					a1 = mem64[t0 + ABD_BYTE_LEN]
					if a2 >u a1 then
						goto vmf_slow
					end
					a1 := a3
					a1 = ~a1
					a1 >>= 48
					if a1 >u 6 then
						if_arch x86
							movq xmm0, @a3
							cvtsd2ss xmm0, xmm0
							movd @a1:32, xmm0
						elseif_arch aarch64
							fmov d0, @a3
							fcvt s0, d0
							fmov @a1:32, s0
						end
					elseif a1 == 5 then
						if_arch x86
							cvtsi2sd xmm0, @a3:32
							cvtsd2ss xmm0, xmm0
							movd @a1:32, xmm0
						elseif_arch aarch64
							scvtf d0, @a3:32
							fcvt s0, d0
							fmov @a1:32, s0
						end
					else
						goto vmf_slow
					end
					a2 = mem64[t0 + ABD_BYTES]
					mem32[a2 + t1] = a1
					goto vmf_op25_ta_done
				end
				a1 = mem32[a1 + OBJ_ELEM_CAP]
				if t1 == bbin.TA_U8C then
					a1 += a2
					a2 = mem64[t0 + ABD_BYTE_LEN]
					if a1 >=u a2 then
						goto vmf_slow
					end
					a2 := a3
					a2 = ~a2
					a2 >>= 48
					if a2 == 5 then
						t1 = sext32(a3)
						if t1 <s 0 then
							t1 = 0
						elseif t1 >s 255 then
							t1 = 255
						end
					elseif a2 >u 6 then
						movi @a2, 0x406FE00000000000
						if_arch x86
							movq xmm0, @a3
							xorpd xmm1, xmm1
							ucomisd xmm0, xmm1
							jbe vmf_op25_u8c_z
							movq xmm1, @a2
							ucomisd xmm0, xmm1
							jae vmf_op25_u8c_255
							cvtsd2si @t1:32, xmm0
							jmp vmf_op25_u8c_st
vmf_op25_u8c_z:
							xor @t1:32, @t1:32
							jmp vmf_op25_u8c_st
vmf_op25_u8c_255:
							mov @t1:32, 255
vmf_op25_u8c_st:
						elseif_arch aarch64
							fmov d0, @a3
							fcvtnu @t1:32, d0
							cmp @t1:32, 255
							b.ls vmf_op25_u8c_st
							mov @t1:32, 255
vmf_op25_u8c_st:
						end
					else
						goto vmf_slow
					end
					a2 = mem64[t0 + ABD_BYTES]
					mem8[a2 + a1] = t1
					goto vmf_op25_ta_done
				end
				// Integer TA writes (TA_I8/TA_U8/TA_I16/TA_U16/TA_I32/TA_U32): accept TAG_INT32 or finite f64 (|v| < 2^62)
				if t1 >u bbin.TA_U32 then
					goto vmf_slow
				end
				// Compute byte offset & bounds check before value conversion (MUST NOT clobber a0 before vmf_slow!)
				if t1 <=u bbin.TA_U8 then
					a1 += a2
					a2 = mem64[t0 + ABD_BYTE_LEN]
					if a1 >=u a2 then
						goto vmf_slow
					end
				elseif t1 <=u bbin.TA_U16 then
					a2 <<= 1
					a1 += a2
					a1 += 2
					a2 = mem64[t0 + ABD_BYTE_LEN]
					if a1 >u a2 then
						goto vmf_slow
					end
					a1 -= 2
				else
					a2 <<= 2
					a1 += a2
					a1 += 4
					a2 = mem64[t0 + ABD_BYTE_LEN]
					if a1 >u a2 then
						goto vmf_slow
					end
					a1 -= 4
				end
				// Convert a3 -> i32 in a0 (preserve a3 for stk[-24] and preserve a0 on all vmf_slow paths!)
				a2 := a3
				a2 = ~a2
				a2 >>= 48
				if a2 == 5 then
					a0 := a3
				elseif a2 >u 6 then
					a2 := a3
					a2 <<= 1
					a2 >>= 53
					if a2 >=u 1085 then
						goto vmf_slow
					end
					if_arch x86
						movq xmm0, @a3
						cvttsd2si @a0, xmm0
					elseif_arch aarch64
						fmov d0, @a3
						fcvtzs @a0, d0
					end
				else
					goto vmf_slow
				end
				a2 = mem64[t0 + ABD_BYTES]
				if t1 <=u bbin.TA_U8 then
					mem8[a2 + a1] = a0
				elseif t1 <=u bbin.TA_U16 then
					mem16[a2 + a1] = a0
				else
					mem32[a2 + a1] = a0
				end
vmf_op25_ta_done:
				mem64[stk - 24] = a3
				stk -= 16
				ip += 1
				a0 = mem8[ip]
				ip += 1
				addr.near @t0, vmf_jt
				t1 = smem32[t0 + a0 * 4]
				t1 += t0
				if_arch x86
					jmp @t1  // advise:jumptable vmf_jt
				elseif_arch aarch64
					br @t1  // advise:jumptable vmf_jt
				end
			end
			goto vmf_slow

		// 26: OP_GET_PROP u32, u16
		vmf_op_26:
			a1 = mem64[stk - 8]
			t0 := a1
			t0 = ~t0
			t0 >>= 48
			if t0 == 4 then
				// Fast path for primitive String .length
				a1 <<= 16
				a1 >>= 16
				t0 = mem32[ip]
				t1 = mem64[pr + PR_CONSTS]
				a3 = mem64[t1 + t0 * 8]
				t0 := a3
				t0 = ~t0
				t0 >>= 48
				if t0 ~= 4 then
					goto vmf_slow
				end
				t0 = a3
				t0 <<= 16
				t0 >>= 16
				t1 = mem16[t0 + OBJ_GC_FLAGS]
				t1 &= core.STR_FLAG_UTF16
				if t1 ~= 0 then
					goto vmf_slow
				end
				t1 = mem32[t0 + STR_LEN]
				if t1 ~= 6 then
					goto vmf_slow
				end
				t0 = mem64[t0 + STR_DATA]
				t1 = mem32[t0]
				movi @a2, 0x676E656C
				if t1 ~= a2 then
					goto vmf_slow
				end
				t1 = mem16[t0 + 4]
				movi @a2, 0x6874
				if t1 ~= a2 then
					goto vmf_slow
				end
				t0 = mem32[a1 + STR_LEN]
				movi @t1, core.TAG_INT32
				t0 |= t1
				mem64[stk - 8] = t0
				ip += 6
				a0 = mem8[ip]
				ip += 1
				addr.near @t0, vmf_jt
				t1 = smem32[t0 + a0 * 4]
				t1 += t0
				if_arch x86
					jmp @t1  // advise:jumptable vmf_jt
				elseif_arch aarch64
					br @t1  // advise:jumptable vmf_jt
				end
			end
			if t0 ~= 1 then
				goto vmf_slow
			end
			a1 <<= 16
			a1 >>= 16
			a2 = mem32[a1 + OBJ_GC_AUX]
			// Fast path for Array .length
			if a2 == core.CLS_ARRAY then
				t0 = mem32[ip]
				t1 = mem64[pr + PR_CONSTS]
				a3 = mem64[t1 + t0 * 8]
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
										a0 = mem8[ip]
										ip += 1
										addr.near @t0, vmf_jt
										t1 = smem32[t0 + a0 * 4]
										t1 += t0
										if_arch x86
											jmp @t1  // advise:jumptable vmf_jt
										elseif_arch aarch64
											br @t1  // advise:jumptable vmf_jt
										end
									end
									goto vmf_slow
								end
							end
						end
					end
				end
			end
			a3 = mem32[a1 + OBJ_SHAPE_ID]
			if a3 == 0 then
				goto vmf_slow
			end
			t0 = mem16[ip + 4]
			t1 = mem32[pr + PR_IC_LEN]
			if t0 >=u t1 then
				goto vmf_slow
			end
			a2 = mem64[pr + PR_IC_SLOTS]
			if a2 == 0 then
				goto vmf_slow
			end
			// ic = ic_slots + ic_idx * 40
			t1 := t0
			t0 <<= 2
			t0 += t1
			t0 <<= 3
			a2 += t0
			// 4-way shape guard
			t0 = mem32[a2 + PIC_SHAPES]
			if t0 == a3 then
				t0 = mem16[a2 + PIC_SLOTS]
				goto .op_26_hit
			end
			t0 = mem32[a2 + PIC_SHAPES + 4]
			if t0 == a3 then
				t0 = mem16[a2 + PIC_SLOTS + 2]
				goto .op_26_hit
			end
			t0 = mem32[a2 + PIC_SHAPES + 8]
			if t0 == a3 then
				t0 = mem16[a2 + PIC_SLOTS + 4]
				goto .op_26_hit
			end
			t0 = mem32[a2 + PIC_SHAPES + 12]
			if t0 == a3 then
				t0 = mem16[a2 + PIC_SLOTS + 6]
				goto .op_26_hit
			end
			goto vmf_slow
		.op_26_hit:
			t1 = 0xFFFF
			if t0 == t1 then
				t0 = mem32[a2 + PIC_PROTO_EPOCH]
				t1 = mem32[vm_p + VM_PROTO_EPOCH]
				if t0 ~= t1 then
					goto vmf_slow
				end
				t0 = mem64[a2 + PIC_PROTO_VAL]
				mem64[stk - 8] = t0
				ip += 6
				a0 = mem8[ip]
				ip += 1
				addr.near @t0, vmf_jt
				t1 = smem32[t0 + a0 * 4]
				t1 += t0
				if_arch x86
					jmp @t1  // advise:jumptable vmf_jt
				elseif_arch aarch64
					br @t1  // advise:jumptable vmf_jt
				end
			end
			t1 = 0xFFFE
			if t0 == t1 then
				goto vmf_slow
			end
			t1 := t0
			t1 &= core.PIC_SLOT_INLINE
			if t1 ~= 0 then
				t0 &= 7
				t0 <<= 3
				t0 += a1
				t0 = mem64[t0 + 80]
				mem64[stk - 8] = t0
				ip += 6
				a0 = mem8[ip]
				ip += 1
				addr.near @t0, vmf_jt
				t1 = smem32[t0 + a0 * 4]
				t1 += t0
				if_arch x86
					jmp @t1  // advise:jumptable vmf_jt
				elseif_arch aarch64
					br @t1  // advise:jumptable vmf_jt
				end
			end
			t0 <<= 5
			t1 = mem64[a1 + OBJ_PROPS]
			t1 += t0
			t0 = mem64[t1 + PE_VAL]
			mem64[stk - 8] = t0
			ip += 6
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 27: OP_SET_PROP u32, u8, u16
		vmf_op_27:
			a1 = mem64[stk - 16]
			t0 := a1
			t0 = ~t0
			t0 >>= 48
			if t0 ~= 1 then
				goto vmf_slow
			end
			a1 <<= 16
			a1 >>= 16
			a3 = mem32[a1 + OBJ_SHAPE_ID]
			if a3 == 0 then
				goto vmf_slow
			end
			t0 = mem16[ip + 5]
			t1 = mem32[pr + PR_IC_LEN]
			if t0 >=u t1 then
				goto vmf_slow
			end
			a2 = mem64[pr + PR_IC_SLOTS]
			if a2 == 0 then
				goto vmf_slow
			end
			// ic = ic_slots + ic_idx * 40
			t1 := t0
			t0 <<= 2
			t0 += t1
			t0 <<= 3
			a2 += t0
			// 4-way shape guard
			t0 = mem32[a2 + PIC_SHAPES]
			if t0 == a3 then
				t0 = mem16[a2 + PIC_SLOTS]
				goto .op_27_hit
			end
			t0 = mem32[a2 + PIC_SHAPES + 4]
			if t0 == a3 then
				t0 = mem16[a2 + PIC_SLOTS + 2]
				goto .op_27_hit
			end
			t0 = mem32[a2 + PIC_SHAPES + 8]
			if t0 == a3 then
				t0 = mem16[a2 + PIC_SLOTS + 4]
				goto .op_27_hit
			end
			t0 = mem32[a2 + PIC_SHAPES + 12]
			if t0 == a3 then
				t0 = mem16[a2 + PIC_SLOTS + 6]
				goto .op_27_hit
			end
			goto vmf_slow
		.op_27_hit:
			t1 = 0xFFFF
			if t0 == t1 then
				goto vmf_slow
			end
			movi @t1, core.PIC_SLOT_TRANS
			t1 &= t0
			if t1 ~= 0 then
				t1 = mem32[a2 + PIC_PROTO_EPOCH]
				a3 = mem32[vm_p + VM_PROTO_EPOCH]
				if t1 ~= a3 then
					goto vmf_slow
				end
				t1 = mem16[a1 + OBJ_GC_FLAGS]
				movi @a3, core.OBJ_FLAG_INLINE_SLOTS | core.OBJ_FLAG_EXTENSIBLE
				t1 &= a3
				if t1 ~= a3 then
					goto vmf_slow
				end
				t0 &= 7
				t0 <<= 3
				t1 = a1
				t1 += t0
				t0 = mem64[stk - 8]
				mem64[t1 + 80] = t0
				a3 = mem32[a2 + PIC_PROTO_VAL]
				mem32[a1 + OBJ_SHAPE_ID] = a3
				mem64[stk - 16] = t0
				stk -= 8
				ip += 7
				t1 = mem8[a1 + core.GcHeader.mark]
				if t1 == core.GC_BLACK then
					a2 := t0
					a0 := vm_p
					invoke core.gc_barrier_val
				end
				a0 = mem8[ip]
				ip += 1
				addr.near @t0, vmf_jt
				t1 = smem32[t0 + a0 * 4]
				t1 += t0
				if_arch x86
					jmp @t1  // advise:jumptable vmf_jt
				elseif_arch aarch64
					br @t1  // advise:jumptable vmf_jt
				end
			end
			t1 := t0
			t1 &= core.PIC_SLOT_INLINE
			if t1 ~= 0 then
				t0 &= 7
				t0 <<= 3
				t1 = a1
				t1 += t0
				t0 = mem64[stk - 8]
				mem64[t1 + 80] = t0
				mem64[stk - 16] = t0
				stk -= 8
				ip += 7
				t1 = mem8[a1 + core.GcHeader.mark]
				if t1 == core.GC_BLACK then
					a2 := t0
					a0 := vm_p
					invoke core.gc_barrier_val
				end
				a0 = mem8[ip]
				ip += 1
				addr.near @t0, vmf_jt
				t1 = smem32[t0 + a0 * 4]
				t1 += t0
				if_arch x86
					jmp @t1  // advise:jumptable vmf_jt
				elseif_arch aarch64
					br @t1  // advise:jumptable vmf_jt
				end
			end
			t0 <<= 5
			t1 = mem64[a1 + OBJ_PROPS]
			t1 += t0
			t0 = mem64[stk - 8]
			mem64[t1 + PE_VAL] = t0
			mem64[stk - 16] = t0
			stk -= 8
			ip += 7
			t1 = mem8[a1 + core.GcHeader.mark]
			if t1 == core.GC_BLACK then
				a2 := t0
				a0 := vm_p
				invoke core.gc_barrier_val
			end
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 28: OP_GET_VAR u32, u16
		vmf_op_28:
			t1 = mem64[stack + frame.sp_end]
			if stk >=u t1 then
				goto vmf_slow
			end
			// VarIC fast path: works for both closure envs and global_env!
			t0 = mem16[ip + 4]
			a2 = mem32[pr + PR_IC_LEN]
			if t0 <u a2 then
				t1 = mem64[pr + PR_IC_SLOTS]
				if t1 ~= 0 then
					a2 := t0
					t0 <<= 2
					t0 += a2
					t0 <<= 3
					t1 += t0
					a2 = mem16[t1 + PIC_SLOTS + 2]
					t0 = 0xFFFF
					if a2 ~= t0 then
						a3 = mem64[vm_p + VM_TIMER_ST]
						a3 = mem32[a3 + TS_EVAL_VAR_EPOCH]
						t0 = mem32[t1 + PIC_SHAPES + 4]
						if t0 == a3 then
							a1 = mem64[fr + FR_ENV]
							t0 = 0x8000
							if a2 >=u t0 then
								a2 &= 0x7FFF
								while a2 ~= 0 do
									if a1 == 0 then
										goto .op_28_varic_miss
									end
									a3 = mem64[a1 + ENV_WITH_OBJ]
									if a3 ~= 0 then
										goto .op_28_varic_miss
									end
									a1 = mem64[a1 + ENV_PARENT]
									a2 -= 1
								end
								a3 = mem64[vm_p + VM_GLOBAL_ENV]
								if a1 ~= a3 then
									goto .op_28_varic_miss
								end
								a1 = mem64[vm_p + VM_GLOBAL_OBJ]
								if a1 == 0 then
									goto .op_28_varic_miss
								end
								a2 = mem16[t1 + PIC_SLOTS]
								a3 = mem32[a1 + OBJ_PROP_LEN]
								if a2 >=u a3 then
									goto .op_28_varic_miss
								end
								a2 <<= 5
								a0 = mem64[a1 + OBJ_PROPS]
								a0 += a2
								t0 = mem32[ip]
								a3 = mem64[pr + PR_CONSTS]
								a3 = mem64[a3 + t0 * 8]
								t0 = mem64[a0 + PE_KEY]
								if t0 ~= a3 then
									goto .op_28_varic_miss
								end
								t0 = mem32[a0 + PE_ATTRS]
								a2 = ATTR_GET_REJECT
								t0 &= a2
								if t0 ~= 0 then
									goto .op_28_varic_miss
								end
								t0 = mem64[a0 + PE_VAL]
								mem64[stk] = t0
								stk += 8
								ip += 6
								a0 = mem8[ip]
								ip += 1
								addr.near @t0, vmf_jt
								t1 = smem32[t0 + a0 * 4]
								t1 += t0
								if_arch x86
									jmp @t1  // advise:jumptable vmf_jt
								elseif_arch aarch64
									br @t1  // advise:jumptable vmf_jt
								end
							end
							while a2 ~= 0 do
								if a1 == 0 then
									goto .op_28_varic_miss
								end
								a3 = mem64[a1 + ENV_WITH_OBJ]
								if a3 ~= 0 then
									goto .op_28_varic_miss
								end
								a1 = mem64[a1 + ENV_PARENT]
								a2 -= 1
							end
							if a1 == 0 then
								goto .op_28_varic_miss
							end
							a2 = mem16[t1 + PIC_SLOTS + 4]
							a3 = mem32[a1 + ENV_SLOT_COUNT]
							if a2 >=u a3 then
								goto .op_28_varic_miss
							end
							a0 = mem64[a1 + ENV_NAMES]
							if a0 == 0 then
								goto .op_28_varic_miss
							end
							a0 = mem64[a0 + a2 * 8]
							t0 = mem32[ip]
							a3 = mem64[pr + PR_CONSTS]
							a3 = mem64[a3 + t0 * 8]
							a3 <<= 16
							a3 >>= 16
							if a0 ~= a3 then
								goto .op_28_varic_miss
							end
							a0 = mem64[a1 + ENV_SLOTS]
							t0 = mem64[a0 + a2 * 8]
							movi @t1, core.VAL_UNINIT
							if t0 == t1 then
								goto .op_28_slow
							end
							mem64[stk] = t0
							stk += 8
							ip += 6
							a0 = mem8[ip]
							ip += 1
							addr.near @t0, vmf_jt
							t1 = smem32[t0 + a0 * 4]
							t1 += t0
							if_arch x86
								jmp @t1  // advise:jumptable vmf_jt
							elseif_arch aarch64
								br @t1  // advise:jumptable vmf_jt
							end
						end
					end
				end
			end
		.op_28_varic_miss:
			a1 = mem64[fr + FR_ENV]
			a2 = mem64[vm_p + VM_GLOBAL_ENV]
			if a1 ~= a2 then
				goto .op_28_slow
			end
			t0 = mem32[ip]
			a3 = mem64[pr + PR_CONSTS]
			a3 = mem64[a3 + t0 * 8]
			// Check global_env lexical bindings first (handles top-level let/const directly!)
			a2 = mem32[a1 + ENV_SLOT_COUNT]
			if a2 >u 32 then
				goto .op_28_slow
			end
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
						a0 = mem8[ip]
						ip += 1
						addr.near @t0, vmf_jt
						t1 = smem32[t0 + a0 * 4]
						t1 += t0
						if_arch x86
							jmp @t1  // advise:jumptable vmf_jt
						elseif_arch aarch64
							br @t1  // advise:jumptable vmf_jt
						end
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
			a2 = mem32[pr + PR_IC_LEN]
			if t0 >=u a2 then
				goto .op_28_slow
			end
			t1 = mem64[pr + PR_IC_SLOTS]
			if t1 == 0 then
				goto .op_28_slow
			end
			a2 := t0
			t0 <<= 2
			t0 += a2
			t0 <<= 3
			t1 += t0
			t0 = mem16[t1 + PIC_SLOTS]
			a2 = 0xFFFF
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
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end
		.op_28_slow:
			a0 = 28
			goto vmf_slow

		// 52: OP_SET_VAR u32, u8
		vmf_op_52:
			a1 = mem64[fr + FR_ENV]
			a2 = mem64[vm_p + VM_GLOBAL_ENV]
			if a1 ~= a2 then
				goto vmf_slow
			end
			a2 = mem32[a1 + ENV_SLOT_COUNT]
			if a2 == 0 then
				goto vmf_slow
			end
			t0 = mem32[ip]
			a3 = mem64[pr + PR_CONSTS]
			t1 = mem64[a3 + t0 * 8]
			t1 <<= 16
			t1 >>= 16
			a0 = mem64[a1 + ENV_NAMES]
			t0 = 0
			while t0 <u a2 do
				a3 = mem64[a0 + t0 * 8]
				if a3 == t1 then
					a3 = mem64[a1 + ENV_SLOT_FLAGS]
					if a3 == 0 then
						goto .op_52_slow
					end
					a3 = mem8[a3 + t0]
					a3 &= comp.BIND_CONST
					if a3 ~= 0 then
						goto .op_52_slow
					end
					a0 = mem64[a1 + ENV_SLOTS]
					a3 = mem64[a0 + t0 * 8]
					movi @t1, core.VAL_UNINIT
					if a3 == t1 then
						goto .op_52_slow
					end
					a3 = mem64[stk - 8]
					mem64[a0 + t0 * 8] = a3
					ip += 5
					t1 = mem8[a1 + core.GcHeader.mark]
					if t1 == core.GC_BLACK then
						a2 := a3
						a0 := vm_p
						invoke core.gc_barrier_val
					end
					a0 = mem8[ip]
					ip += 1
					addr.near @t0, vmf_jt
					t1 = smem32[t0 + a0 * 4]
					t1 += t0
					if_arch x86
						jmp @t1  // advise:jumptable vmf_jt
					elseif_arch aarch64
						br @t1  // advise:jumptable vmf_jt
					end
				end
				if a3 ~= 0 then
					a3 = mem32[a3 + STR_HASH]
					mem64[stack + frame.save_op] = t0
					t0 = mem32[t1 + STR_HASH]
					if a3 == t0 then
						goto .op_52_slow
					end
					t0 = mem64[stack + frame.save_op]
				end
				t0 += 1
			end
		.op_52_slow:
			a0 = 52
			goto vmf_slow

		// 29: OP_CONST u32
		vmf_op_29:
			t1 = mem64[stack + frame.sp_end]
			if stk >=u t1 then
				goto vmf_slow
			end
			t0 = mem32[ip]
			t1 = mem64[pr + PR_CONSTS]
			t0 = mem64[t1 + t0 * 8]
			ip += 4
			mem64[stk] = t0
			stk += 8
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 30: OP_POP
		vmf_op_30:
			stk -= 8
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 31: OP_DUP
		vmf_op_31:
			t1 = mem64[stack + frame.sp_end]
			if stk >=u t1 then
				goto vmf_slow
			end
			t0 = mem64[stk - 8]
			mem64[stk] = t0
			stk += 8
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 33: OP_UNDEF
		vmf_op_33:
			t1 = mem64[stack + frame.sp_end]
			if stk >=u t1 then
				goto vmf_slow
			end
			movi @t0, core.VAL_UNDEFINED
			mem64[stk] = t0
			stk += 8
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 34: OP_NULL
		vmf_op_34:
			t1 = mem64[stack + frame.sp_end]
			if stk >=u t1 then
				goto vmf_slow
			end
			movi @t0, core.VAL_NULL
			mem64[stk] = t0
			stk += 8
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 35: OP_TRUE
		vmf_op_35:
			t1 = mem64[stack + frame.sp_end]
			if stk >=u t1 then
				goto vmf_slow
			end
			movi @t0, core.VAL_TRUE
			mem64[stk] = t0
			stk += 8
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 36: OP_FALSE
		vmf_op_36:
			t1 = mem64[stack + frame.sp_end]
			if stk >=u t1 then
				goto vmf_slow
			end
			movi @t0, core.VAL_FALSE
			mem64[stk] = t0
			stk += 8
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 38: OP_THIS
		vmf_op_38:
			t1 = mem64[stack + frame.sp_end]
			if stk >=u t1 then
				goto vmf_slow
			end
			t0 = mem64[fr + FR_THIS_VAL]
			movi @t1, core.VAL_UNINIT
			if t0 == t1 then
				goto vmf_slow
			end
			mem64[stk] = t0
			stk += 8
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 55: OP_INIT_LOCAL u32
		vmf_op_55:
			t0 = mem32[ip]
			t1 = mem64[stk - 8]
			stk -= 8
			mem64[loc + t0 * 8] = t1
			ip += 4
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 56: OP_UNINIT_LOCAL u32
		vmf_op_56:
			t0 = mem32[ip]
			movi @t1, core.VAL_UNINIT
			mem64[loc + t0 * 8] = t1
			ip += 4
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 76: OP_DIV
		vmf_op_76:
			goto vmf_f64_bin

		// 79: OP_NEG
		vmf_op_79:
			a1 = mem64[stk - 8]
			t0 := a1
			t0 = ~t0
			t0 >>= 48
			if t0 >u 6 then
				// f64 negation: NEVER flip sign bit of NaN (blocks NaN-boxing tag forgery!)
				a2 := a1
				movi @t1, 0x7FFFFFFFFFFFFFFF
				a2 &= t1
				movi @t1, 0x7FF0000000000000
				if a2 >u t1 then
					movi @a1, core.VAL_NAN
				else
					movi @t1, 0x8000000000000000
					a1 ^= t1
				end
				mem64[stk - 8] = a1
				a0 = mem8[ip]
				ip += 1
				addr.near @t0, vmf_jt
				t1 = smem32[t0 + a0 * 4]
				t1 += t0
				if_arch x86
					jmp @t1  // advise:jumptable vmf_jt
				elseif_arch aarch64
					br @t1  // advise:jumptable vmf_jt
				end
			end
			if t0 == 5 then
				a2 = sext32(a1)
				if a2 == 0 then
					movi @t0, core.VAL_NEG_ZERO
					mem64[stk - 8] = t0
				else
					t0 = 0
					t0 -= a2
					a3 = sext32(t0)
					if a3 ~= t0 then
						// -(-2147483648) = +2147483648.0
						movi @t0, 0x41E0000000000000
						mem64[stk - 8] = t0
					else
						t0:32 := t0:32
						movi @t1, core.TAG_INT32
						t0 |= t1
						mem64[stk - 8] = t0
					end
				end
				a0 = mem8[ip]
				ip += 1
				addr.near @t0, vmf_jt
				t1 = smem32[t0 + a0 * 4]
				t1 += t0
				if_arch x86
					jmp @t1  // advise:jumptable vmf_jt
				elseif_arch aarch64
					br @t1  // advise:jumptable vmf_jt
				end
			end
			goto vmf_slow

		// 82: OP_NOT
		vmf_op_82:
			a1 = mem64[stk - 8]
			t0 := a1
			t0 = ~t0
			t0 >>= 48
			if t0 == 6 then
				a2:32 := a1:32
				if a2 == 3 then
					movi @t0, core.VAL_FALSE
				else
					movi @t0, core.VAL_TRUE
				end
			elseif t0 == 5 then
				a2:32 := a1:32
				if a2 == 0 then
					movi @t0, core.VAL_TRUE
				else
					movi @t0, core.VAL_FALSE
				end
			elseif t0 == 1 then
				a2 := a1
				a2 <<= 16
				a2 >>= 16
				t1 = mem16[a2 + OBJ_GC_FLAGS]
				t1 &= core.OBJ_FLAG_IS_HTMLDDA
				if t1 ~= 0 then
					movi @t0, core.VAL_TRUE
				else
					movi @t0, core.VAL_FALSE
				end
			else
				goto vmf_slow
			end
			mem64[stk - 8] = t0
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 85: OP_BITOR
		vmf_op_85:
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
				t0 := a1
				t0 = ~t0
				t0 >>= 48
				if t0 ~= 5 then
					if t0 <=u 6 then
						goto vmf_slow
					end
					t0 := a1
					movi @a3, 0x7FFFFFFFFFFFFFFF
					t0 &= a3
					movi @a3, 0x43D0000000000000
					if t0 >=u a3 then
						goto vmf_slow
					end
					if_arch x86
						movq xmm0, @a1
						cvttsd2si @a1, xmm0
					elseif_arch aarch64
						fmov d0, @a1
						fcvtzs @a1, d0
					end
				end
				t0 := a2
				t0 = ~t0
				t0 >>= 48
				if t0 ~= 5 then
					if t0 <=u 6 then
						goto vmf_slow
					end
					t0 := a2
					movi @a3, 0x7FFFFFFFFFFFFFFF
					t0 &= a3
					movi @a3, 0x43D0000000000000
					if t0 >=u a3 then
						goto vmf_slow
					end
					if_arch x86
						movq xmm0, @a2
						cvttsd2si @a2, xmm0
					elseif_arch aarch64
						fmov d0, @a2
						fcvtzs @a2, d0
					end
				end
				a1 |= a2
				a1:32 := a1:32
				a1 |= t1
				goto vmf_op85_st
			end
			a1 |= a2
vmf_op85_st:
			mem64[stk - 16] = a1
			stk -= 8
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 86: OP_BITXOR
		vmf_op_86:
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
				t0 := a1
				t0 = ~t0
				t0 >>= 48
				if t0 ~= 5 then
					if t0 <=u 6 then
						goto vmf_slow
					end
					t0 := a1
					movi @a3, 0x7FFFFFFFFFFFFFFF
					t0 &= a3
					movi @a3, 0x43D0000000000000
					if t0 >=u a3 then
						goto vmf_slow
					end
					if_arch x86
						movq xmm0, @a1
						cvttsd2si @a1, xmm0
					elseif_arch aarch64
						fmov d0, @a1
						fcvtzs @a1, d0
					end
				end
				t0 := a2
				t0 = ~t0
				t0 >>= 48
				if t0 ~= 5 then
					if t0 <=u 6 then
						goto vmf_slow
					end
					t0 := a2
					movi @a3, 0x7FFFFFFFFFFFFFFF
					t0 &= a3
					movi @a3, 0x43D0000000000000
					if t0 >=u a3 then
						goto vmf_slow
					end
					if_arch x86
						movq xmm0, @a2
						cvttsd2si @a2, xmm0
					elseif_arch aarch64
						fmov d0, @a2
						fcvtzs @a2, d0
					end
				end
				a1 ^= a2
				a1:32 := a1:32
				a1 |= t1
				goto vmf_op86_st
			end
			a1 ^= a2
			a1 |= t1
vmf_op86_st:
			mem64[stk - 16] = a1
			stk -= 8
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 87: OP_SHL
		vmf_op_87:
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
				t0 := a1
				t0 = ~t0
				t0 >>= 48
				if t0 ~= 5 then
					if t0 <=u 6 then
						goto vmf_slow
					end
					t0 := a1
					movi @a3, 0x7FFFFFFFFFFFFFFF
					t0 &= a3
					movi @a3, 0x43D0000000000000
					if t0 >=u a3 then
						goto vmf_slow
					end
					if_arch x86
						movq xmm0, @a1
						cvttsd2si @a1, xmm0
					elseif_arch aarch64
						fmov d0, @a1
						fcvtzs @a1, d0
					end
				end
				t0 := a2
				t0 = ~t0
				t0 >>= 48
				if t0 ~= 5 then
					if t0 <=u 6 then
						goto vmf_slow
					end
					t0 := a2
					movi @a3, 0x7FFFFFFFFFFFFFFF
					t0 &= a3
					movi @a3, 0x43D0000000000000
					if t0 >=u a3 then
						goto vmf_slow
					end
					if_arch x86
						movq xmm0, @a2
						cvttsd2si @a2, xmm0
					elseif_arch aarch64
						fmov d0, @a2
						fcvtzs @a2, d0
					end
				end
			end
			if_arch x86
				mov ecx, @a2:32
				shl @a1:32, cl
			elseif_arch aarch64
				lsl @a1:32, @a1:32, @a2:32
			end
			a1 |= t1
			mem64[stk - 16] = a1
			stk -= 8
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 88: OP_SHR
		vmf_op_88:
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
				t0 := a1
				t0 = ~t0
				t0 >>= 48
				if t0 ~= 5 then
					if t0 <=u 6 then
						goto vmf_slow
					end
					t0 := a1
					movi @a3, 0x7FFFFFFFFFFFFFFF
					t0 &= a3
					movi @a3, 0x43D0000000000000
					if t0 >=u a3 then
						goto vmf_slow
					end
					if_arch x86
						movq xmm0, @a1
						cvttsd2si @a1, xmm0
					elseif_arch aarch64
						fmov d0, @a1
						fcvtzs @a1, d0
					end
				end
				t0 := a2
				t0 = ~t0
				t0 >>= 48
				if t0 ~= 5 then
					if t0 <=u 6 then
						goto vmf_slow
					end
					t0 := a2
					movi @a3, 0x7FFFFFFFFFFFFFFF
					t0 &= a3
					movi @a3, 0x43D0000000000000
					if t0 >=u a3 then
						goto vmf_slow
					end
					if_arch x86
						movq xmm0, @a2
						cvttsd2si @a2, xmm0
					elseif_arch aarch64
						fmov d0, @a2
						fcvtzs @a2, d0
					end
				end
			end
			if_arch x86
				mov ecx, @a2:32
				sar @a1:32, cl
			elseif_arch aarch64
				asr @a1:32, @a1:32, @a2:32
			end
			a1 |= t1
			mem64[stk - 16] = a1
			stk -= 8
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 89: OP_USHR
		vmf_op_89:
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
				t0 := a1
				t0 = ~t0
				t0 >>= 48
				if t0 ~= 5 then
					if t0 <=u 6 then
						goto vmf_slow
					end
					t0 := a1
					movi @a3, 0x7FFFFFFFFFFFFFFF
					t0 &= a3
					movi @a3, 0x43D0000000000000
					if t0 >=u a3 then
						goto vmf_slow
					end
					if_arch x86
						movq xmm0, @a1
						cvttsd2si @a1, xmm0
					elseif_arch aarch64
						fmov d0, @a1
						fcvtzs @a1, d0
					end
				end
				t0 := a2
				t0 = ~t0
				t0 >>= 48
				if t0 ~= 5 then
					if t0 <=u 6 then
						goto vmf_slow
					end
					t0 := a2
					movi @a3, 0x7FFFFFFFFFFFFFFF
					t0 &= a3
					movi @a3, 0x43D0000000000000
					if t0 >=u a3 then
						goto vmf_slow
					end
					if_arch x86
						movq xmm0, @a2
						cvttsd2si @a2, xmm0
					elseif_arch aarch64
						fmov d0, @a2
						fcvtzs @a2, d0
					end
				end
			end
			if_arch x86
				mov ecx, @a2:32
				shr @a1:32, cl
			elseif_arch aarch64
				lsr @a1:32, @a1:32, @a2:32
			end
			movi @t0, 0x7FFFFFFF
			if a1 >u t0 then
				// Unsigned u32 >= 2^31 fits losslessly in f64
				a1:32 := a1:32
				if_arch x86
					cvtsi2sd xmm0, @a1
					movq @a1, xmm0
				elseif_arch aarch64
					ucvtf d0, @a1:32
					fmov @a1, d0
				end
			else
				a1 |= t1
			end
			mem64[stk - 16] = a1
			stk -= 8
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 92: OP_SEQ
		vmf_op_92:
			a1 = mem64[stk - 16]
			a2 = mem64[stk - 8]
			movi @t1, core.TAG_BASE
			if a1 <u t1 then
				goto vmf_slow
			end
			if a2 <u t1 then
				goto vmf_slow
			end
			if a1 == a2 then
				movi @t0, core.VAL_TRUE
			else
				t0 := a1
				t0 ^= a2
				t0 >>= 48
				if t0 == 0 then
					t0 := a1
					t0 = ~t0
					t0 >>= 48
					if t0 == 4 then
						goto vmf_slow
					end
					if t0 == 2 then
						goto vmf_slow
					end
				end
				movi @t0, core.VAL_FALSE
			end
			mem64[stk - 16] = t0
			stk -= 8
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 93: OP_SNE
		vmf_op_93:
			a1 = mem64[stk - 16]
			a2 = mem64[stk - 8]
			movi @t1, core.TAG_BASE
			if a1 <u t1 then
				goto vmf_slow
			end
			if a2 <u t1 then
				goto vmf_slow
			end
			if a1 == a2 then
				movi @t0, core.VAL_FALSE
			else
				t0 := a1
				t0 ^= a2
				t0 >>= 48
				if t0 == 0 then
					t0 := a1
					t0 = ~t0
					t0 >>= 48
					if t0 == 4 then
						goto vmf_slow
					end
					if t0 == 2 then
						goto vmf_slow
					end
				end
				movi @t0, core.VAL_TRUE
			end
			mem64[stk - 16] = t0
			stk -= 8
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// 94: OP_GE
		vmf_op_94:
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
				goto vmf_f64_bin
			end
			a1 = sext32(a1)
			a2 = sext32(a2)
			if a1 >=s a2 then
				movi @t0, core.VAL_TRUE
			else
				movi @t0, core.VAL_FALSE
			end
			mem64[stk - 16] = t0
			stk -= 8
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		// Shared IEEE-754 f64 arithmetic & comparison fast path (a0 = opcode: 9=ADD,10=SUB,11=MUL,76=DIV,13=LT,14=LE,15=GT,94=GE)
		vmf_f64_bin:
			a1 = mem64[stk - 16]
			a2 = mem64[stk - 8]
			// Unbox LHS (a1) -> xmm0 / d0
			t0 := a1
			t0 = ~t0
			t0 >>= 48
			if t0 >u 6 then
				if_arch x86
					movq xmm0, @a1
				elseif_arch aarch64
					fmov d0, @a1
				end
			elseif t0 == 5 then
				if_arch x86
					cvtsi2sd xmm0, @a1:32
				elseif_arch aarch64
					scvtf d0, @a1:32
				end
			else
				goto vmf_slow
			end
			// Unbox RHS (a2) -> xmm1 / d1
			t0 := a2
			t0 = ~t0
			t0 >>= 48
			if t0 >u 6 then
				if_arch x86
					movq xmm1, @a2
				elseif_arch aarch64
					fmov d1, @a2
				end
			elseif t0 == 5 then
				if_arch x86
					cvtsi2sd xmm1, @a2:32
				elseif_arch aarch64
					scvtf d1, @a2:32
				end
			else
				goto vmf_slow
			end
			// Dispatch on opcode in a0
			if a0 == 9 then
				if_arch x86
					addsd xmm0, xmm1
				elseif_arch aarch64
					fadd d0, d0, d1
				end
				goto .f64_store_num
			elseif a0 == 10 then
				if_arch x86
					subsd xmm0, xmm1
				elseif_arch aarch64
					fsub d0, d0, d1
				end
				goto .f64_store_num
			elseif a0 == 11 then
				if_arch x86
					mulsd xmm0, xmm1
				elseif_arch aarch64
					fmul d0, d0, d1
				end
				goto .f64_store_num
			elseif a0 == 76 then
				if_arch x86
					divsd xmm0, xmm1
				elseif_arch aarch64
					fdiv d0, d0, d1
				end
				goto .f64_store_num
			end
			// NaN-safe FP comparisons (13=LT, 14=LE, 15=GT, 94=GE)
			movi @t0, core.VAL_FALSE
			movi @t1, core.VAL_TRUE
			if a0 == 13 then
				if_arch x86
					ucomisd xmm1, xmm0
					cmova @t0, @t1
				elseif_arch aarch64
					fcmp d0, d1
					csel @t0, @t1, @t0, mi
				end
			elseif a0 == 14 then
				if_arch x86
					ucomisd xmm1, xmm0
					cmovae @t0, @t1
				elseif_arch aarch64
					fcmp d0, d1
					csel @t0, @t1, @t0, ls
				end
			elseif a0 == 15 then
				if_arch x86
					ucomisd xmm0, xmm1
					cmova @t0, @t1
				elseif_arch aarch64
					fcmp d0, d1
					csel @t0, @t1, @t0, gt
				end
			else
				if_arch x86
					ucomisd xmm0, xmm1
					cmovae @t0, @t1
				elseif_arch aarch64
					fcmp d0, d1
					csel @t0, @t1, @t0, ge
				end
			end
			mem64[stk - 16] = t0
			stk -= 8
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end
		.f64_store_num:
			if_arch x86
				movq @t0, xmm0
				movi @t1, core.VAL_NAN
				ucomisd xmm0, xmm0
				cmovp @t0, @t1
			elseif_arch aarch64
				fmov @t0, d0
				movi @t1, core.VAL_NAN
				fcmp d0, d0
				csel @t0, @t1, @t0, vs
			end
			mem64[stk - 16] = t0
			stk -= 8
			a0 = mem8[ip]
			ip += 1
			addr.near @t0, vmf_jt
			t1 = smem32[t0 + a0 * 4]
			t1 += t0
			if_arch x86
				jmp @t1  // advise:jumptable vmf_jt
			elseif_arch aarch64
				br @t1  // advise:jumptable vmf_jt
			end

		vmf_try_osr:
			a2 = mem32[pr + PR_FLAGS]
			a2 &= core.PROTO_JIT_SKIP
			if a2 ~= 0 then
				goto vmf_dispatch_fuel
			end
			a3 = mem32[pr + PR_HOT_COUNT]
			a3 += 1
			mem32[pr + PR_HOT_COUNT] = a3
			if a3 <u 64 then
				goto vmf_dispatch_fuel
			end
			t0 = mem64[stack + frame.code_base]
			a2 = ip
			a2 -= t0
			mem32[fr + FR_PC] = a2
			t0 = mem64[stack + frame.stack_mem]
			t1 = stk
			t1 -= t0
			t1 >>= 3
			mem32[vm_p + VM_STACK_TOP] = t1
			a0 := vm_p
			a1 := pr
			invoke jit.jit_try_osr
			if r0 == 0 then
				goto vmf_dispatch_fuel
			end
			a2 := r0
			a1 = mem64[pr + PR_JIT_BASE]
			a1 += 8
			a0 := vm_p
			invoke jtramp.jit_enter
			goto vmf_jit_handle_ret

		vmf_jit_handle_ret:
			if r1 == 0 then
				t0 = mem32[vm_p + VM_FRAME_TOP]
				t1 = mem64[stack + frame.stop_depth]
				if t0 <=u t1 then
					r1 = 0
					goto vmf_exit
				end
				t0 = mem64[vm_p + VM_STACK]
				t1 = mem32[vm_p + VM_STACK_TOP]
				mem64[t0 + t1 * 8] = r0
				t1 += 1
				mem32[vm_p + VM_STACK_TOP] = t1
				goto vmf_reload
			end
			if r1 == 2 then
				// JIT_RET_EXC: native exception thrown inside JIT — unwind through VM handlers
				a0 := vm_p
				a1 = mem64[stack + frame.stop_depth]
				invoke vm.vm_unwind_exception
				if r0 ~= 0 then
					goto vmf_reload
				end
				movi @r0, core.VAL_EXCEPTION
				r1 = 1
				goto vmf_exit
			end
			// JIT_RET_DEOPT: bump top frame proto deopt_count, blacklist if >= 48
			t0 = mem32[vm_p + VM_FRAME_TOP]
			if t0 ~= 0 then
				t0 -= 1
				t1 = 88
				t0 *= t1
				a0 = mem64[vm_p + VM_FRAMES]
				a0 += t0
				a1 = mem64[a0 + FR_PROTO]
				t0 = mem16[a1 + PR_DEOPT_COUNT]
				t0 += 1
				mem16[a1 + PR_DEOPT_COUNT] = t0
				if t0 >=u 96 then
					t1 = 0
					mem64[a1 + PR_JIT_CODE] = t1
					t0 = mem32[a1 + PR_FLAGS]
					t0 |= core.PROTO_JIT_SKIP
					mem32[a1 + PR_FLAGS] = t0
				end
			end
			goto vmf_reload

		// 171: OP_SWITCH_I32 u32 sw_off
		vmf_op_171:
			a2 = mem32[ip]
			stk -= 8
			a0 = mem64[stk]
			a1 = mem64[pr + PR_SW_DATA]
			a2 <<= 2
			a1 += a2
			t0 := a0
			t0 >>= 48
			t1 = 0xFFFA
			if t0 == t1 then
				a0:32 := a0:32
				goto .op_171_i32
			end
			t1 = 0xFFF8
			if t0 <u t1 then
				if_arch x86
					movq xmm0, @a0
					cvttsd2si @t0:32, xmm0
					cvtsi2sd xmm1, @t0:32
					ucomisd xmm0, xmm1
					jp .op_171_def
					jne .op_171_def
				elseif_arch aarch64
					fmov d0, @a0
					fcvtzs @t0:32, d0
					scvtf d1, @t0:32
					fcmp d0, d1
					b.ne .op_171_def
				end
				a0:32 := t0:32
				goto .op_171_i32
			end
		.op_171_def:
			a0 = mem32[a1 + 8]
			goto .op_171_jump
		.op_171_i32:
			t0 = mem32[a1]
			a0:32 -= t0:32
			t1 = mem32[a1 + 4]
			if a0 >u t1 then
				goto .op_171_def
			end
			a1 += 12
			a0 = mem32[a1 + a0 * 4]
		.op_171_jump:
			t0 = mem64[stack + frame.code_base]
			ip = t0
			ip += a0
			goto vmf_dispatch_fuel

		vmf_slow:
			mem64[stack + frame.save_op] = a0
			t0 = mem32[vm_p + VM_FRAME_TOP]
			mem64[stack + frame.save_ft] = t0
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
				goto vmf_exit
			end
			t0 = mem32[vm_p + VM_FRAME_TOP]
			t1 = mem64[stack + frame.save_ft]
			if t0 >u t1 then
				goto vmf_check_entry_jit
			end
			goto vmf_reload

		vmf_exit:
			if_arch x86
				movdqu xmm1, [rsp + frame.save_fp + 16]
				movdqu xmm0, [rsp + frame.save_fp]
			elseif_arch aarch64
				ldp q0, q1, [sp, #frame.save_fp]
			end
		end
		ret
	end

end
