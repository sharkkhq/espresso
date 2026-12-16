// 11_regex_log_analyzer.js — RegExp Stress (named captures, lookbehind, Unicode /u, /d indices, matchAll)
const __t0 = performance.now();

const methods = ["GET", "POST", "PUT", "DELETE", "PATCH"];
const paths = [
  "/api/v2/users/42?expand=roles&active=true",
  "/api/v2/orders/98765/items",
  "/static/assets/app.8f9a1c.js",
  "/auth/token/refresh?scope=read",
  "/search?q=espresso&page=3&sort=desc",
];
const statuses = [200, 201, 204, 304, 400, 401, 404, 500, 503];
const agents = ["Mozilla/5.0 (Linux; x86_64)", "curl/8.11.0", "EspressoBot/1.0", "MobileSafari/18.2"];

const logs = [];
for (let i = 0; i < 3000; i++) {
  const ip = `10.${(i >> 8) & 255}.${(i >> 4) & 255}.${(i & 255) || 1}`;
  const m = methods[i % methods.length];
  const p = paths[(i * 3) % paths.length];
  const st = statuses[(i * 7) % statuses.length];
  const bytes = 128 + ((i * 997) % 65536);
  const ms = ((i * 13) % 450) + (i % 10) * 0.1;
  const ua = agents[i % agents.length];
  logs.push(`${ip} - user${i % 90} [2026-12-16T12:${String(i % 60).padStart(2, "0")}:00Z] "${m} ${p} HTTP/2" ${st} ${bytes} ${ms.toFixed(1)}ms "${ua}"`);
}

// 1. Named capture groups + /d indices
const logRe = /^(?<ip>\d{1,3}(?:\.\d{1,3}){3}) - (?<user>[a-z0-9]+) \[(?<ts>[^\]]+)\] "(?<method>[A-Z]+) (?<path>[^ ]+) HTTP\/\d(?:\.\d)?" (?<status>\d{3}) (?<bytes>\d+) (?<lat>\d+\.\d)ms "(?<ua>[^"]+)"$/d;

let okCount = 0;
let errCount = 0;
let totalBytes = 0;
let indicesSum = 0;
const methodCounts = Object.create(null);

for (let i = 0; i < logs.length; i++) {
  const m = logRe.exec(logs[i]);
  if (m) {
    const g = m.groups;
    const code = Number(g.status);
    if (code >= 500) errCount++;
    else okCount++;
    totalBytes += Number(g.bytes);
    methodCounts[g.method] = (methodCounts[g.method] || 0) + 1;
    indicesSum += m.indices.groups.path[1] - m.indices.groups.path[0];
  }
}

// 2. Lookbehind + lookahead + matchAll on query strings & key=val pairs
const corpus = logs.slice(0, 600).join("\n");
const kvRe = /(?<=[?&])(?<k>[a-z]+)=(?<v>[a-z0-9]+)(?=[& "])/g;
let kvCount = 0;
let kvLen = 0;
for (const m of corpus.matchAll(kvRe)) {
  kvCount++;
  kvLen += m.groups.k.length + m.groups.v.length;
}

// 3. Unicode property escapes /u + backreferences + replace callback
const text = "Hello 世界 123 foo foo bar baz baz Café Ωmega αβγ 456 789 ".repeat(80);
const dupWordRe = /\b(\p{L}+)\s+\1\b/gu;
let dupHits = 0;
const deduped = text.replace(dupWordRe, (_, w) => {
  dupHits++;
  return w.toUpperCase();
});

// 4. Semver validation with lookahead
const semverRe = /^(?<maj>0|[1-9]\d*)\.(?<min>0|[1-9]\d*)\.(?<pat>0|[1-9]\d*)(?:-(?<pre>[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?(?:\+(?<build>[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?$/;
const versions = ["1.0.0", "2.14.3-alpha.1+build.42", "0.0.1-rc.2", "01.2.3", "1.2", "10.20.30+sha.abc", "3.4.5-beta"];
let validSemver = 0;
for (let r = 0; r < 500; r++) {
  for (let i = 0; i < versions.length; i++) {
    if (semverRe.test(versions[i])) validSemver++;
  }
}

const __t1 = performance.now();
console.log(
  "CHECK ok=" + okCount + " err=" + errCount + " bytes=" + totalBytes +
  " idxSum=" + indicesSum + " kv=" + kvCount + "/" + kvLen +
  " dup=" + dupHits + " dedupLen=" + deduped.length + " semver=" + validSemver
);
console.log("BENCH_TIME_MS=" + (__t1 - __t0).toFixed(3));
