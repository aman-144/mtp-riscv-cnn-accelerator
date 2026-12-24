#include <stdio.h>
#include "conv2d.h"

static int expect_invalid(const char *name, const int *data, size_t data_len,
                          int h, int w, const int *weights, size_t weights_len,
                          int wh, int ww, int stride, int channels,
                          int *out, size_t out_len, int *oh, int *ow) {
    if (conv2d(data, data_len, h, w, weights, weights_len, wh, ww,
               stride, channels, out, out_len, oh, ow) == 0) {
        fprintf(stderr, "FAIL: accepted %s\n", name);
        return 1;
    }
    printf("PASS: rejected %s\n", name);
    return 0;
}

int main(void) {
    int data[4] = {1, 2, 3, 4}, weights[1] = {2}, out[4] = {0};
    int oh = 0, ow = 0, failures = 0;
    if (conv2d(data, 4, 2, 2, weights, 1, 1, 1, 1, 1, out, 4, &oh, &ow) ||
        oh != 2 || ow != 2 || out[0] != 2 || out[3] != 8) {
        fprintf(stderr, "FAIL: valid boundary convolution\n");
        ++failures;
    } else puts("PASS: valid boundary convolution");

    failures += expect_invalid("null data", NULL, 4, 2, 2, weights, 1, 1, 1, 1, 1, out, 4, &oh, &ow);
    failures += expect_invalid("zero height", data, 4, 0, 2, weights, 1, 1, 1, 1, 1, out, 4, &oh, &ow);
    failures += expect_invalid("negative width", data, 4, 2, -1, weights, 1, 1, 1, 1, 1, out, 4, &oh, &ow);
    failures += expect_invalid("oversized filter", data, 4, 2, 2, weights, 1, 3, 1, 1, 1, out, 4, &oh, &ow);
    failures += expect_invalid("zero stride", data, 4, 2, 2, weights, 1, 1, 1, 0, 1, out, 4, &oh, &ow);
    failures += expect_invalid("zero channels", data, 4, 2, 2, weights, 1, 1, 1, 1, 0, out, 4, &oh, &ow);
    failures += expect_invalid("short data buffer", data, 3, 2, 2, weights, 1, 1, 1, 1, 1, out, 4, &oh, &ow);
    failures += expect_invalid("short weight buffer", data, 4, 2, 2, weights, 0, 1, 1, 1, 1, out, 4, &oh, &ow);
    failures += expect_invalid("short output buffer", data, 4, 2, 2, weights, 1, 1, 1, 1, 1, out, 3, &oh, &ow);
    failures += expect_invalid("null output dimensions", data, 4, 2, 2, weights, 1, 1, 1, 1, 1, out, 4, NULL, &ow);
    if (failures) return 1;
    puts("ALL CONV2D VALIDATION TESTS PASSED");
    return 0;
}
