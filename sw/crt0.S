# C runtime start-up for the SoC.
# The whole image (.text, .rodata, .data) is loaded into the unified RAM
# from the hex file, so .data needs no copy. .bss is cleared here.
# main's return value is written to the exit register (0 = pass).

    .section .text.init, "ax"
    .globl _start
_start:
    .option push
    .option norelax
    la   gp, __global_pointer$
    .option pop
    la   sp, __stack_top

    la   t0, __bss_start
    la   t1, __bss_end
1:  bgeu t0, t1, 2f
    sw   zero, 0(t0)
    addi t0, t0, 4
    j    1b
2:
    call main

    li   t0, 0x10000000
    sw   a0, 4(t0)          # exit(main())
3:  j    3b
