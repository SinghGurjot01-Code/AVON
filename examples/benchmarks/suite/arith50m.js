function runLoop(limit) {
    let acc = 0;
    for (let i = 0; i < limit; i++) {
        acc = (acc + ((i * 3) ^ (i >> 2))) & 2147483647;
    }
    return acc;
}
console.log(runLoop(50000000));
