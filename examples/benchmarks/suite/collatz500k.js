function collatz(n) {
    let steps = 0;
    while (n !== 1) {
        if (n % 2 === 0) n /= 2;
        else n = 3 * n + 1;
        steps++;
    }
    return steps;
}
let total = 0;
for (let i = 1; i <= 500000; i++) total += collatz(i);
console.log(total);
