# Keystone OS — arch_static.S: L0 unsafe assembly (THPCS-STD-001).
# Tether orchestrates the Early phase (arch.tth kmain); this file holds
# what the language cannot express: CPUID/MSR/CR register work (no
# intrinsics in the language), 16550 port I/O sequencing, the message
# tables (no string literals or rodata pointers in the 0.1 grammar), and
# the terminal halt/panic paths.
# Each routine carries a safety justification per THPCS 18.1: the invariant
# safe code cannot express, preconditions, regions accessed, ownership and
# aliasing assumptions, register/ABI assumptions, side effects, execution
# context, postconditions, and failure behavior; the PVH entry stub carries
# its block-level justification at the stub.
# Kernel target panic policy (design.md 7.3; THPCS 6.5): halt — the trap
# freezes (cli;hlt), no unwinding, no panic crosses an extern "C" boundary
# as an unwind; recorded in the round record and here because tetherc has
# no policy flag.

.set COM1, 0x3F8

.section .rodata
k_banner:   .ascii "Keystone OS boot\n\0"
            .set k_banner_len, . - k_banner - 1

# doc/01 mandatory-table message rows. Kind 0 ids 0..10 are the doc/01
# declared refusal messages, exact, in table order; kind 1 ids 0..11
# follow the same order (the row ok lines plus the row-11 VT-d pending
# note); kind 1 ids 12 and above are bring-up and diagnostic lines local
# to k_status_tab. The VT-d row's refusal string is absent until the
# DMAR check itself lands (the ACPI handoff is not provided by the dev
# harness); an unused string would be dead data.
msg_r_v3:     .ascii "cpu: x86-64-v3 required\n"
              .set msg_r_v3_len, . - msg_r_v3
msg_r_xsave:  .ascii "cpu: XSAVE/XSAVEOPT required\n"
              .set msg_r_xsave_len, . - msg_r_xsave
msg_r_tscdl:  .ascii "timer: TSC-deadline required\n"
              .set msg_r_tscdl_len, . - msg_r_tscdl
msg_r_rdtscp: .ascii "cpu: RDTSCP required\n"
              .set msg_r_rdtscp_len, . - msg_r_rdtscp
msg_r_smep:   .ascii "cpu: SMEP/SMAP required\n"
              .set msg_r_smep_len, . - msg_r_smep
msg_r_invtsc: .ascii "cpu: invariant TSC required\n"
              .set msg_r_invtsc_len, . - msg_r_invtsc
msg_r_x2apic: .ascii "cpu: x2APIC required\n"
              .set msg_r_x2apic_len, . - msg_r_x2apic
msg_r_pcid:   .ascii "cpu: PCID required\n"
              .set msg_r_pcid_len, . - msg_r_pcid
msg_r_invpcid:.ascii "cpu: INVPCID required\n"
              .set msg_r_invpcid_len, . - msg_r_invpcid
msg_r_rng:    .ascii "rng: RDRAND required\n"
              .set msg_r_rng_len, . - msg_r_rng
msg_r_shani:  .ascii "cpu: SHA-NI required\n"
              .set msg_r_shani_len, . - msg_r_shani

msg_s_v3:     .ascii "cpu: x86-64-v3 ok\n"
              .set msg_s_v3_len, . - msg_s_v3
msg_s_xsave:  .ascii "cpu: XSAVE/XSAVEOPT/AVX ok\n"
              .set msg_s_xsave_len, . - msg_s_xsave
msg_s_tscdl:  .ascii "timer: TSC-deadline ok\n"
              .set msg_s_tscdl_len, . - msg_s_tscdl
msg_s_rdtscp: .ascii "cpu: RDTSCP ok\n"
              .set msg_s_rdtscp_len, . - msg_s_rdtscp
msg_s_smep:   .ascii "cpu: SMEP/SMAP ok\n"
              .set msg_s_smep_len, . - msg_s_smep
msg_s_invtsc: .ascii "cpu: invariant TSC ok\n"
              .set msg_s_invtsc_len, . - msg_s_invtsc
msg_s_x2apic: .ascii "cpu: x2APIC ok\n"
              .set msg_s_x2apic_len, . - msg_s_x2apic
