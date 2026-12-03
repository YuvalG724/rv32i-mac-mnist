/* Printing: the output is compared byte for byte with hello.expected. */
#include "lib.h"

int main(void)
{
    print_str("Hello from RV32I\n");
    print_dec(0);           print_char('\n');
    print_dec(42);          print_char('\n');
    print_dec(-1);          print_char('\n');
    print_dec(INT32_MAX);   print_char('\n');
    print_dec(INT32_MIN);   print_char('\n');
    print_udec(UINT32_MAX); print_char('\n');
    print_hex(0xdeadbeefu, 8); print_char('\n');
    print_hex(0x0000abcdu, 8); print_char('\n');
    return 0;
}
