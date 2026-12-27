def run_loop(limit):
    acc = 0
    for i in range(limit):
        acc = (acc + ((i * 3) ^ (i >> 2))) & 2147483647
    return acc
print(run_loop(50000000))