msg_s_pcid:   .ascii "cpu: PCID ok\n"
              .set msg_s_pcid_len, . - msg_s_pcid
msg_s_invpcid:.ascii "cpu: INVPCID ok\n"
              .set msg_s_invpcid_len, . - msg_s_invpcid
msg_s_rng:    .ascii "rng: RDRAND ok\n"
              .set msg_s_rng_len, . - msg_s_rng
msg_s_shani:  .ascii "cpu: SHA-NI ok\n"
              .set msg_s_shani_len, . - msg_s_shani
msg_s_vtd:    .ascii "iommu: VT-d check pending ACPI handoff\n"
              .set msg_s_vtd_len, . - msg_s_vtd
msg_s_tscaux: .ascii "cpu: IA32_TSC_AUX=CpuId ok\n"
              .set msg_s_tscaux_len, . - msg_s_tscaux
msg_s_cr4:    .ascii "cpu: CR4 SMEP/SMAP/MCE ok\n"
              .set msg_s_cr4_len, . - msg_s_cr4
msg_s_cr0:    .ascii "cpu: CR0.AM clear ok\n"
              .set msg_s_cr0_len, . - msg_s_cr0
msg_s_caplbl: .ascii "cpu: arch-cap 0x"
              .set msg_s_caplbl_len, . - msg_s_caplbl
msg_s_nl:     .ascii "\n"
              .set msg_s_nl_len, . - msg_s_nl
msg_s_nothunk: .ascii "cpu: no-software-thunking branch\n"
              .set msg_s_nothunk_len, . - msg_s_nothunk
msg_s_retpo:  .ascii "cpu: retpoline-class fallback\n"
              .set msg_s_retpo_len, . - msg_s_retpo
msg_s_done:   .ascii "cpu: early phase complete\n"
              .set msg_s_done_len, . - msg_s_done
msg_s_x2done:  .ascii "apic: x2APIC enabled\n"
              .set msg_s_x2done_len, . - msg_s_x2done
msg_s_tsclbl: .ascii "tsc: 0x"
              .set msg_s_tsclbl_len, . - msg_s_tsclbl

.balign 8
k_refusal_tab:
    .quad msg_r_v3,      msg_r_v3_len
    .quad msg_r_xsave,   msg_r_xsave_len
    .quad msg_r_tscdl,   msg_r_tscdl_len
    .quad msg_r_rdtscp,  msg_r_rdtscp_len
    .quad msg_r_smep,    msg_r_smep_len
    .quad msg_r_invtsc,  msg_r_invtsc_len
    .quad msg_r_x2apic,  msg_r_x2apic_len
    .quad msg_r_pcid,    msg_r_pcid_len
    .quad msg_r_invpcid, msg_r_invpcid_len
    .quad msg_r_rng,     msg_r_rng_len
    .quad msg_r_shani,   msg_r_shani_len
    .set k_refusal_rows, (. - k_refusal_tab) / 16

k_status_tab:
    .quad msg_s_v3,      msg_s_v3_len
    .quad msg_s_xsave,   msg_s_xsave_len
    .quad msg_s_tscdl,   msg_s_tscdl_len
    .quad msg_s_rdtscp,  msg_s_rdtscp_len
    .quad msg_s_smep,    msg_s_smep_len
    .quad msg_s_invtsc,  msg_s_invtsc_len
    .quad msg_s_x2apic,  msg_s_x2apic_len
    .quad msg_s_pcid,    msg_s_pcid_len
    .quad msg_s_invpcid, msg_s_invpcid_len
    .quad msg_s_rng,     msg_s_rng_len
    .quad msg_s_shani,   msg_s_shani_len
    .quad msg_s_vtd,     msg_s_vtd_len
    .quad msg_s_tscaux,  msg_s_tscaux_len
    .quad msg_s_cr4,     msg_s_cr4_len
    .quad msg_s_cr0,     msg_s_cr0_len
    .quad msg_s_caplbl,  msg_s_caplbl_len
    .quad msg_s_nl,      msg_s_nl_len
    .quad msg_s_nothunk, msg_s_nothunk_len
    .quad msg_s_retpo,   msg_s_retpo_len
    .quad msg_s_done,    msg_s_done_len
    .quad msg_s_x2done,  msg_s_x2done_len
    .quad msg_s_tsclbl,  msg_s_tsclbl_len
    .set k_status_rows, (. - k_status_tab) / 16

