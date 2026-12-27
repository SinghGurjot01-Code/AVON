#include <stdio.h>
#include <stdint.h>
static int64_t mandel(int64_t size, int64_t max_it) {
    int64_t total = 0;
    for (int64_t py = 0; py < size; py++) {
        double ci = (double)py * (2.0 / (double)size) - 1.0;
        for (int64_t px = 0; px < size; px++) {
            double cr = (double)px * (2.5 / (double)size) - 2.0;
            double zr = 0.0, zi = 0.0;
            int64_t it = 0;
            while (it < max_it) {
                double zr2 = zr * zr, zi2 = zi * zi;
                if (zr2 + zi2 > 4.0) break;
                zi = 2.0 * zr * zi + ci;
                zr = zr2 - zi2 + cr;
                it++;
            }
            total += it;
        }
    }
    return total;
}
int main(void) { printf("%lld\n", (long long)mandel(400, 200)); return 0; }
