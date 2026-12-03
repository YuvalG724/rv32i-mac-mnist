/* Linker script for riscv-tests on this SoC: everything from address 0. */
OUTPUT_ARCH(riscv)
ENTRY(_start)
MEMORY { RAM (rwx) : ORIGIN = 0x00000000, LENGTH = 64K }
SECTIONS
{
    .text   : { *(.text.init) *(.text .text.*) } > RAM
    .rodata : { *(.rodata .rodata.*) } > RAM
    .data   : ALIGN(64) { *(.data .data.*) *(.sdata .sdata.*) } > RAM
    .bss    : ALIGN(16) { *(.bss .bss.*) *(.sbss .sbss.*) *(COMMON) } > RAM
}
