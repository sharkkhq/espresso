// cli/espresso.asm — Cross-Platform Standalone Espresso ECMAScript CLI
// Targets: sysv_x64, aapcs64 (Linux ELF64), darwin_a64, darwin_x64 (macOS Mach-O),
//          win64_x64, win64_a64 (Windows PE32+).
//
// Usage:
//   espresso -e <code>       Evaluate JavaScript string
//   espresso -               Read and evaluate JavaScript from stdin
//   espresso <file.js>       Read and evaluate JavaScript file
//   Options: --strict, --module, --fuel <N>, --version

import "std/host_exe.asm" as host
import "std/os/io.asm" as osio
import "std/os/time.asm" as ostime
import "std/os/fs.asm" as osfs
import "std/os/vm.asm" as osvm
import "std/atomic.asm" as atom
import "std/os/sync.asm" as sync
import "std/os/thread.asm" as thread
import "std/mem.asm" as mem
import "std/crypto/random.asm" as osrand
import "espresso/lib.asm" as espresso
import "cli/agent_host.asm" as aghost

STDIN_FD        = 0
STDOUT_FD       = 1
STDERR_FD       = 2
INIT_HEAP_BYTES = 1048576  // 1 MiB initial arena (grows dynamically via osvm.alloc_rw!)
JIT_SLAB_SIZE   = 65536    // 64 KiB shared RX JIT slab
JIT_SLAB_LIMIT  = 32768    // pack functions <= 32 KiB into slabs
JIT_SLAB_MAX    = 128      // static slab table entries (covers 8 MiB of packed code)
JIT_SLAB_ENTRY  = 24       // { base: u64, used: u64, live_cnt: u64 }
JIT_SLAB_BYTES  = 3072     // JIT_SLAB_MAX * JIT_SLAB_ENTRY

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=main)

contract host_alloc_pages
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end

contract host_free_pages
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end

contract host_publish_jit
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0, abi.ret1
	clobbers  abi.volatile_gp, flags
	stack_net 0
end

contract host_free_jit
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end

contract host_write_stdout
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end

contract host_now_ms
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end

contract host_mono_ns
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end

contract host_sleep_ms
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end

contract host_sleep_ns
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end

contract host_random_u64
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end

contract host_read_file
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end

contract cstr_len
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.arg0, abi.t0, abi.t1, flags
	stack_max 0
	stack_net 0
end

contract cstr_eq
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.arg0, abi.arg1, abi.t0, abi.t1, flags
	stack_max 0
	stack_net 0
end

contract parse_u64
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.arg0, abi.arg1, abi.t0, abi.t1, flags
	stack_max 0
	stack_net 0
end

contract read_all_fd
	inputs    abi.arg0
	outputs   abi.ret0, abi.ret1
	clobbers  abi.volatile_gp, flags
	stack_net 0
end

contract _write_fd
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_net 0
end

contract main
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end

// ---- Host OS Callbacks (OS-agnostic core <-> std/os/*) ----

align 4
host_alloc_pages:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1
		frame save abi.lr, align 16
			a0 := a1
			invoke osvm.alloc_rw
		end
		ret
	end

align 4
host_free_pages:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2
		frame save abi.lr, align 16
			a0 := a1
			a1 := a2
			invoke osvm.free
		end
		ret
	end

