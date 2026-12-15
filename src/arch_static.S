# Keystone OS — arch_static.S: L0 unsafe assembly (THPCS-STD-001).
# Everything the pinned tetherc 0.1 cannot express: loops with mutation,
# div/mod/shift arithmetic, raw-ptr stores, register moves.
# Each routine carries a safety justification comment per THPCS 10.5.

.set COM1, 0x3F8

.section .rodata
k_banner:   .ascii "Keystone OS boot\n\0"
            .set k_banner_len, . - k_banner - 1
k_msg_v3:   .ascii "cpu: x86-64-v3 required\n\0"
            .set k_msg_v3_len, . - k_msg_v3 - 1
k_msg_ok:   .ascii "cpu: x86-64-v3 ok\n\0"
            .set k_msg_ok_len, . - k_msg_ok - 1
k_msg_x2:   .ascii "apic: x2APIC enabled\n\0"
            .set k_msg_x2_len, . - k_msg_x2 - 1

.section .bss
.balign 16
k_hex_scratch_buf:   .space 16
.balign 64
k_percpu_area:   .space 64          # doc/05 PerCpu placeholder (early phase)

.section .rodata
.balign 8
# Minimal GDT: null, unused, 64-bit code (L=1), data.
gdt:
    .quad 0                       # 0x00: null
    .quad 0                       # 0x08: unused
    .quad 0x00AF9A000000FFFF      # 0x10: CS64 (L=1, D=0, P=1, DPL=0, exec)
    .quad 0x00CF92000000FFFF      # 0x18: DS64 (RW, P=1)
gdt_end:
gdt_descriptor:
    .word gdt_end - gdt - 1
    .long gdt

.section .text

# Serial: COM1 16550 init. Safety: pure port I/O, single CPU boot phase.
serial_init:
    movw $COM1, %dx
    xorb %al, %al ; outb %al, %dx              # IER off
    movw $(COM1+1), %dx ; movb $0x80, %al ; outb %al, %dx
    movw $COM1, %dx     ; movb $0x03, %al ; outb %al, %dx   # DLL
    movw $(COM1+1), %dx ; xorb %al, %al ; outb %al, %dx     # DLM
    movw $(COM1+3), %dx ; movb $0x03, %al ; outb %al, %dx   # LCR 8N1
    movw $(COM1+2), %dx ; movb $0xC7, %al ; outb %al, %dx   # FCR
    movw $(COM1+4), %dx ; movb $0x0B, %al ; outb %al, %dx   # MCR
    ret

# serial_putc: %dil = char. Bounded LSR poll.
# Safety: callee must preserve %rsi/%rdi (caller's string ptr+len) —
# the dead `mov $(COM1+5),%si` of the first cut zero-extended %rsi
# and silently unbounded the caller's loop (observed as junk after
# the first banner char in the QEMU serial capture).
serial_putc:
    movl $100000, %ecx
1:  movw $(COM1+5), %dx
    inb %dx, %al
    testb $0x20, %al
    jnz 2f
    decl %ecx
    jnz 1b
    ret                      # bounded drop path
2:  movw $COM1, %dx
    movb %dil, %al
    outb %al, %dx
    ret

# serial_puts_bytes: byte-walk string
# Safety: %dil is the low byte of %rdi — mov %dl,%dil would destroy the
# walk pointer after the first char (observed: banner 'K' then junk from
# a wild address). Push %rdi across the call instead.
serial_puts_bytes:
    xorl %ecx, %ecx
1:  cmpq %rsi, %rcx
    jae 3f
    movzbl (%rdi,%rcx), %eax
    pushq %rdi
    movl %eax, %edi
    pushq %rcx
    call serial_putc
    popq %rcx
    popq %rdi
    incq %rcx
    jmp 1b
3:  ret

# Tether-owned hex formatter helpers (k_hex16 lives in arch.tth now).
# k_buf_at: %rdi = buf, %rsi = index -> &buf[i]. Bounded pointer add —
# the one register op Tether 0.1 cannot express (design 7.7 defers
# pointer arithmetic to TTH-005). Safety: callers pass i < 16.
k_buf_at:
    leaq (%rdi,%rsi), %rax
    ret

# k_tsc_read: rdtsc joined into one u64 (doc/70 boot measurement input).
# Safety: read-only counter; kernel-mode invariant TSC per doc/01.
k_tsc_read:
    rdtsc
    shlq $32, %rdx
    orq %rdx, %rax
    ret

