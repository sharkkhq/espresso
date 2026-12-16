// 18_web_url_clone_encoding.js — WHATWG Web Globals: URL, URLSearchParams, TextEncoder/Decoder, structuredClone
const __t0 = performance.now();

// 1. URL & URLSearchParams parsing, normalization, mutation & sorting
let urlHash = 2166136261 >>> 0;
const base = "https://api.example.com:8443/v2/items/";
for (let i = 0; i < 2000; i++) {
  const u = new URL(`../orders/${i}/detail?z=${i % 19}&a=hello%20world&m=${i & 7}#sec-${i % 11}`, base);
  u.searchParams.append("extra", "val_" + (i % 5));
  u.searchParams.set("a", "updated_" + (i % 13));
  u.searchParams.sort();
  const href = u.href;
  urlHash = Math.imul(urlHash ^ href.length ^ href.charCodeAt(href.length - 1), 16777619) >>> 0;
}

// 2. TextEncoder & TextDecoder UTF-8 round-trips (ASCII, Latin, CJK, Emoji)
const enc = new TextEncoder();
const dec = new TextDecoder("utf-8");
const payload = "ASCII-12345 | Café résumé naïve | 日本語テスト漢字 | Ελληνικά | 🚀🎯⚡☕ ".repeat(40);
let utf8Bytes = 0;
let roundtripOk = 1;
const scratch = new Uint8Array(payload.length * 4);
for (let r = 0; r < 250; r++) {
  const bytes = enc.encode(payload);
  utf8Bytes += bytes.length;
  const back = dec.decode(bytes);
  if (back.length !== payload.length) roundtripOk = 0;
  const res = enc.encodeInto(payload, scratch);
  if (res.written !== bytes.length) roundtripOk = 0;
}

// 3. structuredClone on rich cyclic object graphs (Map, Set, Date, RegExp, TypedArray, nested objects)
function makeRichGraph(seed) {
  const root = {
    id: seed,
    name: "graph_" + seed,
    when: new Date(1700000000000 + seed * 1000),
    pattern: /([a-z]+)-(\d+)/gi,
    nums: new Float64Array([1.5, -2.25, seed * 0.5, 42.125]),
    bytes: new Uint8Array([seed & 255, (seed * 3) & 255, 0xaa, 0x55]),
    tags: new Set(["alpha", "beta", "tag_" + (seed % 7)]),
    meta: new Map([
      ["k1", { nested: [1, 2, seed] }],
      ["k2", { flag: (seed & 1) === 0 }],
    ]),
  };
  root.self = root;
  root.meta.set("cycle", root);
  return root;
}

let cloneOk = 1;
let cloneSum = 0;
for (let i = 0; i < 600; i++) {
  const g = makeRichGraph(i);
  const c = structuredClone(g);
  if (c === g || c.self !== c || c.meta.get("cycle") !== c) cloneOk = 0;
  if (c.when.getTime() !== g.when.getTime() || c.pattern.source !== g.pattern.source) cloneOk = 0;
  c.nums[0] += 10;
  if (g.nums[0] !== 1.5) cloneOk = 0;
  cloneSum += c.id + c.tags.size + c.bytes[0] + c.meta.get("k1").nested[2];
}

const __t1 = performance.now();
console.log(
  "CHECK urlHash=" + urlHash + " utf8Bytes=" + utf8Bytes +
  " rtOk=" + roundtripOk + " cloneOk=" + cloneOk + " cloneSum=" + cloneSum
);
console.log("BENCH_TIME_MS=" + (__t1 - __t0).toFixed(3));