// Strict-W^X JIT publish hook: (ctx, src, len) -> (rx_ptr, mapped_sz)
align 4
if_abi linux
host_publish_jit:
	do
		let src @ abi.s0, len @ abi.s1, alen @ abi.s2
		let slot @ abi.s3, dst @ abi.s4
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2
		let r0 @ abi.ret0, r1 @ abi.ret1, t0 @ abi.t0, t1 @ abi.t1
		frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, locals(msz: u64), align 16
			src := a1
			len := a2
			if src == 0 then
				r0 = 0
				r1 = 0
				goto .done
			end
			if len == 0 then
				r0 = 0
				r1 = 0
				goto .done
			end
			movi @t0, JIT_SLAB_LIMIT
			if len >u t0 then
				goto .standalone
			end
			alen := len
			alen += 15
			alen &= -16
			// Fast path: bump-allocate from active slab if it fits
			addr @t0, g_jit_cur_slot
			slot = mem64[t0]
			if slot == 0 then
				goto .find_slot
			end
			t0 = mem64[slot]
			if t0 == 0 then
				goto .find_slot
			end
			t1 = mem64[slot + 8]
			t1 += alen
			movi @t0, JIT_SLAB_SIZE
			if t1 >u t0 then
				goto .find_slot
			end
			goto .use_slot
		.find_slot:
			addr @t0, g_jit_slabs
			slot = t0
			movi @t1, JIT_SLAB_BYTES
			t1 += t0
		.scan_slots:
			if slot >=u t1 then
				goto .standalone
			end
			t0 = mem64[slot]
			if t0 == 0 then
				goto .alloc_slab
			end
			slot += JIT_SLAB_ENTRY
			goto .scan_slots
		.alloc_slab:
			movi @a0, JIT_SLAB_SIZE
			invoke osvm.jit_alloc
			t0 := r0
			if t0 == 0 then
				goto .standalone
			end
			mem64[slot] = t0
			t0 = 0
			mem64[slot + 8] = t0
			mem64[slot + 16] = t0
			addr @t0, g_jit_cur_slot
			mem64[t0] = slot
		.use_slot:
			dst = mem64[slot]
			t0 = mem64[slot + 8]
			dst += t0
			a0 = mem64[slot]
			movi @a1, JIT_SLAB_SIZE
			a2 = 0
			invoke osvm.jit_write_begin
			if r0 <s 0 then
				goto .slab_fail
			end
			a0 := dst
			a1 := src
			a2 := len
			invoke mem.copy
			a0 = mem64[slot]
			movi @a1, JIT_SLAB_SIZE
			a2 = 0
			invoke osvm.jit_seal
			if r0 <s 0 then
				goto .slab_fail
			end
			t0 = mem64[slot + 8]
			t0 += alen
			mem64[slot + 8] = t0
			t0 = mem64[slot + 16]
			t0 += 1
			mem64[slot + 16] = t0
			r0 := dst
			r1 := alen
			goto .done
		.slab_fail:
			t0 = mem64[slot + 16]
			if t0 ~= 0 then
				a0 = mem64[slot]
				movi @a1, JIT_SLAB_SIZE
				a2 = 0
				invoke osvm.jit_seal
				r0 = 0
				r1 = 0
				goto .done
			end
			a0 = mem64[slot]
			movi @a1, JIT_SLAB_SIZE
			invoke osvm.jit_free
			t0 = 0
			mem64[slot] = t0
			mem64[slot + 8] = t0
			mem64[slot + 16] = t0
			addr @t0, g_jit_cur_slot
			t1 = mem64[t0]
			if t1 == slot then
				t1 = 0
				mem64[t0] = t1
			end
			r0 = 0
			r1 = 0
			goto .done
		.standalone:
			t0 := len
			t0 += 4095
			t0 &= -4096
			mem64[stack + frame.msz] = t0
			a0 := t0
			invoke osvm.jit_alloc
			dst := r0
			if dst == 0 then
				r0 = 0
				r1 = 0
				goto .done
			end
			a0 := dst
			a1 = mem64[stack + frame.msz]
			a2 = 0
			invoke osvm.jit_write_begin
			if r0 <s 0 then
				goto .standalone_fail
			end
			a0 := dst
			a1 := src
			a2 := len
			invoke mem.copy
			a0 := dst
			a1 = mem64[stack + frame.msz]
			a2 = 0
			invoke osvm.jit_seal
			if r0 <s 0 then
				goto .standalone_fail
			end
			r0 := dst
			r1 = mem64[stack + frame.msz]
			goto .done
		.standalone_fail:
			a0 := dst
			a1 = mem64[stack + frame.msz]
			invoke osvm.jit_free
			r0 = 0
			r1 = 0
		.done:
		end
		ret
	end
else
host_publish_jit:
	do
		let r0 @ abi.ret0, r1 @ abi.ret1
		r0 = 0
		r1 = 0
		ret
	end
end