# Minimal GDT: null, unused, 64-bit code (L=1), data.
.balign 8
gdt:
    .quad 0                       # 0x00: null
    .quad 0                       # 0x08: unused
    .quad 0x00AF9A000000FFFF      # 0x10: CS64 (L=1, D=0, P=1, DPL=0, exec)
    .quad 0x00CF92000000FFFF      # 0x18: DS64 (RW, P=1)
gdt_end:
gdt_descriptor:
    .word gdt_end - gdt - 1
    .long gdt

.section .bss
.balign 16
k_hex_scratch_buf:   .space 16
.balign 64
k_msg_scratch_buf:   .space 64
.balign 8
k_bootrecord_archcap: .space 8   # doc/70 BootRecord seed: ARCH_CAP value
k_bootrecord_branch:  .space 8   # doc/70 BootRecord seed: 1 = no-software-
                                # thunking branch, 0 = retpoline-class
k_bootrecord_archcap_present: .space 8
                                # 1 = MSR present (value cell valid);
                                # 0 = MSR absent, bits recorded Unknown
.balign 64
k_percpu_area:   .space 64          # doc/05 PerCpu placeholder (early phase);
                                     # stale warm-reset RAM until step 4b
k_pvh_start_info: .space 8          # PVH hvm_start_info physical address
                                     # (32-bit) stashed by the entry stub

.section .text

# Serial: COM1 16550 init (Boot context, single CPU, IF=0). Safety: the
# invariant safe code cannot express is port I/O; precondition is that
# nothing else touches COM1 (boot context, no reentrancy sources); regions
# accessed are the 16550 register file at 0x3F8 only; no ownership or
# aliasing assumptions; %rax/%%dx clobbered only (caller-saved); side
# effects are the device programming sequence; postcondition is 38400
# baud 8N1 FIFO mode with interrupts off; failure behavior: none defined
# for a wedged UART (writes are dropped by the bounded poll in putc).
# Register order is DLAB-robust regardless of the firmware's LCR state:
# LCR (port +3) selects the divisor window first, so neither divisor
# write can reach the THR; only after LCR=8N1 (DLAB=0) is register +1
# the IER, and it is zeroed then. The first cut wrote the IER byte to
# +0 (the THR, transmitting 0x00) and the DLAB bit to +1 (the IER,
# leaving DLAB clear), so both divisor bytes went to the THR and the
# latch was never programmed: observed as the stray 00 03 pair before
# the banner in the QEMU serial capture (round-12 finding I-1).
serial_init:
    movw $(COM1+3), %dx
    movb $0x80, %al ; outb %al, %dx              # LCR: DLAB=1
    movw $COM1, %dx
    movb $0x03, %al ; outb %al, %dx              # DLL = 3 (38400 baud)
    movw $(COM1+1), %dx
    xorb %al, %al ; outb %al, %dx                # DLM = 0
    movw $(COM1+3), %dx
    movb $0x03, %al ; outb %al, %dx              # LCR 8N1, DLAB=0
    movw $(COM1+1), %dx
    xorb %al, %al ; outb %al, %dx                # IER off (+1 is IER now)
    movw $(COM1+2), %dx ; movb $0xC7, %al ; outb %al, %dx   # FCR
    movw $(COM1+4), %dx ; movb $0x0B, %al ; outb %al, %dx   # MCR
    ret

# serial_putc: %dil = char. Bounded LSR poll (Boot context).
# Safety: port I/O only; regions = LSR (+5) and THR (+0); %rcx/%rax/%rdx
# clobbered (caller-saved); postcondition: char queued or dropped after
# the bound. The bound 100000: one character shifts out in ~286 us at the
# programmed divisor 3 (38400 baud), so even ~1000 poll iterations suffice
# on real hardware; 100000 bounds the wait at roughly 10-100 ms per
# dropped character when the UART is wedged, and the drop path keeps boot
# output non-failing under a wedged device (the declared degradation:
# output may lose characters, never hang). Note %rsi/%rdi preservation:
# the callee must preserve them (caller's string ptr+len); the dead
# `mov $(COM1+5),%si` of the first cut zero-extended %rsi and silently
# unbounded the caller's loop.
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

