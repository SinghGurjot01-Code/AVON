def mandel(size, max_it):
    total = 0
    for py in range(size):
        ci = py * (2.0 / size) - 1.0
        for px in range(size):
            cr = px * (2.5 / size) - 2.0
            zr = 0.0
            zi = 0.0
            it = 0
            while it < max_it:
                zr2 = zr * zr
                zi2 = zi * zi
                if zr2 + zi2 > 4.0:
                    break
                zi = 2.0 * zr * zi + ci
                zr = zr2 - zi2 + cr
                it += 1
            total += it
    return total
print(mandel(400, 200))
