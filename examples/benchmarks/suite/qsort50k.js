function qsort(a, lo, hi) {
    if (lo >= hi) return;
    const pivot = a[(lo + hi) >> 1];
    let i = lo, j = hi;
    while (i <= j) {
        while (a[i] < pivot) i++;
        while (a[j] > pivot) j--;
        if (i <= j) { const t = a[i]; a[i] = a[j]; a[j] = t; i++; j--; }
    }
    if (lo < j) qsort(a, lo, j);
    if (i < hi) qsort(a, i, hi);
}
const n = 50000;
const a = new BigInt64Array(n);
let seed = 123456789n;
for (let k = 0; k < n; k++) { seed = (seed * 1103515245n + 12345n) & 2147483647n; a[k] = seed; }
qsort(a, 0, n - 1);
let chk = 0n;
for (let i = 0; i < n; i++) chk = (chk + a[i] * BigInt(i + 1)) & 2147483647n;
console.log(chk.toString());
