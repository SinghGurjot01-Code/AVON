public class mandel400 {
    static long mandel(int size, int maxIt) {
        long total = 0;
        for (int py = 0; py < size; py++) {
            double ci = py * (2.0 / size) - 1.0;
            for (int px = 0; px < size; px++) {
                double cr = px * (2.5 / size) - 2.0;
                double zr = 0.0, zi = 0.0;
                int it = 0;
                while (it < maxIt) {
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
    public static void main(String[] args) { System.out.println(mandel(400, 200)); }
}
