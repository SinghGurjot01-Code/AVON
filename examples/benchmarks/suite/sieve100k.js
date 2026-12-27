function sieve(n) {
    const p = new BigInt64Array(n + 1);
    p.fill(1n); p[0] = 0n; p[1] = 0n;
    for (let i = 2; i * i <= n; i++)
        if (p[i] === 1n)
            for (let m = i * i; m <= n; m += i) p[m] = 0n;
    let c = 0;
    for (let k = 2; k <= n; k++) if (p[k] === 1n) c++;
    return c;
}
console.log(sieve(100000));