align 4
host_free_jit:
	do
		let rx @ abi.s0, msz @ abi.s1, slot @ abi.s2, endp @ abi.s3
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2
		let r0 @ abi.ret0, t0 @ abi.t0, t1 @ abi.t1
		frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, align 16
			rx := a1
			msz := a2
			if rx == 0 then
				r0 = 0
				goto .done
			end
			if msz == 0 then
				r0 = 0
				goto .done
			end
			addr @t0, g_jit_slabs
			slot = t0
			movi @t1, JIT_SLAB_BYTES
			t1 += t0
			endp = t1
		.scan_slabs:
			if slot >=u endp then
				goto .standalone_free
			end
			t0 = mem64[slot]
			if t0 ~= 0 then
				t1 = rx
				t1 -= t0
				movi @a0, JIT_SLAB_SIZE
				if t1 <u a0 then
					t0 = mem64[slot + 16]
					if t0 == 0 then
						r0 = 0
						goto .done
					end
					t0 -= 1
					mem64[slot + 16] = t0
					if t0 ~= 0 then
						r0 = 0
						goto .done
					end
					a0 = mem64[slot]
					movi @a1, JIT_SLAB_SIZE
					invoke osvm.jit_free
					t0 = 0
					mem64[slot] = t0
					mem64[slot + 8] = t0
					mem64[slot + 16] = t0
					addr @t0, g_jit_cur_slot
					t1 = mem64[t0]
					if t1 == slot then
						t1 = 0
						mem64[t0] = t1
					end
					r0 = 0
					goto .done
				end
			end
			slot += JIT_SLAB_ENTRY
			goto .scan_slabs
		.standalone_free:
			a0 := rx
			a1 := msz
			invoke osvm.jit_free
		.done:
		end
		ret
	end

align 4
_write_fd:
	do
		frame save abi.lr, align 16
			invoke osio.write_all
		end
		ret
	end

align 4
host_write_stdout:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2
		frame save abi.lr, align 16
			// (ctx, ptr, len) -> write_all(STDOUT_FD, ptr, len)
			movi @a0, STDOUT_FD
			invoke osio.write_all
		end
		ret
	end

align 4
host_now_ms:
	do
		let r0 @ abi.ret0, t0 @ abi.t0
		frame save abi.lr, align 16
			invoke ostime.clock_realtime_ns
			movi @t0, 1000000
			if_arch x86
				xor edx, edx
				div @t0
			elseif_arch aarch64
				udiv @r0, @r0, @t0
			end
		end
		ret
	end

align 4
host_mono_ns:
	do
		frame save abi.lr, align 16
			invoke ostime.clock_monotonic_ns
		end
		ret
	end

align 4
host_sleep_ms:
	do
		let ms @ abi.s0
		let a0 @ abi.arg0, a1 @ abi.arg1, r0 @ abi.ret0, t0 @ abi.t0
		frame save abi.lr, abi.s0, align 16
			ms := a1
			if ms == 0 then
				r0 = 0
				goto .done
			end
			invoke ostime.clock_monotonic_ns
			movi @t0, 1000000
			ms *= t0
			a0 := r0
			a0 += ms
			invoke ostime.sleep_until_ns
		.done:
		end
		ret
	end

align 4
host_sleep_ns:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, r0 @ abi.ret0
		frame save abi.lr, align 16
			if a1 == 0 then
				r0 = 0
				goto .done
			end
			a0 := a1
			invoke ostime.sleep_ns
		.done:
		end
		ret
	end

align 4
host_random_u64:
	do
		frame save abi.lr, align 16
			invoke osrand.u64
		end
		ret
	end

// OS-agnostic module file reader: (ctx, path_cstr, dst_buf) -> i64
//   dst_buf == 0: returns file size (>= 0) or -1 if missing / directory
//   dst_buf != 0: cap = mem64[dst_buf], reads file into dst_buf[0..cap], returns bytes read or < 0
align 4
host_read_file:
	do
		let path @ abi.s0, dst @ abi.s1
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, r0 @ abi.ret0
		frame save abi.lr, abi.s0, abi.s1, align 16
			path := a1
			dst := a2
			if dst == 0 then
				a0 := path
				invoke osfs.is_dir
				if r0 ~= 0 then
					r0 = -1
					goto .done
				end
				a0 := path
				invoke osfs.file_size
				goto .done
			end
			a2 = mem64[dst]
			a0 := path
			a1 := dst
			invoke osfs.read_file_buf
		.done:
		end
		ret
	end

// ---- CLI String & I/O Helpers ----

align 4
cstr_len:
	do
		let p @ abi.arg0, n @ abi.t0, c @ abi.t1, r0 @ abi.ret0
		n = 0
		repeat
			c = mem8[p + n]
			if c == 0 then
				break
			end
			n += 1
		until c == 0
		r0 := n
		ret
	end

align 4
cstr_eq:
	do
		let a @ abi.arg0, b @ abi.arg1, ca @ abi.t0, cb @ abi.t1, r0 @ abi.ret0
		repeat
			ca = mem8[a]
			cb = mem8[b]
			if ca ~= cb then
				r0 = 0
				ret
			end
			if ca == 0 then
				r0 = 1
				ret
			end
			a += 1
			b += 1
		until ca == 0
		r0 = 1
		ret
	end

