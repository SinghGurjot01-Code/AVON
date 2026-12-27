#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
static void qsort_arr(int64_t *a, int64_t lo, int64_t hi) {
    if (lo >= hi) return;
    int64_t pivot = a[(lo + hi) >> 1];
    int64_t i = lo, j = hi;
    while (i <= j) {
        while (a[i] < pivot) i++;
        while (a[j] > pivot) j--;
        if (i <= j) {
            int64_t t = a[i]; a[i] = a[j]; a[j] = t;
            i++; j--;
        }
    }
    if (lo < j) qsort_arr(a, lo, j);
    if (i < hi) qsort_arr(a, i, hi);
}
int main(void) {
    const int64_t n = 50000;
    int64_t *a = (int64_t*)malloc((size_t)n * sizeof(int64_t));
    int64_t seed = 123456789;
    for (int64_t k = 0; k < n; k++) { seed = (seed * 1103515245LL + 12345LL) & 2147483647LL; a[k] = seed; }
    qsort_arr(a, 0, n - 1);
    int64_t chk = 0;
    for (int64_t i = 0; i < n; i++) chk = (chk + a[i] * (i + 1)) & 2147483647LL;
    free(a);
    printf("%lld\n", (long long)chk);
    return 0;
}