# serial_puts_bytes: byte-walk string (Boot context).
# Safety: port I/O via serial_putc; regions = the caller's [rdi, rdi+rsi)
# read-only and the caller's %rdi/%rcx/%rsi preserved across the call;
# %rax/%rcx/%rdx clobbered (caller-saved); postcondition: len bytes queued
# or dropped; failure behavior: per-character drop of serial_putc.
# %dil is the low byte of %rdi — mov %dl,%dil would destroy the walk
# pointer after the first char (observed: banner 'K' then junk from a
# wild address). Push %rdi/%rcx across the call instead; the subq/addq
# pad keeps %rsp 16-byte aligned at the call boundary per SysV.
serial_puts_bytes:
    xorl %ecx, %ecx
1:  cmpq %rsi, %rcx
    jae 3f
    movzbl (%rdi,%rcx), %eax
    pushq %rdi
    movl %eax, %edi
    pushq %rcx
    subq $8, %rsp
    call serial_putc
    addq $8, %rsp
    popq %rcx
    popq %rdi
    incq %rcx
    jmp 1b
3:  ret

# k_buf_at: %rdi = buf, %rsi = index -> &buf[i] (Boot context).
# Safety: the bounded pointer add is the one register op the 0.1 grammar
# cannot express (design 7.7 defers pointer arithmetic to TTH-005); the
# invariant is that the result stays within the caller's buffer, which
# the caller establishes by construction (i < 16 for the hex scratch);
# regions: none (pure arithmetic, no dereference); %rax clobbered
# (caller-saved); postcondition: the returned address is buf + index,
# no provenance change; failure: none — a caller out of its contract
# yields an out-of-bounds pointer it must not use (there is no bound
# information in the value to check here).
k_buf_at:
    leaq (%rdi,%rsi), %rax
    ret

# k_tsc_read: rdtsc joined into one u64 (doc/70 boot measurement input).
# Safety: the read-only architectural counter is expressible only in
# assembly (no intrinsics); kernel-mode invariant TSC per doc/01 row 5;
# %rdx/%rax clobbered (caller-saved); postcondition: the joined 64-bit
# snapshot; failure: none.
k_tsc_read:
    rdtsc
    shlq $32, %rdx
    orq %rdx, %rax
    ret

# k_hex_scratch: the 16-byte formatter output buffer (static, .bss).
# Safety: returns the fixed address of a 64-byte-hint .bss cell owned by
# the Early phase; no aliasing between this and k_msg_scratch_buf is
# reachable (each is written fully before its read in every call site);
# %rax clobbered; postcondition: pointer to the cell; failure: none.
k_hex_scratch:
    leaq k_hex_scratch_buf(%rip), %rax
    ret

# k_msg_scratch: the 64-byte message-copy destination (static, .bss).
# Safety: same contract as k_hex_scratch over its own cell; the longest
# table entry is 39 bytes ("iommu: VT-d check pending ACPI handoff\n"),
# so the 64-byte cell bounds every copy; %rax clobbered; failure: none.
k_msg_scratch:
    leaq k_msg_scratch_buf(%rip), %rax
    ret

# k_percpu_area_addr: the early-phase PerCpu placeholder address, for
# the Tether-side GS-base load (doc/05: GS base fixed at bring-up; the
# placeholder is overwritten by step 4b's real area and is never
# dereferenced in this phase). Safety: pure leaq over a fixed .bss
# symbol; %rax clobbered; failure: none.
k_percpu_area_addr:
    leaq k_percpu_area(%rip), %rax
    ret

