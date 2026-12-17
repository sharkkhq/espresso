import { gzipSync, gunzipSync, deflateSync, inflateSync } from "fflate";

import { hashStr, report } from "./_helper.js";

const text = Array.from({length: 500}, (_, i) =>
  `{"id":${i},"name":"record_${i}","tags":["alpha","beta","gamma_${i % 17}"],"val":${(i * 12345) % 99991}}\n`
).join("");
const raw = new TextEncoder().encode(text);

const t0 = performance.now();
let compLen = 0, ok = true;
for (let r = 0; r < 5; r++) {
  const gz = gzipSync(raw, { level: 6, mtime: 0 });
  compLen = gz.length;
  const out = gunzipSync(gz);
  if (out.length !== raw.length) ok = false;
  for (let i = 0; i < raw.length; i += 97) if (out[i] !== raw[i]) ok = false;
  const df = deflateSync(raw, { level: 6 });
  const inf = inflateSync(df);
  if (inf.length !== raw.length) ok = false;
}
report("fflate_gzip", `raw=${raw.length},gz=${compLen},ok=${ok}`, t0);
