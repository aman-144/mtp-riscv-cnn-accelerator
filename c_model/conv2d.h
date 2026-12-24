#ifndef MTP_CONV2D_H
#define MTP_CONV2D_H

#include <stddef.h>
#include <stdint.h>

static inline int mtp_size_mul(size_t a, size_t b, size_t *result) {
    if (a != 0 && b > SIZE_MAX / a) return 0;
    *result = a * b;
    return 1;
}

/* Returns 0 on success and -1 for invalid dimensions, pointers, or capacities. */
static inline int conv2d(const int *data, size_t data_len,
                         int data_h, int data_w,
                         const int *weights, size_t weights_len,
                         int win_h, int win_w, int stride, int channels,
                         int *out, size_t out_len, int *out_h, int *out_w) {
    size_t plane, data_required, weight_plane, weights_required, output_required;
    int rows, cols;

    if (!data || !weights || !out || !out_h || !out_w ||
        data_h <= 0 || data_w <= 0 || win_h <= 0 || win_w <= 0 ||
        stride <= 0 || channels <= 0 || win_h > data_h || win_w > data_w)
        return -1;

    if (!mtp_size_mul((size_t)data_h, (size_t)data_w, &plane) ||
        !mtp_size_mul(plane, (size_t)channels, &data_required) ||
        !mtp_size_mul((size_t)win_h, (size_t)win_w, &weight_plane) ||
        !mtp_size_mul(weight_plane, (size_t)channels, &weights_required))
        return -1;

    rows = (data_h - win_h) / stride + 1;
    cols = (data_w - win_w) / stride + 1;
    if (!mtp_size_mul((size_t)rows, (size_t)cols, &output_required) ||
        data_len < data_required || weights_len < weights_required || out_len < output_required)
        return -1;

    for (int orow = 0; orow < rows; ++orow) {
        for (int ocol = 0; ocol < cols; ++ocol) {
            int total = 0;
            for (int c = 0; c < channels; ++c) {
                for (int wr = 0; wr < win_h; ++wr) {
                    for (int wc = 0; wc < win_w; ++wc) {
                        size_t di = (size_t)c * plane + (size_t)(orow * stride + wr) * data_w + (ocol * stride + wc);
                        size_t wi = (size_t)c * weight_plane + (size_t)wr * win_w + wc;
                        total += data[di] * weights[wi];
                    }
                }
            }
            out[(size_t)orow * cols + ocol] = total;
        }
    }
    *out_h = rows;
    *out_w = cols;
    return 0;
}

#endif
