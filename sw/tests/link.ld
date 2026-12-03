/* Linker script for bare-metal assembly tests: everything at address 0. */
OUTPUT_ARCH(riscv)
ENTRY(_start)
MEMORY { RAM (rwx) : ORIGIN = 0x00000000, LENGTH = 64K }
SECTIONS
{
    .text   : { *(.text.init) *(.text .text.*) } > RAM
    .rodata : { *(.rodata .rodata.*) } > RAM
    .data   : ALIGN(4) { *(.data .data.*) *(.sdata .sdata.*) } > RAM
    .bss    : ALIGN(4) { *(.bss .bss.*) *(.sbss .sbss.*) *(COMMON) } > RAM
}
