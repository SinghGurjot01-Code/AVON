def sieve(n):
    p = [1] * (n + 1)
    p[0] = p[1] = 0
    i = 2
    while i * i <= n:
        if p[i] == 1:
            for m in range(i * i, n + 1, i):
                p[m] = 0
        i += 1
    return sum(p)
print(sieve(1000000))
