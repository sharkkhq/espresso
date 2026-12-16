// 01_startup_empty.js — Cold-start latency, baseline RSS, and minimal init overhead
const __t0 = performance.now();
const x = 1 + 2;
const __t1 = performance.now();
console.log("CHECK startup=" + x);
console.log("BENCH_TIME_MS=" + (__t1 - __t0).toFixed(3));
