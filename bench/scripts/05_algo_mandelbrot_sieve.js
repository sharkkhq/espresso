// 05_algo_mandelbrot_sieve.js — Integer/bitwise loops, Sieve of Eratosthenes, Mandelbrot & recursion
const __t0 = performance.now();

function sieveCount(limit) {
  const flags = new Uint8Array(limit + 1);
  flags.fill(1);
  flags[0] = 0;
  flags[1] = 0;
  const sq = Math.floor(Math.sqrt(limit));
  for (let p = 2; p <= sq; p++) {
    if (flags[p]) {
      for (let m = p * p; m <= limit; m += p) flags[m] = 0;
    }
  }
  let count = 0;
  let last = 0;
  for (let i = 2; i <= limit; i++) {
    if (flags[i]) { count++; last = i; }
  }
  return count * 1000000 + last;
}

function mandelbrot(size, maxIter) {
  let total = 0;
  let inside = 0;
  const inv = 1 / size;
  for (let y = 0; y < size; y++) {
    const ci = y * inv * 2.4 - 1.2;
    for (let x = 0; x < size; x++) {
      const cr = x * inv * 3.0 - 2.1;
      let zr = 0.0, zi = 0.0, iter = 0;
      while (iter < maxIter) {
        const zr2 = zr * zr;
        const zi2 = zi * zi;
        if (zr2 + zi2 > 4.0) break;
        zi = 2.0 * zr * zi + ci;
        zr = zr2 - zi2 + cr;
        iter++;
      }
      total += iter;
      if (iter === maxIter) inside++;
    }
  }
  return total * 100000 + inside;
}

function fib(n) {
  return n < 2 ? n : fib(n - 1) + fib(n - 2);
}

function tak(x, y, z) {
  if (y >= x) return z;
  return tak(tak(x - 1, y, z), tak(y - 1, z, x), tak(z - 1, x, y));
}

const s1 = sieveCount(1000000);
const m1 = mandelbrot(320, 80);
const f1 = fib(32);
const t1 = tak(24, 16, 8);

const __t1 = performance.now();
console.log("CHECK sieve=" + s1 + " mandel=" + m1 + " fib32=" + f1 + " tak=" + t1);
console.log("BENCH_TIME_MS=" + (__t1 - __t0).toFixed(3));
