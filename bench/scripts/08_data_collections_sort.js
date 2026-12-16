// 08_data_collections_sort.js — Map, Set (ES2025 set ops), TimSort, WeakMap & Iterator helpers
const __t0 = performance.now();

function makeRng(seed) {
  let s = seed >>> 0;
  return () => {
    s = (Math.imul(s, 1664525) + 1013904223) >>> 0;
    return s;
  };
}

const rng = makeRng(1337);

// 1. Word & bigram frequency indexing via Map
const vocab = [
  "alpha", "beta", "gamma", "delta", "epsilon", "zeta", "eta", "theta",
  "iota", "kappa", "lambda", "mu", "nu", "xi", "omicron", "pi",
  "rho", "sigma", "tau", "upsilon", "phi", "chi", "psi", "omega",
  "kernel", "parser", "closure", "promise", "module", "bytecode", "stack", "frame"
];

const freq = new Map();
const bigrams = new Map();
let prev = vocab[0];
for (let i = 0; i < 60000; i++) {
  const w = vocab[rng() % vocab.length];
  freq.set(w, (freq.get(w) || 0) + 1);
  const bg = prev + ":" + w;
  bigrams.set(bg, (bigrams.get(bg) || 0) + 1);
  prev = w;
}

// 2. Stable multi-key TimSort on 15,000 structured records
const rows = [];
const wm = new WeakMap();
for (let i = 0; i < 15000; i++) {
  const row = {
    id: i,
    bucket: rng() % 25,
    score: rng() % 1000,
    name: vocab[i % vocab.length] + "_" + (i % 97),
  };
  wm.set(row, (row.bucket * 31 + row.score) ^ i);
  rows.push(row);
}

// Sort by score ascending, then bucket ascending (checking stability on ties via id order!)
rows.sort((a, b) => a.score - b.score);
rows.sort((a, b) => a.bucket - b.bucket);

let stableOk = 1;
let wmChecksum = 0;
for (let i = 1; i < rows.length; i++) {
  const a = rows[i - 1], b = rows[i];
  if (a.bucket > b.bucket) stableOk = 0;
  if (a.bucket === b.bucket && a.score > b.score) stableOk = 0;
  if (a.bucket === b.bucket && a.score === b.score && a.id > b.id) stableOk = 0;
  wmChecksum = (wmChecksum + wm.get(b)) | 0;
}

// 3. ES2025 Set algebra (union, intersection, difference, symmetricDifference)
const setA = new Set();
const setB = new Set();
const setC = new Set();
for (let i = 0; i < 4000; i++) {
  setA.add(rng() % 5000);
  setB.add(rng() % 5000);
  setC.add(rng() % 5000);
}
const uAB = setA.union(setB);
const iAB = setA.intersection(setB);
const dAC = setA.difference(setC);
const symBC = setB.symmetricDifference(setC);

// 4. ES2025 Iterator helpers (.filter, .map, .drop, .take, .reduce)
const topBigramSum = bigrams.entries()
  .filter(([, count]) => count >= 55)
  .map(([k, count]) => k.length * count)
  .drop(3)
  .take(120)
  .reduce((acc, v) => acc + v, 0);

const __t1 = performance.now();
console.log(
  "CHECK freq=" + freq.size + " bg=" + bigrams.size +
  " stable=" + stableOk + " wm=" + (wmChecksum >>> 0) +
  " sets=" + uAB.size + "/" + iAB.size + "/" + dAC.size + "/" + symBC.size +
  " iterSum=" + topBigramSum
);
console.log("BENCH_TIME_MS=" + (__t1 - __t0).toFixed(3));
