function sieve(n) {
    const p = new Int32Array(n + 1);
    p.fill(1); p[0] = 0; p[1] = 0;
    for (let i = 2; i * i <= n; i++)
        if (p[i] === 1)
            for (let m = i * i; m <= n; m += i) p[m] = 0;
    let c = 0;
    for (let k = 2; k <= n; k++) if (p[k] === 1) c++;
    return c;
}
console.log(sieve(1000000));
