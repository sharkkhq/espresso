// 19_hot_calls_array_hofs.js — Hot function calls, recursion, and Array HOF pipelines (map/filter/reduce)
const __t0 = performance.now();

// 1. Hot numeric helper calls (modular hash + iterative polynomial evaluation)
function evalPoly(x, a, b, c, d) {
  let acc = a;
  acc = acc * x + b;
  acc = acc * x + c;
  acc = acc * x + d;
  return acc;
}

function collatzLen(n) {
  let steps = 0;
  while (n > 1) {
    if ((n & 1) === 0) n = n / 2;
    else n = 3 * n + 1;
    steps++;
  }
  return steps;
}

let polySum = 0;
for (let i = 1; i <= 50000; i++) {
  polySum += evalPoly((i % 17) * 0.125, 1.5, -0.75, 2.25, -1.0);
}

let colMax = 0, colTotal = 0;
for (let n = 1; n <= 4000; n++) {
  const s = collatzLen(n);
  colTotal += s;
  if (s > colMax) colMax = s;
}

// 2. Recursive divide-and-conquer (fib + tak + merge-free partition count)
function fib(n) {
  return n < 2 ? n : fib(n - 1) + fib(n - 2);
}
function tak(x, y, z) {
  if (y >= x) return z;
  return tak(tak(x - 1, y, z), tak(y - 1, z, x), tak(z - 1, x, y));
}
const f33 = fib(33);
const t24 = tak(24, 16, 8);

// 3. Dense Array HOF pipelines (.map, .filter, .reduce, .some, .every)
const data = new Array(80000);
for (let i = 0; i < data.length; i++) data[i] = (i * 17 + 31) % 997;

let hofAcc = 0;
for (let rep = 0; rep < 6; rep++) {
  const mapped = data.map(x => (x * 3 + rep) % 1021);
  const filtered = mapped.filter(x => (x & 1) === 0 && x > 200);
  hofAcc = (hofAcc + filtered.reduce((a, b) => a + b, 0)) % 1000000007;
  if (!filtered.every(x => x > 200) || !filtered.some(x => x > 900)) {
    throw new Error("HOF invariant failed");
  }
}

const __t1 = performance.now();
console.log(
  "CHECK poly=" + polySum.toFixed(2) + " col=" + colTotal + "/" + colMax +
  " fib33=" + f33 + " tak=" + t24 + " hof=" + hofAcc
);
console.log("BENCH_TIME_MS=" + (__t1 - __t0).toFixed(3));
