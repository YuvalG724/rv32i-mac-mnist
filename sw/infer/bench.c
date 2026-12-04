/* Benchmark: for each test image, measure with the hardware cycle counter
 *   total : one full infer() call
 *   dot   : only the 74 dot_s8() calls of one inference (64 of length 196
 *           for the hidden layer, 10 of length 64 for the output layer),
 *           on the same operands, including call overhead and the loop
 *           around the calls
 *   empty : the counter read pair alone (measurement overhead)
 * Output per image (hex): "b <n> <total> <dot> <pred>", then "e <empty>"
 * and "done". Built with the same flags as every other variant. */
#include "lib.h"
#include "model.h"
#include "nn.h"
#include "test_images.h"

static int32_t acc1[64];
static int8_t  h[64];
static int32_t acc2[10];
static volatile int32_t sink;

int main(void)
{
    uint32_t e0 = read_cycle();
    uint32_t e1 = read_cycle();

    for (int n = 0; n < N_TEST_IMAGES; n++) {
        uint32_t t0 = read_cycle();
        int pred = infer(test_images[n], acc1, h, acc2);
        uint32_t t1 = read_cycle();

        int32_t s = 0;
        uint32_t d0 = read_cycle();
        for (int j = 0; j < MODEL_HIDDEN; j++)
            s += dot_s8(model_w1[j], test_images[n], MODEL_IN);
        for (int k = 0; k < MODEL_OUT; k++)
            s += dot_s8(model_w2[k], h, MODEL_HIDDEN);
        uint32_t d1 = read_cycle();
        sink = s;

        print_str("b ");
        print_hex((uint32_t)n, 2);   print_char(' ');
        print_hex(t1 - t0, 8);       print_char(' ');
        print_hex(d1 - d0, 8);       print_char(' ');
        print_hex((uint32_t)pred, 1);
        print_char('\n');
    }
    print_str("e ");
    print_hex(e1 - e0, 8);
    print_str("\ndone\n");
    return 0;
}
