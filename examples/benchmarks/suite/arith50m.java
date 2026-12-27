public class arith50m {
    static long runLoop(long limit) {
        long acc = 0;
        for (long i = 0; i < limit; i++) {
            acc = (acc + ((i * 3) ^ (i >> 2))) & 2147483647L;
        }
        return acc;
    }
    public static void main(String[] args) { System.out.println(runLoop(50000000L)); }
}
