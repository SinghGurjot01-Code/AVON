#include <stdio.h>
#include <stdint.h>
static int64_t run_loop(int64_t limit) {
    int64_t acc = 0;
    for (int64_t i = 0; i < limit; i++) {
        acc = (acc + ((i * 3) ^ (i >> 2))) & 2147483647;
    }
    return acc;
}
int main(void) { printf("%lld\n", (long long)run_loop(50000000)); return 0; }
