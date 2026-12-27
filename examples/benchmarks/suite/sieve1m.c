#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
static int64_t sieve(int64_t n) {
    int64_t *is_prime = (int64_t*)malloc((size_t)(n + 1) * sizeof(int64_t));
    for (int64_t i = 0; i <= n; i++) is_prime[i] = 1;
    is_prime[0] = 0; is_prime[1] = 0;
    for (int64_t p = 2; p * p <= n; p++) {
        if (is_prime[p] == 1) {
            for (int64_t m = p * p; m <= n; m += p) is_prime[m] = 0;
        }
    }
    int64_t count = 0;
    for (int64_t k = 2; k <= n; k++) if (is_prime[k] == 1) count++;
    free(is_prime);
    return count;
}
int main(void) { printf("%lld\n", (long long)sieve(1000000)); return 0; }