align 4
parse_u64:
	do
		let p @ abi.arg0, ten @ abi.arg1, acc @ abi.t0, c @ abi.t1, r0 @ abi.ret0
		acc = 0
		ten = 10
		repeat
			c = mem8[p]
			if c <u 0x30 then
				break
			end
			if c >u 0x39 then
				break
			end
			acc *= ten
			c -= 0x30
			acc += c
			p += 1
		until p == 0
		r0 := acc
		ret
	end

// Dynamically reads all bytes from fd (uncapped, grows via osvm.remap!) -> (ptr, len)
align 4
read_all_fd:
	do
		let fd @ abi.s0, buf @ abi.s1, cap @ abi.s2, len @ abi.s3, ncap @ abi.s4
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2
		let r0 @ abi.ret0, r1 @ abi.ret1, t0 @ abi.t0
		frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, align 16
			fd := a0
			movi @cap, 65536
			len = 0
			a0 := cap
			invoke osvm.alloc_rw
			buf := r0
			if buf == 0 then
				r0 = 0
				r1 = 0
				goto .done
			end
			repeat
				t0 := cap
				t0 -= len
				if t0 <u 2048 then
					ncap := cap
					ncap <<= 1
					a0 := buf
					a1 := cap
					a2 := ncap
					invoke osvm.remap
					if r0 == 0 then
						r0 := buf
						r1 := len
						goto .done
					end
					buf := r0
					cap := ncap
					t0 := cap
					t0 -= len
				end
				a0 := fd
				a1 := buf
				a1 += len
				a2 := t0
				invoke osio.read
				if r0 <=s 0 then
					break
				end
				len += r0
			until r0 <=s 0
			r0 := buf
			r1 := len
		.done:
		end
		ret
	end

// ---- Main Entry ----

