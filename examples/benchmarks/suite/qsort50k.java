public class qsort50k {
    static void qsort(long[] a, int lo, int hi) {
        if (lo >= hi) return;
        long pivot = a[(lo + hi) >> 1];
        int i = lo, j = hi;
        while (i <= j) {
            while (a[i] < pivot) i++;
            while (a[j] > pivot) j--;
            if (i <= j) { long t = a[i]; a[i] = a[j]; a[j] = t; i++; j--; }
        }
        if (lo < j) qsort(a, lo, j);
        if (i < hi) qsort(a, i, hi);
    }
    public static void main(String[] args) {
        int n = 50000;
        long[] a = new long[n];
        long seed = 123456789L;
        for (int k = 0; k < n; k++) { seed = (seed * 1103515245L + 12345L) & 2147483647L; a[k] = seed; }
        qsort(a, 0, n - 1);
        long chk = 0;
        for (int i = 0; i < n; i++) chk = (chk + a[i] * (i + 1)) & 2147483647L;
        System.out.println(chk);
    }
}
