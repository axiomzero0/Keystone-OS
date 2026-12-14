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
k_hex_scratch:   .space 16
.balign 64
k_percpu_area:   .space 64          # doc/05 PerCpu placeholder (early phase)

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
serial_putc:
    movw $(COM1+5), %si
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
serial_puts_bytes:
    xorl %ecx, %ecx
1:  cmpq %rsi, %rcx
    jae 3f
    movb (%rdi,%rcx), %dl
    movb %dl, %dil
    pushq %rcx
    call serial_putc
    popq %rcx
    incq %rcx
    jmp 1b
3:  ret

# k_hex_word: %rdi = value, %rsi = 16-byte out buffer
k_hex_word:
    movl $15, %ecx
1:  movq %rdi, %rax
    andl $0xF, %eax
    cmpb $10, %al
    jae 2f
    addb $48, %al
    jmp 3f
2:  subb $10, %al
    addb $65, %al
3:  movb %al, (%rsi,%rcx)
    shrq $4, %rdi
    decl %ecx
    jns 1b
    ret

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
has_v3:
    movl $1, %eax ; xorl %ecx, %ecx ; cpuid
    movq %rcx, %r8
    movl $7, %eax ; xorl %ecx, %ecx ; cpuid
    movq %rbx, %r9
    movl $0x80000001, %eax ; cpuid
    movq %rcx, %r10
    movq $0x03400001, %rax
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
    # TSC snapshot (doc/70 boot measurement input)
    rdtsc
    shlq $32, %rdx
    orq %rdx, %rax
    movq %rax, %rdi
    leaq k_hex_scratch(%rip), %rsi
    call k_hex_word
    leaq k_hex_scratch(%rip), %rdi
    movq $16, %rsi
    call serial_puts_bytes
.Lhalt:
    cli
1:  hlt
    jmp 1b

.globl k_hex_scratch
.globl k_percpu_area