align 4
main:
	do
		let argc @ abi.s0, argv @ abi.s1, arg_i @ abi.s2
		let src_ptr @ abi.s3, src_len @ abi.s4
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4
		let r0 @ abi.ret0, r1 @ abi.ret1, t0 @ abi.t0, t1 @ abi.t1
		frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, locals(strict: u64, is_mod: u64, fuel: u64, from_stdin: u64, file_path: u64, heap_ptr: u64, no_jit: u64, max_mem: u64, base_dir: u64, t262: u64, preload_ptr: u64, preload_len: u64, preload_path: u64, no_can_block: u64, main_ag: u64, gc_verify: u64), align 16
			argc := a0
			argv := a1
			t0 = 0
			mem64[stack + frame.strict] = t0
			mem64[stack + frame.is_mod] = t0
			mem64[stack + frame.fuel] = t0
			mem64[stack + frame.from_stdin] = t0
			mem64[stack + frame.file_path] = t0
			mem64[stack + frame.no_jit] = t0
			mem64[stack + frame.max_mem] = t0
			mem64[stack + frame.base_dir] = t0
			mem64[stack + frame.t262] = t0
			mem64[stack + frame.preload_ptr] = t0
			mem64[stack + frame.preload_len] = t0
			mem64[stack + frame.preload_path] = t0
			mem64[stack + frame.no_can_block] = t0
			mem64[stack + frame.main_ag] = t0
			mem64[stack + frame.gc_verify] = t0
			src_ptr = 0
			src_len = 0

			arg_i = 1
			while arg_i <u argc do
				t0 := arg_i
				t0 <<= 3
				a0 = mem64[argv + t0]
				// Check --version
				addr @a1, s_flag_ver
				invoke cstr_eq
				if r0 ~= 0 then
					movi @a0, STDOUT_FD
					addr @a1, msg_version
					movi @a2, 15
					invoke _write_fd
					r0 = 0
					goto .exit
				end
				// Check --strict
				t0 := arg_i
				t0 <<= 3
				a0 = mem64[argv + t0]
				addr @a1, s_flag_strict
				invoke cstr_eq
				if r0 ~= 0 then
					t0 = 1
					mem64[stack + frame.strict] = t0
					arg_i += 1
					continue
				end
				// Check --module
				t0 := arg_i
				t0 <<= 3
				a0 = mem64[argv + t0]
				addr @a1, s_flag_module
				invoke cstr_eq
				if r0 ~= 0 then
					t0 = 1
					mem64[stack + frame.is_mod] = t0
					arg_i += 1
					continue
				end
				// Check --no-jit
				t0 := arg_i
				t0 <<= 3
				a0 = mem64[argv + t0]
				addr @a1, s_flag_nojit
				invoke cstr_eq
				if r0 ~= 0 then
					t0 = 1
					mem64[stack + frame.no_jit] = t0
					arg_i += 1
					continue
				end
				// Check --gc-verify
				t0 := arg_i
				t0 <<= 3
				a0 = mem64[argv + t0]
				addr @a1, s_flag_gcverify
				invoke cstr_eq
				if r0 ~= 0 then
					t0 = 1
					mem64[stack + frame.gc_verify] = t0
					arg_i += 1
					continue
				end
				// Check --test262
				t0 := arg_i
				t0 <<= 3
				a0 = mem64[argv + t0]
				addr @a1, s_flag_test262
				invoke cstr_eq
				if r0 ~= 0 then
					t0 = 1
					mem64[stack + frame.t262] = t0
					arg_i += 1
					continue
				end
				// Check --no-can-block
				t0 := arg_i
				t0 <<= 3
				a0 = mem64[argv + t0]
				addr @a1, s_flag_nocanblock
				invoke cstr_eq
				if r0 ~= 0 then
					t0 = 1
					mem64[stack + frame.no_can_block] = t0
					arg_i += 1
					continue
				end
				// Check --fuel <N>
				t0 := arg_i
				t0 <<= 3
				a0 = mem64[argv + t0]
				addr @a1, s_flag_fuel
				invoke cstr_eq
				if r0 ~= 0 then
					arg_i += 1
					if arg_i <u argc then
						t0 := arg_i
						t0 <<= 3
						a0 = mem64[argv + t0]
						invoke parse_u64
						mem64[stack + frame.fuel] = r0
					end
					arg_i += 1
					continue
				end
				// Check --max-memory <N>
				t0 := arg_i
				t0 <<= 3
				a0 = mem64[argv + t0]
				addr @a1, s_flag_maxmem
				invoke cstr_eq
				if r0 ~= 0 then
					arg_i += 1
					if arg_i <u argc then
						t0 := arg_i
						t0 <<= 3
						a0 = mem64[argv + t0]
						invoke parse_u64
						mem64[stack + frame.max_mem] = r0
					end
					arg_i += 1
					continue
				end
				// Check --base-dir <dir>
				t0 := arg_i
				t0 <<= 3
				a0 = mem64[argv + t0]
				addr @a1, s_flag_basedir
				invoke cstr_eq
				if r0 ~= 0 then
					arg_i += 1
					if arg_i <u argc then
						t0 := arg_i
						t0 <<= 3
						t1 = mem64[argv + t0]
						mem64[stack + frame.base_dir] = t1
					end
					arg_i += 1
					continue
				end
				// Check --preload <file>
				t0 := arg_i
				t0 <<= 3
				a0 = mem64[argv + t0]
				addr @a1, s_flag_preload
				invoke cstr_eq
				if r0 ~= 0 then
					arg_i += 1
					if arg_i <u argc then
						t0 := arg_i
						t0 <<= 3
						t1 = mem64[argv + t0]
						mem64[stack + frame.preload_path] = t1
					end
					arg_i += 1
					continue
				end
				// Check -e <code>
				t0 := arg_i
				t0 <<= 3
				a0 = mem64[argv + t0]
				addr @a1, s_flag_e
				invoke cstr_eq
				if r0 ~= 0 then
					arg_i += 1
					if arg_i <u argc then
						t0 := arg_i
						t0 <<= 3
						src_ptr = mem64[argv + t0]
						a0 := src_ptr
						invoke cstr_len
						src_len := r0
					end
					arg_i += 1
					continue
				end
				// Check - (stdin)
				t0 := arg_i
				t0 <<= 3
				a0 = mem64[argv + t0]
				addr @a1, s_flag_dash
				invoke cstr_eq
				if r0 ~= 0 then
					t0 = 1
					mem64[stack + frame.from_stdin] = t0
					arg_i += 1
					continue
				end
				// Otherwise treat as script file path
				t0 := arg_i
				t0 <<= 3
				t1 = mem64[argv + t0]
				mem64[stack + frame.file_path] = t1
				arg_i += 1
			end

			// If both -e <code> and a file/stdin are given, treat -e as preload script!
			if src_ptr ~= 0 then
				t0 = mem64[stack + frame.from_stdin]
				t1 = mem64[stack + frame.file_path]
				if t0 ~= 0 then
					mem64[stack + frame.preload_ptr] = src_ptr
					mem64[stack + frame.preload_len] = src_len
					src_ptr = 0
					src_len = 0
				elseif t1 ~= 0 then
					mem64[stack + frame.preload_ptr] = src_ptr
					mem64[stack + frame.preload_len] = src_len
					src_ptr = 0
					src_len = 0
				end
			end

			// Load --preload <file> if specified
			t1 = mem64[stack + frame.preload_path]
			if t1 ~= 0 then
				a0 := t1
				invoke osfs.open_ro
				if r0 <s 0 then
					movi @a0, STDERR_FD
					addr @a1, msg_open_err
					movi @a2, 26
					invoke _write_fd
					r0 = 1
					goto .exit
				end
				t0 := r0
				a0 := t0
				invoke read_all_fd
				mem64[stack + frame.preload_ptr] = r0
				mem64[stack + frame.preload_len] = r1
			end

			// Load source from stdin or file if not provided via -e
			if src_ptr == 0 then
				t0 = mem64[stack + frame.from_stdin]
				t1 = mem64[stack + frame.file_path]
				if t0 ~= 0 then
					movi @a0, STDIN_FD
					invoke read_all_fd
					src_ptr := r0
					src_len := r1
				elseif t1 ~= 0 then
					a0 := t1
					invoke osfs.open_ro
					if r0 <s 0 then
						movi @a0, STDERR_FD
						addr @a1, msg_open_err
						movi @a2, 26
						invoke _write_fd
						r0 = 1
						goto .exit
					end
					t0 := r0
					a0 := t0
					invoke read_all_fd
					src_ptr := r0
					src_len := r1
				else
					// Default: read stdin
					movi @a0, STDIN_FD
					invoke read_all_fd
					src_ptr := r0
					src_len := r1
				end
			end

			// Allocate initial 1 MiB heap via OS VM (grows dynamically with zero cap!)
			movi @a0, INIT_HEAP_BYTES
			invoke osvm.alloc_rw
			if r0 == 0 then
				r0 = 4
				goto .exit
			end
			mem64[stack + frame.heap_ptr] = r0

			// Initialize Espresso VM
			a1 := r0
			addr @a0, cli_vm
			movi @a2, INIT_HEAP_BYTES
			invoke espresso.espresso_init
			if r0 ~= 0 then
				r0 = 4
				goto .exit
			end

			// Wire OS hooks (dynamic pages, stdout, realtime clock, CSPRNG)
			addr @a0, cli_vm
			addr @a1, host_alloc_pages
			addr @a2, host_free_pages
			invoke espresso.espresso_set_page_hooks

			addr @a0, cli_vm
			addr @a1, host_write_stdout
			invoke espresso.espresso_set_write_hook

			addr @a0, cli_vm
			addr @a1, host_now_ms
			invoke espresso.espresso_set_time_hook

			addr @a0, cli_vm
			addr @a1, host_mono_ns
			invoke espresso.espresso_set_mono_clock_hook

			addr @a0, cli_vm
			addr @a1, host_sleep_ms
			invoke espresso.espresso_set_sleep_hook

			addr @a0, cli_vm
			addr @a1, host_sleep_ns
			invoke espresso.espresso_set_sleep_ns_hook

			addr @a0, cli_vm
			addr @a1, host_random_u64
			invoke espresso.espresso_set_random_hook

			addr @a0, cli_vm
			addr @a1, host_read_file
			invoke espresso.espresso_set_module_hook

			t0 = mem64[stack + frame.base_dir]
			if t0 ~= 0 then
				a0 := t0
				invoke cstr_len
				a2 := r0
				addr @a0, cli_vm
				a1 = mem64[stack + frame.base_dir]
				invoke espresso.espresso_set_base_dir
			else
				t0 = mem64[stack + frame.file_path]
				if t0 ~= 0 then
					a0 := t0
					invoke cstr_len
					// Find last '/' in file_path[0..r0)
					t1 := r0
					while t1 >u 0 do
						t1 -= 1
						t0 = mem64[stack + frame.file_path]
						a2 = mem8[t0 + t1]
						if a2 == 0x2F then
							if t1 == 0 then
								t1 = 1
							end
							addr @a0, cli_vm
							a1 := t0
							a2 := t1
							invoke espresso.espresso_set_base_dir
							goto .base_dir_done
						end
					end
					addr @a0, cli_vm
					addr @a1, s_dot
					a2 = 1
					invoke espresso.espresso_set_base_dir
				end
			end
			.base_dir_done:

			t0 = mem64[stack + frame.file_path]
			if t0 ~= 0 then
				a0 := t0
				invoke cstr_len
				a2 := r0
				addr @a0, cli_vm
				a1 = mem64[stack + frame.file_path]
				invoke espresso.espresso_set_module_path
			end

			t0 = mem64[stack + frame.max_mem]
			if t0 ~= 0 then
				addr @a0, cli_vm
				a1 := t0
				invoke espresso.espresso_set_max_memory
			end
			t0 = mem64[stack + frame.gc_verify]
			if t0 ~= 0 then
				addr @a0, cli_vm
				invoke espresso.espresso_enable_gc_verify
			end

			t0 = mem64[stack + frame.no_jit]
			if t0 == 0 then
				addr @a0, cli_vm
				addr @a1, host_publish_jit
				addr @a2, host_free_jit
				a3 = 0
				invoke espresso.espresso_enable_jit
			end

			t0 = mem64[stack + frame.fuel]
			if t0 ~= 0 then
				addr @a0, cli_vm
				a1 := t0
				invoke espresso.espresso_set_fuel
			end

			t0 = mem64[stack + frame.t262]
			if t0 ~= 0 then
				addr @a0, cli_vm
				invoke espresso.espresso_install_test262
			end

			// Initialize multi-threaded AgentCoordinator & wire AgentHooks
			addr @a0, cli_host_fns
			addr @t0, host_alloc_pages
			mem64[a0 + aghost.CliHostFns.alloc_pages_fn] = t0
			addr @t0, host_free_pages
			mem64[a0 + aghost.CliHostFns.free_pages_fn] = t0
			addr @t0, host_write_stdout
			mem64[a0 + aghost.CliHostFns.write_fn] = t0
			addr @t0, host_now_ms
			mem64[a0 + aghost.CliHostFns.now_ms_fn] = t0
			addr @t0, host_mono_ns
			mem64[a0 + aghost.CliHostFns.mono_ns_fn] = t0
			addr @t0, host_sleep_ms
			mem64[a0 + aghost.CliHostFns.sleep_ms_fn] = t0
			addr @t0, host_sleep_ns
			mem64[a0 + aghost.CliHostFns.sleep_ns_fn] = t0
			addr @t0, host_random_u64
			mem64[a0 + aghost.CliHostFns.random_fn] = t0
			addr @t0, aghost.worker_thread_entry
			mem64[a0 + aghost.CliHostFns.worker_tramp] = t0
			addr @t0, aghost.cb_os_alloc
			mem64[a0 + aghost.CliHostFns.os_alloc_fn] = t0
			addr @t0, aghost.cb_os_free
			mem64[a0 + aghost.CliHostFns.os_free_fn] = t0
			addr @t0, aghost.cb_wait_sync
			mem64[a0 + aghost.CliHostFns.wait_sync_fn] = t0
			addr @t0, aghost.cb_notify
			mem64[a0 + aghost.CliHostFns.notify_fn] = t0
			addr @t0, aghost.cb_wait_async_reg
			mem64[a0 + aghost.CliHostFns.wait_areg_fn] = t0
			addr @t0, aghost.cb_wait_async_poll
			mem64[a0 + aghost.CliHostFns.wait_apoll_fn] = t0
			addr @t0, aghost.cb_wait_async_cancel
			mem64[a0 + aghost.CliHostFns.wait_acanc_fn] = t0
			addr @t0, aghost.cb_wait_vm_event
			mem64[a0 + aghost.CliHostFns.wait_vmev_fn] = t0
			addr @t0, aghost.cb_agent_start
			mem64[a0 + aghost.CliHostFns.ag_start_fn] = t0
			addr @t0, aghost.cb_agent_broadcast
			mem64[a0 + aghost.CliHostFns.ag_bcast_fn] = t0
			addr @t0, aghost.cb_agent_recv_bcast
			mem64[a0 + aghost.CliHostFns.ag_recv_fn] = t0
			addr @t0, aghost.cb_agent_report
			mem64[a0 + aghost.CliHostFns.ag_report_fn] = t0
			addr @t0, aghost.cb_agent_get_report
			mem64[a0 + aghost.CliHostFns.ag_getrep_fn] = t0
			addr @t0, aghost.cb_agent_leaving
			mem64[a0 + aghost.CliHostFns.ag_leave_fn] = t0
			t0 = mem64[stack + frame.max_mem]
			mem64[a0 + aghost.CliHostFns.max_memory] = t0
			t0 = mem64[stack + frame.fuel]
			mem64[a0 + aghost.CliHostFns.fuel_limit] = t0
			t0 = mem64[stack + frame.no_can_block]
			if t0 ~= 0 then
				t1 = 0
			else
				t1 = 1
			end
			mem64[a0 + aghost.CliHostFns.can_block] = t1
			invoke aghost.agent_host_init
			mem64[stack + frame.main_ag] = r0
			if r0 ~= 0 then
				a1 := r0
				a1 += aghost.AgentCtx.hooks
				addr @a0, cli_vm
				invoke espresso.espresso_set_agent_hooks
			end

			// Evaluate optional preload script (normal Script) before main source
			t0 = mem64[stack + frame.preload_ptr]
			if t0 ~= 0 then
				addr @a0, cli_vm
				a1 := t0
				a2 = mem64[stack + frame.preload_len]
				a3 = 0
				a4 = 0
				invoke espresso.espresso_eval
				arg_i := r1
				if arg_i ~= 0 then
					goto .report_err
				end
			end

			// Evaluate JavaScript source!
			addr @a0, cli_vm
			a1 := src_ptr
			a2 := src_len
			a3 = mem64[stack + frame.strict]
			a4 = mem64[stack + frame.is_mod]
			invoke espresso.espresso_eval
			// r1 = status code (0=OK, 1=SyntaxError, 2=RuntimeError, 3=Fuel, 4=OOM)
			arg_i := r1
			.report_err:

			if arg_i == 1 then
				movi @a0, STDERR_FD
				addr @a1, msg_syn_err
				movi @a2, 12
				invoke _write_fd
			elseif arg_i == 2 then
				movi @a0, STDERR_FD
				addr @a1, msg_rt_err
				movi @a2, 10
				invoke _write_fd
				addr @a0, cli_vm
				addr @a1, err_buf
				movi @a2, 510
				invoke espresso.espresso_format_exception
				if r0 >u 0 then
					a2 := r0
					movi @a0, STDERR_FD
					addr @a1, err_buf
					invoke _write_fd
				end
				movi @a0, STDERR_FD
				addr @a1, msg_nl
				movi @a2, 1
				invoke _write_fd
			elseif arg_i == 3 then
				movi @a0, STDERR_FD
				addr @a1, msg_fuel_err
				movi @a2, 15
				invoke _write_fd
			elseif arg_i == 4 then
				movi @a0, STDERR_FD
				addr @a1, msg_oom_err
				movi @a2, 14
				invoke _write_fd
			end

			// Join any remaining worker threads before destroying main VM
			a0 = mem64[stack + frame.main_ag]
			if a0 ~= 0 then
				invoke aghost.agent_host_shutdown
			end

			// Clean up host segments & initial arena
			addr @a0, cli_vm
			invoke espresso.espresso_destroy

			a0 = mem64[stack + frame.heap_ptr]
			movi @a1, INIT_HEAP_BYTES
			invoke osvm.free

			r0 := arg_i
		.exit:
		end
		ret
	end