# k_msg_copy: %edi = kind (0 = declared refusal, 1 = status), %esi = id,
# %rdx = destination (Boot context). Returns the message length in %rax,
# zero on any out-of-range kind or id (the Tether caller traps on zero,
# so a table mismatch is a visible freeze, never silent output loss).
# Safety: the rodata tables are unreachable from Tether 0.1 (no string
# literals or address constants), which is the invariant that keeps the
# copy in assembly; preconditions: kind < 2, id < the kind's row count,
# dst has room for the longest entry (39 bytes; callers pass the 64-byte
# k_msg_scratch_buf); regions: reads the fixed .rodata tables and the
# bound-checked entry only, writes dst[0..len); %rax/%rcx/%rdx/%rsi/
# %rdi/%r8-%r11 clobbered (all caller-saved; %rdi is only read);
# postcondition: len bytes copied, len in %rax; failure: out-of-range
# kind or id returns zero without touching dst.
k_msg_copy:
    cmpq $2, %rdi
    jae 9f
    leaq k_refusal_tab(%rip), %r8
    movl $k_refusal_rows, %r10d
    testq %rdi, %rdi
    jz 1f
    leaq k_status_tab(%rip), %r8
    movl $k_status_rows, %r10d
1:  cmpq %r10, %rsi
    jae 9f
    shlq $4, %rsi
    addq %rsi, %r8
    movq (%r8), %rsi
    movq 8(%r8), %rcx
    movq %rdx, %r9
    xorl %edx, %edx
2:  cmpq %rcx, %rdx
    jae 3f
    movzbl (%rsi,%rdx), %eax
    movb %al, (%r9,%rdx)
    incq %rdx
    jmp 2b
3:  movq %rcx, %rax
    ret
9:  xorl %eax, %eax
    ret

# CPUID register grabbers: %edi = leaf, %esi = subleaf -> the named
# register, zero-extended (CPUID clears the upper halves in 64-bit mode).
# Safety: read-only architectural state has no safe expression (no
# intrinsics); %rbx is saved and restored around the instruction because
# CPUID writes it and the System V ABI makes it callee-saved (the
# first-cut k_cpuid_creg pair clobbered it; removed with this round);
# %rcx/%rdx clobbered are caller-saved. Postcondition: the named
# register value; failure: none (CPUID is total over the leaf space).
k_cpuid_eax:
    pushq %rbx
    movl %edi, %eax
    movl %esi, %ecx
    cpuid
    popq %rbx
    ret
k_cpuid_ebx:
    pushq %rbx
    movl %edi, %eax
    movl %esi, %ecx
    cpuid
    movq %rbx, %rax
    popq %rbx
    ret
k_cpuid_ecx:
    pushq %rbx
    movl %edi, %eax
    movl %esi, %ecx
    cpuid
    movq %rcx, %rax
    popq %rbx
    ret
k_cpuid_edx:
    pushq %rbx
    movl %edi, %eax
    movl %esi, %ecx
    cpuid
    movq %rdx, %rax
    popq %rbx
    ret

# k_rdmsr / k_wrmsr: %edi = MSR index; value in %rax / %esi (Boot ctx).
# Safety: privileged ring-0 register access with no safe expression; a
# #GP on an absent index is unhandled in the Early phase (no IDT) and
# resets the machine, so every caller gates presence per doc/70
# R11-R4-6 (no #GP boot panic); regions: architectural MSRs only;
# %rcx/%rdx/%rax clobbered (caller-saved), %rbx untouched;
# postcondition: the joined 64-bit value (read) or the written halves;
# failure: #GP resets the machine (declared Early-phase policy).
k_rdmsr:
    movl %edi, %ecx
    rdmsr
    shlq $32, %rdx
    orq %rdx, %rax
    ret
k_wrmsr:
    movl %edi, %ecx
    movq %rsi, %rax
    movq %rsi, %rdx
    shrq $32, %rdx
    wrmsr
    ret

# k_cr4_set: %edi = bits to set (read-modify-write of CR4).
# Safety: privileged control-register access; the caller is the
# bring-up path (80 register row 32) and runs after the doc/01 gate;
# regions: CR4 only; %rax clobbered (caller-saved); postcondition: the
# bits are set; failure: #GP on reserved bits resets the machine
# (declared Early-phase policy).
k_cr4_set:
    movq %cr4, %rax
    orq %rdi, %rax
    movq %rax, %cr4
    ret

