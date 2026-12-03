/* Linker script for C programs: 64 KB unified RAM from address 0.
 * Stack grows down from the top of RAM; STACK_SIZE bytes are reserved
 * and the link fails if code + data would overlap them. */
OUTPUT_ARCH(riscv)
ENTRY(_start)

RAM_SIZE   = DEFINED(RAM_SIZE) ? RAM_SIZE : 64K;
STACK_SIZE = DEFINED(STACK_SIZE) ? STACK_SIZE : 4K;

MEMORY { RAM (rwx) : ORIGIN = 0x00000000, LENGTH = 64K }

SECTIONS
{
    .text : {
        *(.text.init)
        *(.text .text.*)
    } > RAM

    .rodata : ALIGN(4) {
        *(.rodata .rodata.*)
        *(.srodata .srodata.*)
    } > RAM

    .data : ALIGN(4) {
        *(.data .data.*)
        __global_pointer$ = . + 0x800;
        *(.sdata .sdata.*)
    } > RAM

    .bss (NOLOAD) : ALIGN(4) {
        __bss_start = .;
        *(.sbss .sbss.*)
        *(.bss .bss.*)
        *(COMMON)
        . = ALIGN(4);
        __bss_end = .;
    } > RAM

    __image_end = .;
    __stack_top = ORIGIN(RAM) + RAM_SIZE;
    ASSERT(__image_end <= __stack_top - STACK_SIZE, "program too large: overlaps the stack reserve")

    /DISCARD/ : { *(.comment) *(.riscv.attributes) *(.note*) *(.eh_frame*) }
}
