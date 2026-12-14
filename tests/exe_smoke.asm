// tests/exe_smoke.asm — Dual-Arch Freestanding EXE1 Smoke Binary (Ruby OS target)

import "espresso/lib.asm" as espresso

export _start

region rodata, alloc, align=8
	emit espresso.rodata
end

region bss, write, nobits, align=16
	smoke_vm:   reserve u8[espresso.ESPRESSO_VM_SIZE]
	smoke_heap: reserve u8[65536]
end

region text, exec, align=16
_start:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2
		frame save abi.lr, align 16
			addr @a0, smoke_vm
			addr @a1, smoke_heap
			movi @a2, 65536
			invoke espresso.espresso_init

			addr @a0, smoke_vm
			invoke espresso.espresso_gc_collect

			addr @a0, smoke_vm
			invoke espresso.espresso_destroy
		end
		ret
	end
	emit espresso.text
end
