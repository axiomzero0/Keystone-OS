/* Keystone OS — dev-harness link script (the production chain is the
 * ksboot KIF container per doc/70; the identity link at 1 MiB is the
 * harness's stand-in and the stub relies on it: no relocations, no
 * constructors). ENTRY names the PVH direct-boot entry (the XEN_ELFNOTE_
 * PHYS32_ENTRY note in arch_static.S governs QEMU's -kernel entry; e_entry
 * matching it keeps every e_entry-honoring tool consistent). The PHDRS
 * split keeps .rodata and .eh_frame non-executable (W^X: the harness
 * stub's 0..1 GB identity map remains an RW+X recorded exception owned
 * by the production ksboot PML4 per doc/70 step 2; the ELF segments
 * themselves carry least-privilege flags). */
ENTRY(pvh_entry32)
PHDRS
{
    text PT_LOAD FLAGS(5);      /* R-X */
    rodata PT_LOAD FLAGS(4);    /* R-- */
    data PT_LOAD FLAGS(6);      /* RW- */
    note PT_LOAD FLAGS(4);      /* R--: the PVH note rides as its own phdr */
    notept PT_NOTE FLAGS(4);
    gnu_stack PT_GNU_STACK FLAGS(6);
}
SECTIONS
{
    . = 1M;
    .text : ALIGN(16) { *(.text*) } :text
    . = ALIGN(4096);
    .rodata : { *(.rodata*) *(.eh_frame*) } :rodata
    . = ALIGN(4096);
    .data : { *(.data*) } :data
    .bss : { *(.bss*) *(COMMON) } :data
    . = ALIGN(4096);
    .note : { *(.note*) } :note :notept
}
