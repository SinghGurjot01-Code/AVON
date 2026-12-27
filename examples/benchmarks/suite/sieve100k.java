public class sieve100k {
    static long sieve(int n) {
        long[] p = new long[n + 1];
        for (int i = 0; i <= n; i++) p[i] = 1;
        p[0] = 0; p[1] = 0;
        for (int i = 2; (long)i * i <= n; i++)
            if (p[i] == 1)
                for (int m = i * i; m <= n; m += i) p[m] = 0;
        long c = 0;
        for (int k = 2; k <= n; k++) if (p[k] == 1) c++;
        return c;
    }
    public static void main(String[] args) { System.out.println(sieve(100000)); }
}
