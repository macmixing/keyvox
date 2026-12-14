#pragma once
#include <stdint.h>
#include <stddef.h>

enum { KV_TILE_ROWS = 64, KV_TILE_FLOATS = KV_TILE_ROWS * 384 };

float kv_half(const uint16_t *values, int i);
void kv_unpack(const int8_t *weights, const uint16_t *scales, float *out, int rows, int width);
void kv_linear(const float *x, const int8_t *w, const uint16_t *scales,
               float *out, float *scratch, int m, int n, int k);
void kv_scalar(const float *x, const int8_t *w, const uint16_t *scales,
               float *out, int m, int n, int k);
void kv_product(const float *a, const float *b, float *out, int m, int n, int k,
                int lda, int ldb, int ldc, int transpose, float scale);
void kv_sha256(const uint8_t *data, size_t count, uint8_t *digest);