# k_hex_scratch: the 16-byte formatter output buffer (static, .bss).
k_hex_scratch:
    leaq k_hex_scratch_buf(%rip), %rax
    ret

# k_serial_puts: extern alias for serial_puts_bytes (System V: same args).
k_serial_puts:
    jmp serial_puts_bytes

# tether_panic: compiler runtime trap for checked-op overflow paths
# (tetherc emits calls to this for `effects { panic }` functions).
# Early-phase semantics: freeze on the trap; no panic text channel yet.
.globl tether_panic
tether_panic:
    cli
1:  hlt
    jmp 1b

# CPUID register grabbers
k_cpuid_creg:                 # leaf in %edi -> ECX in %rax
    xorl %ecx, %ecx
    movl %edi, %eax
    cpuid
    movq %rcx, %rax
    ret
k_cpuid_creg2:                # leaf in %edi -> EBX in %rax (subleaf 0)
    xorl %ecx, %ecx
    movl %edi, %eax
    cpuid
    movq %rbx, %rax
    ret

# x86-64-v3 feature test (doc/01 mandatory table).
# Safety: read-only CPUID; returns 1/0 in %rax.
# leaf1.ECX mask 0x20d83201: SSE3(0) SSSE3(9) FMA(12) CX16(13) SSE4.1(19)
# SSE4.2(20) MOVBE(22) POPCNT(23) F16C(29) per the doc/01 v3 baseline row.
has_v3:
    movl $1, %eax ; xorl %ecx, %ecx ; cpuid
    movq %rcx, %r8
    movl $7, %eax ; xorl %ecx, %ecx ; cpuid
    movq %rbx, %r9
    movl $0x80000001, %eax ; cpuid
    movq %rcx, %r10
    movabsq $0x20d83201, %rax
    testq %rax, %r8
    jz .Lfail
    movq $0x00000128, %rax
    testq %rax, %r9
    jz .Lfail
    movq $0x00000021, %rax
    testq %r10, %r10
    jz .Lfail
    testq %rax, %r10
    jz .Lfail
    movl $1, %eax
    ret
.Lfail:
    xorl %eax, %eax
    ret

# x2APIC enable (doc/05: MSR 0x1B, bits 8|10)
k_lapic_x2apic:
    movl $0x1B, %ecx
    rdmsr
    orl $0x500, %eax        # GLOBAL_EN(bit8) | X2APIC_EN(bit10)
    wrmsr
    ret

# GS base <- per-CPU area (doc/05: MSR 0xC0000101)
k_gsbase:
    movl $0xC0000101, %ecx
    movq %rdi, %rax
    xorl %edx, %edx
    wrmsr
    ret

.globl k_early_boot
.globl k_buf_at
.globl k_tsc_read
.globl k_serial_puts
.globl k_hex_scratch
.globl serial_puts_bytes
# The full Early-phase slice: serial init, banner, feature check (declared
# refusal), x2APIC, GS base, TSC print, halt.
k_early_boot:
    call serial_init
    leaq k_banner(%rip), %rdi
    movq $k_banner_len, %rsi
    call serial_puts_bytes

    call has_v3
    testq %rax, %rax
    jz .Lv3fail
    leaq k_msg_ok(%rip), %rdi
    movq $k_msg_ok_len, %rsi
    call serial_puts_bytes
    jmp .Lx2
.Lv3fail:
    leaq k_msg_v3(%rip), %rdi
    movq $k_msg_v3_len, %rsi
    call serial_puts_bytes
    jmp .Lhalt
.Lx2:
    call k_lapic_x2apic
    leaq k_msg_x2(%rip), %rdi
    movq $k_msg_x2_len, %rsi
    call serial_puts_bytes
    leaq k_percpu_area(%rip), %rdi
    call k_gsbase
    # TSC print + halt now orchestrate from Tether (kmain -> k_hex16);
    # k_early_boot ends here and returns to the 64-bit entry stub.
    ret
.Lhalt:
    cli
1:  hlt
    jmp 1b

.globl k_hex_scratch_buf
.globl k_percpu_area


