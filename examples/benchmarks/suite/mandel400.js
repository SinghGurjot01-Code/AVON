function mandel(size, maxIt) {
    let total = 0;
    for (let py = 0; py < size; py++) {
        const ci = py * (2.0 / size) - 1.0;
        for (let px = 0; px < size; px++) {
            const cr = px * (2.5 / size) - 2.0;
            let zr = 0.0, zi = 0.0, it = 0;
            while (it < maxIt) {
                const zr2 = zr * zr, zi2 = zi * zi;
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
console.log(mandel(400, 200));
