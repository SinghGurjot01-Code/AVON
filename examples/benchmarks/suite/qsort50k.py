def qsort(a, lo, hi):
    if lo >= hi: return
    pivot = a[(lo + hi) >> 1]
    i, j = lo, hi
    while i <= j:
        while a[i] < pivot: i += 1
        while a[j] > pivot: j -= 1
        if i <= j:
            a[i], a[j] = a[j], a[i]
            i += 1
            j -= 1
    if lo < j: qsort(a, lo, j)
    if i < hi: qsort(a, i, hi)
n = 50000
a = []
seed = 123456789
for _ in range(n):
    seed = (seed * 1103515245 + 12345) & 2147483647
    a.append(seed)
qsort(a, 0, n - 1)
chk = 0
for i, v in enumerate(a):
    chk = (chk + v * (i + 1)) & 2147483647
print(chk)