# k_cr0_clear: %edi = bits to clear (read-modify-write of CR0).
# Safety: same contract as k_cr4_set over CR0; %r10 clobbered
# (caller-saved) and %rax (the complement scratch).
k_cr0_clear:
    movq %cr0, %r10
    movq %rdi, %rax
    notq %rax
    andq %rax, %r10
    movq %r10, %cr0
    ret

# k_halt: terminal freeze (cli; hlt loop). Never returns (panic effect).
# Safety: the doc/70 declared halt path after a refusal message; the dev
# harness additionally halts at Early-phase completion (later phases are
# not implemented). Preconditions: reached at most once per boot in this
# phase, from the Boot context; regions: none; flags: IF cleared
# permanently; %rax and flags clobbered; postcondition: none (the CPU
# loop is terminal); failure: none.
k_halt:
    cli
1:  hlt
    jmp 1b

# k_archcap_store / k_archcap_branch_store / k_archcap_presence_store:
# %edi = value. The doc/70 BootRecord seed cells for the mitigation
# record. Safety: fixed .bss cells, one writer (kmain), boot phase only,
# never read in this phase; %rax clobbered; postcondition: the cell
# holds the value; failure: none.
k_archcap_store:
    leaq k_bootrecord_archcap(%rip), %rax
    movq %rdi, (%rax)
    ret
k_archcap_branch_store:
    leaq k_bootrecord_branch(%rip), %rax
    movq %rdi, (%rax)
    ret
k_archcap_presence_store:
    leaq k_bootrecord_archcap_present(%rip), %rax
    movq %rdi, (%rax)
    ret

# tether_panic: compiler runtime trap for checked-op overflow paths and
# the panic intrinsic (tetherc emits calls to this for effects-panic
# paths and lowers panic(reason) onto it). Panic policy: halt — the trap
# freezes, no unwinding, no panic crosses an extern "C" boundary as an
# unwind (design.md 7.3/7.4; no panic text channel exists yet, the
# reason argument is inert). Safety: terminal path mirroring k_halt;
# interrupts stay disabled.
.globl tether_panic
tether_panic:
    cli
1:  hlt
    jmp 1b

# k_serial_puts: extern alias for serial_puts_bytes (System V: same
# args). Safety: no new safety surface; delegates to serial_puts_bytes
# with the same ABI and the same justification.
k_serial_puts:
    jmp serial_puts_bytes

# The Early-phase entry slice: serial init + banner here; the doc/01
# mandatory table, the x2APIC enable, the GS-base load, the bring-up
# programming, the arch-cap record, and the TSC print all orchestrate
# from Tether (arch.tth kmain). Safety: Boot-context port I/O only; see
# serial_init/serial_puts_bytes for the justifications; %rdi/%rsi
# caller-saved clobbers of the callees; the subq/addq pad keeps %rsp
# 16-byte aligned at both call boundaries per SysV.
.globl k_early_boot
k_early_boot:
    subq $8, %rsp
    call serial_init
    leaq k_banner(%rip), %rdi
    movq $k_banner_len, %rsi
    call serial_puts_bytes
    addq $8, %rsp
    ret

.globl k_buf_at
.globl k_tsc_read
.globl k_serial_puts
.globl k_hex_scratch
.globl k_msg_copy
.globl k_msg_scratch
.globl k_percpu_area_addr
.globl k_cpuid_eax
.globl k_cpuid_ebx
.globl k_cpuid_ecx
.globl k_cpuid_edx
.globl k_rdmsr
.globl k_wrmsr
.globl k_cr4_set
.globl k_cr0_clear
.globl k_halt
.globl k_archcap_store
.globl k_archcap_branch_store
.globl k_archcap_presence_store
.globl serial_puts_bytes
.globl k_hex_scratch_buf
.globl k_percpu_area
.globl k_pvh_start_info