# ---- 32-bit PVH entry stub ----
# QEMU -kernel with PVH note enters here in 32-bit prot-mode, flat segs,
# %ebx/%esi = hvm_start_info physical address, paging off, IDT off.
# We just need to reach k_early_boot's 64-bit code: set up a minimal
# page table + long mode, then jump into .text.
.code32
.section .text
.globl pvh_entry32
pvh_entry32:
    cli
    cld
    # Check CPUID available (required for long mode)
    movl $0x40000000, %eax
    pushfl
    popl %eax
    movl %eax, %ebx
    xorl $0x00200000, %eax   # try toggling CPUID bit
    pushl %eax
    popfl
    pushfl
    popl %eax
    cmpl %ebx, %eax
    je .Lno_longmode
    # Long mode support check
    movl $0x80000001, %eax
    xorl %ecx, %ecx
    cpuid
    testl $0x20000000, %edx   # LM bit
    jz .Lno_longmode
    # Build page tables in .bss (below 4GB at ~2M mark... use static area)
    # pml4[0] -> pd[0] -> 2MB huge page covering first 2MB; identity map 1GB via PDPT huge
    movl $pml4, %eax
    movl $pdpt, %ebx
    orl $0x03, %eax           # present|writable
    movl %eax, (pdpt + 0)     # pdpt[0] -> pd table
    # set pml4[0] -> pdpt
    movl $pdpt, %eax
    orl $0x03, %eax
    movl %eax, (pml4 + 0)
    movl $pd, %ecx
    # fill 512 PD entries as 2MB huge pages covering 0..1GB
    xorl %ecx, %ecx
1:  movl $pd, %eax
    movl %ecx, %edx
    shll $3, %edx             # entry offset
    addl %edx, %eax
    # entry value = ecx*2MB | present|writable|huge
    movl %ecx, %edx
    shll $21, %edx            # phys = ecx << 21
    orl $0x083, %edx          # PS=2MB huge | RW | P
    movl %edx, (%eax)
    # also set the upper half of each entry (zero)
    movl $0, 4(%eax)
    incl %ecx
    cmpl $512, %ecx
    jne 1b
    # pdpt[0] must point to pd
    movl $pd, %eax
    orl $0x03, %eax
    movl %eax, (pdpt + 0)
    # Enable PAE
    movl %cr4, %eax
    orl $0x00000020, %eax     # PAE
    movl %eax, %cr4
    # Load CR3 = pml4
    movl $pml4, %eax
    movl %eax, %cr3
    # Enable long mode (set EFER.LME)
    movl $0xC0000080, %ecx
    rdmsr
    orl $0x00000100, %eax    # LME
    wrmsr
    # Enable paging -> we are now in compat mode
    movl %cr0, %eax
    orl $0x80000000, %eax    # PG
    movl %eax, %cr0
    # Load our own GDT with a true 64-bit code descriptor (L=1).
    # SeaBIOS GDT selector 0x08 is a 32-bit descriptor; jumping there keeps
    # us in compat mode where null-SS load faults (#GP at mov %eax,%ss).
    lgdtl gdt_descriptor
    # Far jump into the 64-bit code segment (selector 0x10 = our CS64)
    ljmp $0x10, $1f
1:  .code64
    .globl pvh_entry64
pvh_entry64:
    # Reload proper segments (null except code via far jump already)
    xorl %eax, %eax
    movl %eax, %ds
    movl %eax, %es
    movl %eax, %ss
    movl %eax, %fs
    movl %eax, %gs
    # Stack: use a static area
    movq $stack_top, %rsp
    # Early asm slice, then the Tether half (kmain: TSC snapshot -> hex).
    call k_early_boot
    call kmain
    cli
1:  hlt
    jmp 1b
.Lno_longmode:
    # No serial yet in 32-bit stub — triple-fault style halt
    cli
1:  hlt
    jmp 1b

.section .bss
.balign 4096
.globl pml4, pdpt, pd, stack_bottom
pml4:   .space 4096
pdpt:   .space 4096
pd:     .space 4096
.balign 16
stack_bottom: .space 16384
stack_top:

# ---- PVH ELF note (QEMU -kernel direct boot) ----
# QEMU's -kernel path scans PT_NOTE program headers for a "Xen" note of
# type XEN_ELFNOTE_PHYS32_ENTRY (18); its 32-bit value is the protected
# mode entry address. Section type must be @note (SHT_NOTE) so the linker
# emits a PT_NOTE segment.
.section .note,"a",@note
.align 4
pvh_note:
    .long 2f-1f                    # namesz  "Xen\0" = 4
    .long 3f-2f                    # descsz  4 (one 32-bit entry address)
    .long 18                       # XEN_ELFNOTE_PHYS32_ENTRY
1:  .asciz "Xen"
2:  .long pvh_entry32
3:  .align 4
