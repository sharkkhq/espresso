// 13_bigint_binary_codec.js — Arbitrary-precision BigInt math + DataView/TypedArray binary CRC32 & Base64
const __t0 = performance.now();

// 1. BigInt modular exponentiation & Miller-Rabin deterministic primality checks
function modPow(base, exp, mod) {
  let res = 1n;
  base %= mod;
  while (exp > 0n) {
    if (exp & 1n) res = (res * base) % mod;
    exp >>= 1n;
    base = (base * base) % mod;
  }
  return res;
}

function isProbablePrime(n) {
  if (n < 2n) return false;
  const small = [2n, 3n, 5n, 7n, 11n, 13n, 17n, 19n, 23n, 29n];
  for (const p of small) {
    if (n === p) return true;
    if (n % p === 0n) return false;
  }
  let d = n - 1n;
  let r = 0;
  while ((d & 1n) === 0n) { d >>= 1n; r++; }
  const bases = [2n, 3n, 5n, 7n, 11n, 13n];
  for (const a of bases) {
    let x = modPow(a, d, n);
    if (x === 1n || x === n - 1n) continue;
    let composite = true;
    for (let i = 1; i < r; i++) {
      x = (x * x) % n;
      if (x === n - 1n) { composite = false; break; }
    }
    if (composite) return false;
  }
  return true;
}

// Find primes near 2^96 and test 256-bit modular exponentiation
let primeCount = 0;
let primeSum = 0n;
const base96 = (1n << 96n) + 1n;
for (let offset = 0n; offset < 1200n; offset += 2n) {
  const cand = base96 + offset;
  if (isProbablePrime(cand)) {
    primeCount++;
    primeSum += cand & 0xffffn;
  }
}

// Fast doubling BigInt Fibonacci(5000)
function fibBig(n) {
  function helper(k) {
    if (k === 0) return [0n, 1n];
    const [a, b] = helper(k >> 1);
    const c = a * ((b << 1n) - a);
    const d = a * a + b * b;
    return (k & 1) ? [d, c + d] : [c, d];
  }
  return helper(n)[0];
}

let fibHexTail = "";
for (let i = 0; i < 40; i++) {
  const f = fibBig(4000 + i);
  if (i === 39) fibHexTail = (f & 0xffffffffffffffffn).toString(16);
}

// 2. Binary packet encode/decode with DataView + CRC32 + Base64 (btoa/atob)
const crcTable = new Uint32Array(256);
for (let i = 0; i < 256; i++) {
  let c = i;
  for (let k = 0; k < 8; k++) c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
  crcTable[i] = c >>> 0;
}
function crc32(bytes) {
  let c = 0xffffffff;
  for (let i = 0; i < bytes.length; i++) {
    c = crcTable[(c ^ bytes[i]) & 0xff] ^ (c >>> 8);
  }
  return (c ^ 0xffffffff) >>> 0;
}

const pktBuf = new ArrayBuffer(16384);
const dv = new DataView(pktBuf);
const u8 = new Uint8Array(pktBuf);
let crcAcc = 0;
for (let frame = 0; frame < 60; frame++) {
  let off = 0;
  for (let rec = 0; rec < 512; rec++) {
    dv.setUint32(off, (frame * 1000 + rec) >>> 0, false);
    dv.setFloat64(off + 4, (rec + 1) * 0.125 + frame, true);
    dv.setInt32(off + 12, (rec * 37 - frame * 13) | 0, true);
    dv.setUint32(off + 16, (rec ^ (frame << 8)) >>> 0, false);
    dv.setFloat32(off + 20, rec * 0.5, true);
    dv.setBigUint64(off + 24, BigInt(frame) * 1000000n + BigInt(rec), true);
    off += 32;
  }
  crcAcc = (crcAcc ^ crc32(u8)) >>> 0;
}

// Base64 roundtrip via btoa/atob on binary slice
let b64Ok = 1;
let sampleStr = "";
for (let i = 0; i < 2048; i++) sampleStr += String.fromCharCode(u8[i]);
for (let r = 0; r < 50; r++) {
  const enc = btoa(sampleStr);
  const dec = atob(enc);
  if (dec.length !== sampleStr.length || dec.charCodeAt(r * 7) !== sampleStr.charCodeAt(r * 7)) {
    b64Ok = 0;
  }
}

const __t1 = performance.now();
console.log(
  "CHECK primes=" + primeCount + " pSum=" + primeSum +
  " fibTail=" + fibHexTail + " crc=" + crcAcc + " b64Ok=" + b64Ok
);
console.log("BENCH_TIME_MS=" + (__t1 - __t0).toFixed(3));
