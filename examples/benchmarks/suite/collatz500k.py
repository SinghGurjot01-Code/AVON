total = 0
for i in range(1, 500001):
    n = i
    steps = 0
    while n != 1:
        if (n & 1) == 0:
            n >>= 1
        else:
            n = 3 * n + 1
        steps += 1
    total += steps
print(total)
