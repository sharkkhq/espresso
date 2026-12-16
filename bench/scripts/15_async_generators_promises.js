// 15_async_generators_promises.js — Promises, async/await, generators, async function* & microtasks
const __t0 = performance.now();

// 1. Synchronous generator pipeline: lazy range -> map -> filter -> zip
function* range(start, end) {
  for (let i = start; i < end; i++) yield i;
}
function* genMap(iter, fn) {
  for (const x of iter) yield fn(x);
}
function* genFilter(iter, pred) {
  for (const x of iter) if (pred(x)) yield x;
}
function* genTake(iter, limit) {
  let n = 0;
  for (const x of iter) {
    if (n++ >= limit) return;
    yield x;
  }
}

let syncSum = 0;
for (const v of genTake(genFilter(genMap(range(1, 50000), x => x * x + 3), x => (x % 7) === 0), 3000)) {
  syncSum = (syncSum + v) % 1000000007;
}

// 2. Async generator streaming pipeline + Promise.all / Promise.allSettled / Promise.withResolvers
async function* asyncChunks(count, chunkSize) {
  for (let c = 0; c < count; c++) {
    await Promise.resolve();
    const arr = new Int32Array(chunkSize);
    for (let i = 0; i < chunkSize; i++) arr[i] = ((c * 31 + i * 17) ^ 0x55) & 0x3ff;
    yield arr;
  }
}

async function* asyncTransform(stream) {
  for await (const chunk of stream) {
    let s = 0;
    for (let i = 0; i < chunk.length; i++) s += chunk[i];
    yield await Promise.resolve(s);
  }
}

async function runAsyncWork() {
  let streamAcc = 0;
  for await (const val of asyncTransform(asyncChunks(400, 64))) {
    streamAcc = (streamAcc + val) | 0;
  }

  // Fan-out / fan-in microtask batches
  let batchAcc = 0;
  for (let b = 0; b < 80; b++) {
    const tasks = [];
    for (let k = 0; k < 25; k++) {
      const { promise, resolve } = Promise.withResolvers();
      Promise.resolve(b * 25 + k).then(v => resolve((v * 3 + 1) ^ (k << 2)));
      tasks.push(promise);
    }
    const vals = await Promise.all(tasks);
    for (let i = 0; i < vals.length; i++) batchAcc = (batchAcc + vals[i]) | 0;
  }

  // Promise.allSettled with mix of resolved and rejected promises
  const mixed = [];
  for (let i = 0; i < 120; i++) {
    mixed.push((i % 5 === 0) ? Promise.reject(i) : Promise.resolve(i * 2));
  }
  const settled = await Promise.allSettled(mixed);
  let fulfilled = 0, rejected = 0;
  for (const s of settled) {
    if (s.status === "fulfilled") fulfilled += s.value;
    else rejected += s.reason;
  }

  return { streamAcc, batchAcc, fulfilled, rejected };
}

runAsyncWork().then(({ streamAcc, batchAcc, fulfilled, rejected }) => {
  const __t1 = performance.now();
  console.log(
    "CHECK syncSum=" + syncSum + " stream=" + streamAcc +
    " batch=" + batchAcc + " settled=" + fulfilled + "/" + rejected
  );
  console.log("BENCH_TIME_MS=" + (__t1 - __t0).toFixed(3));
});
