#include <stdio.h>
#include "conv2d.h"

/*
 * Same generic sliding-window multiply-accumulate as before.
 * win_h, win_w, stride, channels are all variables you type in at runtime.
 */
void print_grid(const char *label, int *g, int h, int w) {
    printf("%s (%dx%d):\n", label, h, w);
    for (int r = 0; r < h; r++) {
        for (int c = 0; c < w; c++) printf("%4d ", g[r*w+c]);
        printf("\n");
    }
    printf("\n");
}

int read_int(const char *prompt, int *value) {
    printf("%s", prompt);
    if (scanf("%d", value) != 1) {
        fprintf(stderr, "Invalid or missing integer input.\n");
        return 0;
    }
    return 1;
}

int main(void) {
    int num_tests;
    if (!read_int("How many test cases do you want to run? ", &num_tests) || num_tests < 0) {
        fprintf(stderr, "Test case count must be a non-negative integer.\n");
        return 1;
    }

    for (int t = 1; t <= num_tests; t++) {
        printf("\n========== TEST CASE %d ==========\n", t);

        int data_h, data_w, channels, win_h, win_w, stride;
        if (!read_int("Data height (rows): ", &data_h) ||
            !read_int("Data width (cols): ", &data_w) ||
            !read_int("Number of channels: ", &channels) ||
            !read_int("Weight window height: ", &win_h) ||
            !read_int("Weight window width: ", &win_w) ||
            !read_int("Stride: ", &stride)) return 1;

        if (data_h <= 0 || data_w <= 0 || channels <= 0 || win_h <= 0 || win_w <= 0 || stride <= 0) {
            fprintf(stderr, "Dimensions, channels, window sizes, and stride must be positive. Skipping this case.\n");
            continue;
        }

        if (win_h > data_h || win_w > data_w) {
            printf("Window is bigger than data in one dimension. Skipping this test case.\n");
            continue;
        }

        if (data_h > 1024 / data_w || channels > 1024 / (data_h * data_w) ||
            win_h > 1024 / win_w || channels > 1024 / (win_h * win_w)) {
            fprintf(stderr, "Input exceeds the 1024-element data or weight capacity. Skipping this case.\n");
            continue;
        }

        int data_size = channels * data_h * data_w;
        int weight_size = channels * win_h * win_w;
        int data[1024], weights[1024];

        printf("\nEnter %d data values, one channel at a time, row by row:\n", data_size);
        for (int c = 0; c < channels; c++) {
            printf("-- Channel %d (%d values) --\n", c, data_h*data_w);
            for (int i = 0; i < data_h*data_w; i++) {
                char prompt[64];
                sprintf(prompt, "  data[channel %d][%d]: ", c, i);
                if (!read_int(prompt, &data[c*data_h*data_w + i])) return 1;
            }
        }

        printf("\nEnter %d weight values, one channel at a time:\n", weight_size);
        for (int c = 0; c < channels; c++) {
            printf("-- Channel %d weights (%d values) --\n", c, win_h*win_w);
            for (int i = 0; i < win_h*win_w; i++) {
                char prompt[64];
                sprintf(prompt, "  weight[channel %d][%d]: ", c, i);
                if (!read_int(prompt, &weights[c*win_h*win_w + i])) return 1;
            }
        }

        int out[1024], oh, ow;
        if (conv2d(data, (size_t)data_size, data_h, data_w,
                   weights, (size_t)weight_size, win_h, win_w, stride, channels,
                   out, sizeof out / sizeof out[0], &oh, &ow) != 0) {
            fprintf(stderr, "Invalid convolution configuration or buffer capacity.\n");
            return 1;
        }

        printf("\n--- Result for test case %d ---\n", t);
        print_grid("output", out, oh, ow);
    }

    printf("Done. Ran %d test case(s).\n", num_tests);
    return 0;
}
