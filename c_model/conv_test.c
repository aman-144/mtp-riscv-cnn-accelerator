#include <stdio.h>
#include "conv2d.h"

/*
 * Generic sliding-window multiply-accumulate.
 * data layout:    data[channel][row][col]   -> flattened as data[c*H*W + r*W + col]
 * weights layout: weights[channel][wr][wc]  -> flattened as weights[c*win_h*win_w + wr*win_w + wc]
 *
 * win_h, win_w, stride, channels are all VARIABLES, not fixed numbers.
 * This is the same loop structure your RISC-V core's C program would run.
 */
void print_grid(const char *label, int *g, int h, int w) {
    printf("%s (%dx%d):\n", label, h, w);
    for (int r = 0; r < h; r++) {
        for (int c = 0; c < w; c++) printf("%4d ", g[r*w+c]);
        printf("\n");
    }
    printf("\n");
}

int main(void) {

    /* ---------- TEST 1: your original "2x2 data" case, 1 channel, window = full data, stride 1 ---------- */
    {
        printf("=== TEST 1: 2x2 data, 2x2 window (N=2), stride 1, 1 channel ===\n");
        int data[4]    = {1,2,3,4};
        int weights[4] = {1,0,0,1};
        int out[16], oh, ow;
        if (conv2d(data, 4, 2, 2, weights, 4, 2, 2, 1, 1, out, 16, &oh, &ow)) return 1;
        print_grid("data", data, 2, 2);
        print_grid("weights", weights, 2, 2);
        print_grid("output", out, oh, ow);
        printf("Expected by hand: 1*1 + 2*0 + 3*0 + 4*1 = 5\n\n");
    }

    /* ---------- TEST 2: bigger data, smaller window, stride 1, 1 channel (N=2 window sliding over 4x4) ---------- */
    {
        printf("=== TEST 2: 4x4 data, 2x2 window (N=2), stride 1, 1 channel ===\n");
        int data[16] = {1,2,3,4, 5,6,7,8, 9,10,11,12, 13,14,15,16};
        int weights[4] = {1,0,0,1};
        int out[16], oh, ow;
        if (conv2d(data, 16, 4, 4, weights, 4, 2, 2, 1, 1, out, 16, &oh, &ow)) return 1;
        print_grid("data", data, 4, 4);
        print_grid("weights", weights, 2, 2);
        print_grid("output", out, oh, ow);
    }

    /* ---------- TEST 3: same data, but stride = 2 instead of 1 ---------- */
    {
        printf("=== TEST 3: same 4x4 data, 2x2 window, stride = 2 ===\n");
        int data[16] = {1,2,3,4, 5,6,7,8, 9,10,11,12, 13,14,15,16};
        int weights[4] = {1,0,0,1};
        int out[16], oh, ow;
        if (conv2d(data, 16, 4, 4, weights, 4, 2, 2, 2, 1, out, 16, &oh, &ow)) return 1;
        print_grid("output", out, oh, ow);
        printf("Notice: fewer output values than Test 2, because stride 2 skips positions.\n\n");
    }

    /* ---------- TEST 4: N=3 channels, proving cross-channel accumulation works ---------- */
    {
        printf("=== TEST 4: 2x2 data, 2x2 window, stride 1, 3 channels (R,G,B) ===\n");
        int data[12] = {
            1,2,3,4,      /* channel 0 (Red)   */
            9,8,7,6,      /* channel 1 (Green) */
            2,2,2,2       /* channel 2 (Blue)  */
        };
        int weights[12] = {
            1,0,0,1,      /* channel 0 weights */
            1,0,0,1,      /* channel 1 weights */
            1,0,0,1       /* channel 2 weights */
        };
        int out[16], oh, ow;
        if (conv2d(data, 12, 2, 2, weights, 12, 2, 2, 1, 3, out, 16, &oh, &ow)) return 1;
        print_grid("output", out, oh, ow);
        printf("Expected by hand: (1*1+4*1) + (9*1+6*1) + (2*1+2*1) = 5 + 15 + 4 = 24\n\n");
    }

    return 0;
}
