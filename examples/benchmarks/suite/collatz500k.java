public class collatz500k {
    static long collatz(long n) {
        long steps = 0;
        while (n != 1) {
            if ((n & 1) == 0) n >>= 1;
            else n = 3 * n + 1;
            steps++;
        }
        return steps;
    }
    public static void main(String[] args) {
        long total = 0;
        for (long i = 1; i <= 500000; i++) total += collatz(i);
        System.out.println(total);
    }
}
