// tests/exe_smoke.asm — Dual-Arch Freestanding EXE1 Smoke Binary (Ruby OS target)
// Proves full Espresso ECMAScript evaluation in a zero-OS strict-W^X EXE1 binary!

import "espresso/lib.asm" as espresso

export _start

region rodata, alloc, align=8
	smoke_src: byte "console.log(1 + 2)", 0
	smoke_len = 18
	emit espresso.rodata
end

region bss, write, nobits, align=16
	smoke_vm:   reserve u8[espresso.ESPRESSO_VM_SIZE]
	smoke_heap: reserve u8[262144]
	smoke_out:  reserve u8[256]
end

region text, exec, align=16
_start:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4
		frame save abi.lr, align 16
			addr @a0, smoke_vm
			addr @a1, smoke_heap
			movi @a2, 262144
			invoke espresso.espresso_init

			addr @a0, smoke_vm
			addr @a1, smoke_out
			movi @a2, 256
			invoke espresso.espresso_set_output

			addr @a0, smoke_vm
			addr @a1, smoke_src
			movi @a2, smoke_len
			movi @a3, 0
			movi @a4, 0
			invoke espresso.espresso_eval

			addr @a0, smoke_vm
			invoke espresso.espresso_destroy
		end
		ret
	end
	emit espresso.text
end
