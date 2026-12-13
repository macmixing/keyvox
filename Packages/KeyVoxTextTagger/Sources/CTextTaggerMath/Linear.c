#include "CTextTaggerMath.h"
#include <string.h>
#if defined(__aarch64__)
#include <arm_neon.h>
#endif

static float scale_at(const uint16_t *scales, int i) {
    _Float16 value;
    memcpy(&value, scales + i, sizeof(value));
    return (float)value;
}

void kv_unpack(const int8_t *weights, const uint16_t *scales, float *out, int rows, int width) {
    for (int i = 0; i < rows; ++i) {
        float scale = scale_at(scales, i);
        int j = 0;
#if defined(__aarch64__)
        for (; j + 8 <= width; j += 8) {
            int16x8_t wide = vmovl_s8(vld1_s8(weights + j));
            float32x4_t low = vcvtq_f32_s32(vmovl_s16(vget_low_s16(wide)));
            float32x4_t high = vcvtq_f32_s32(vmovl_high_s16(wide));
            vst1q_f32(out + j, vmulq_n_f32(low, scale));
            vst1q_f32(out + j + 4, vmulq_n_f32(high, scale));
        }
#endif
        for (; j < width; ++j)
            out[j] = (float)weights[j] * scale;
        weights += width;
        out += width;
    }
}

void kv_scalar(const float *x, const int8_t *w, const uint16_t *scales,
               float *out, int m, int n, int k) {
    for (int i = 0; i < m; ++i)
        for (int j = 0; j < n; ++j) {
            float sum = 0, scale = scale_at(scales, j);
            for (int p = 0; p < k; ++p)
                sum += x[i*k+p] * ((float)w[j*k+p] * scale);
            out[i*n+j] = sum;
        }
}

// Limit the number of rows for the wider down projection.
void kv_linear(const float *x, const int8_t *w, const uint16_t *scales,
               float *out, float *scratch, int m, int n, int k) {
#if defined(__aarch64__)
    const int capacity = KV_TILE_FLOATS / k;
    const int stride = capacity < KV_TILE_ROWS ? capacity : KV_TILE_ROWS;
    for (int base = 0; base < n; base += stride) {
        int rows = n - base < stride ? n - base : stride;
        kv_unpack(w + base*k, scales + base, scratch, rows, k);
        for (int i = 0; i < m; ++i) {
            const float *a = x + i*k;
            int j = 0;
            for (; j+4 <= rows; j += 4) {
                const float *b = scratch + j*k;
                float32x4_t s0 = vdupq_n_f32(0), s1 = s0, s2 = s0, s3 = s0;
                int p = 0;
                for (; p+4 <= k; p += 4) {
                    float32x4_t v = vld1q_f32(a+p);
                    s0 = vfmaq_f32(s0, v, vld1q_f32(b+p));
                    s1 = vfmaq_f32(s1, v, vld1q_f32(b+k+p));
                    s2 = vfmaq_f32(s2, v, vld1q_f32(b+2*k+p));
                    s3 = vfmaq_f32(s3, v, vld1q_f32(b+3*k+p));
                }
                float *dest = out + i*n + base+j;
                vst1q_f32(dest, vpaddq_f32(vpaddq_f32(s0,s1), vpaddq_f32(s2,s3)));
                for (; p < k; ++p)
                    for (int t = 0; t < 4; ++t) dest[t] += a[p] * b[t*k+p];
            }
            for (; j < rows; ++j) {
                float sum = 0;
                for (int p = 0; p < k; ++p) sum += a[p] * scratch[j*k+p];
                out[i*n+base+j] = sum;
            }
        }
    }
#else
    kv_scalar(x, w, scales, out, m, n, k);
#endif
}

void kv_product(const float *a, const float *b, float *out, int m, int n, int k,
                int lda, int ldb, int ldc, int transpose, float scale) {
    for (int i = 0; i < m; ++i)
        for (int j = 0; j < n; ++j) {
            float sum = 0;
            for (int p = 0; p < k; ++p)
                sum += a[i*lda+p] * b[transpose ? j*ldb+p : p*ldb+j];
            out[i*ldc+j] = sum * scale;
        }
}