emit aghost.text
emit espresso.text
emit osio.text
emit osfs.text
emit osvm.text
emit osvm.text_jit
emit ostime.text
emit osrand.text
emit sync.text
emit thread.text
emit atom.text

align 8
s_flag_ver:    byte "--version", 0
s_flag_strict: byte "--strict", 0
s_flag_module: byte "--module", 0
s_flag_nojit:  byte "--no-jit", 0
s_flag_gcverify: byte "--gc-verify", 0
s_flag_test262: byte "--test262", 0
s_flag_nocanblock: byte "--no-can-block", 0
s_flag_fuel:   byte "--fuel", 0
s_flag_maxmem: byte "--max-memory", 0
s_flag_basedir: byte "--base-dir", 0
s_flag_preload: byte "--preload", 0
s_flag_e:      byte "-e", 0
s_flag_dash:   byte "-", 0
s_dot:         byte ".", 0
msg_version:   byte "espresso 0.1.0\n", 0
msg_open_err:  byte "espresso: cannot open file\n", 0
msg_syn_err:   byte "SyntaxError\n", 0
msg_rt_err:    byte "Uncaught: ", 0
msg_nl:        byte "\n", 0
msg_fuel_err:  byte "Fuel exhausted\n", 0
msg_oom_err:   byte "Out of memory\n", 0
emit espresso.rodata

align host.PAGE_SIZE
text_end:
emit host.footer

region bss, nobits
	align 16
	g_jit_slabs:    reserve u8[JIT_SLAB_BYTES]
	g_jit_cur_slot: reserve u64
	cli_vm:       reserve u8[espresso.ESPRESSO_VM_SIZE]
	cli_host_fns: reserve u8[aghost.CliHostFns.SIZE]
	err_buf:      reserve u8[512]
mem_end:
end
emit bss