# ---- 32-bit PVH entry stub (dev harness; the production chain is the  #
# ksboot handoff, doc/70 step 3) ----
# Block safety justification (THPCS 18.1): the stub's invariant is that
# no safe Tether code can run before long mode and a usable stack exist,
# so the mode transition itself must be assembly. Preconditions: PVH
# direct-boot state — 32-bit protected mode, paging off, IDT off, %ebx =
# the physical address of the hvm_start_info record (the PVH ABI hands
# the pointer in %ebx; %esi carries nothing in this entry). Regions
# accessed: the three .bss page-table pages (zeroed before use because
# warm-reset RAM can hold stale nonzero upper dwords — QEMU's own ELF
# loader also zeroes NOBITS tails on the direct-boot path, but the
# explicit zeroing stays for real loaders and warm hardware), the
# GDTR, EFER, CR0/CR3/CR4, and the k_pvh_start_info stash cell; no
# ownership or aliasing assumptions (single-CPU boot context, IF=0).
# Register/ABI assumptions: SysV not yet in force; the stub preserves
# only the start-info pointer and drops into the kernel entry with %rsp
# set. Side effects: the machine enters 64-bit mode with a 0..1 GB
# RW+X identity map (harness-only mapping; W^X is owned by the
# production ksboot PML4 per doc/70 step 2 — recorded exception) and
# interrupts disabled. Postconditions: paging on, CS64 loaded, kernel
# stack armed, start-info physical address in k_pvh_start_info.
# Failure behavior: .Lno_longmode freezes with IF=0 (a silent halt, not
# a triple fault — a triple fault would reset the machine).
# No relocations are applied and no constructors run: the image is
# statically linked at 1 MiB (linker.ld) and the stub relies on that
# identity; the same limitation note is recorded in the round record.
# QEMU -kernel with PVH note enters here in 32-bit prot-mode, flat segs,
# paging off, IDT off. We reach k_early_boot's 64-bit code by building a
# minimal page table + long mode, then jumping into .text.
.code32
.section .text
.globl pvh_entry32
pvh_entry32:
    cli
    cld
    # Own stack before any push (loader %esp is firmware-provided; .bss
    # stack is real RAM below 1GB).
    movl $stack_top, %esp
    # Stash the PVH start-info physical address before any instruction
    # can clobber %ebx (the CPUID probe below uses it as scratch and
    # CPUID itself writes it); the future memory-map consumer reads
    # k_pvh_start_info. %esi carries nothing in the PVH ABI. Absolute
    # addressing: 32-bit mode has no RIP-relative form, and paging is
    # off, so linear = physical for the low .bss cell.
    movl %ebx, k_pvh_start_info
    # Check CPUID available (required for long mode) by toggling the
    # EFLAGS.ID bit (bit 21): an untoggleable bit means no CPUID.
    pushfl
    popl %eax
    movl %eax, %ebx
    xorl $0x00200000, %eax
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
    # Build page tables in .bss. Zero all three pages first: .bss is
    # SHT_NOBITS (the loader writes nothing there — QEMU's direct-boot
    # loader zeroes the NOBITS tail on its own, but warm-reset RAM on
    # real loaders can carry stale nonzero upper dwords that reserved-
    # bit-fault on first fetch).
    movl $pml4, %edi
    movl $3072, %ecx          # 3 pages x 1024 dwords
    xorl %eax, %eax
    rep stosl
    # pml4[0] -> pdpt, pdpt[0] -> pd (both dwords written explicitly)
    movl $pdpt, %eax
    orl $0x03, %eax
    movl %eax, (pml4)
    movl $0, (pml4 + 4)
    movl $pd, %eax
    orl $0x03, %eax
    movl %eax, (pdpt)
    movl $0, (pdpt + 4)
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
    # Enable PAE
    movl %cr4, %eax
    orl $0x00000020, %eax     # PAE
    movl %eax, %cr4
    # Load CR3 = pml4 (PCID bits clear: PCIDE is off, bits 11:5 must be 0)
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
    # kmain owns the sequence (arch.tth): the doc/01 mandatory table,
    # bring-up programming, arch-cap record, TSC print, halt.
    call kmain
    cli
1:  hlt
    jmp 1b
.Lno_longmode:
    # No serial yet in 32-bit stub — freeze with IF=0 (silent halt; a
    # triple fault would reset the machine, which is a different,
    # observable behavior).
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

# Mark the stack non-executable explicitly for every binutils (the
# -z noexecstack link flag covers it today; the note makes it stick).
.section .note.GNU-stack,"",@progbits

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
