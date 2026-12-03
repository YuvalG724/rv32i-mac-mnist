/* Runs the network on the exported test images and prints every
 * intermediate value for ml/check_infer.py. Values are printed in hex
 * (two's complement), which needs no division. Per image:
 *
 *   img <n>
 *   acc1 <64 x 8 hex digits>
 *   h <64 x 2 hex digits>
 *   acc2 <10 x 8 hex digits>
 *   pred <d> label <d>
 *   cycles <8 hex digits>          (cycle counter around infer() only)
 *
 * followed by "done <correct> <total>". */
#include "lib.h"
#include "nn.h"
#include "test_images.h"

static int32_t acc1[64];
static int8_t  h[64];
static int32_t acc2[10];

static void print_row32(const char *tag, const int32_t *v, int n)
{
    print_str(tag);
    for (int i = 0; i < n; i++) {
        print_char(' ');
        print_hex((uint32_t)v[i], 8);
    }
    print_char('\n');
}

int main(void)
{
    int correct = 0;
    for (int n = 0; n < N_TEST_IMAGES; n++) {
        uint32_t t0 = read_cycle();
        int pred = infer(test_images[n], acc1, h, acc2);
        uint32_t t1 = read_cycle();

        print_str("img ");
        print_udec((uint32_t)n);
        print_char('\n');
        print_row32("acc1", acc1, 64);
        print_str("h");
        for (int j = 0; j < 64; j++) {
            print_char(' ');
            print_hex((uint32_t)(uint8_t)h[j], 2);
        }
        print_char('\n');
        print_row32("acc2", acc2, 10);
        print_str("pred ");
        print_udec((uint32_t)pred);
        print_str(" label ");
        print_udec(test_labels[n]);
        print_char('\n');
        print_str("cycles ");
        print_hex(t1 - t0, 8);
        print_char('\n');
        if (pred == test_labels[n])
            correct++;
    }
    print_str("done ");
    print_udec((uint32_t)correct);
    print_char(' ');
    print_udec(N_TEST_IMAGES);
    print_char('\n');
    return 0;
}
