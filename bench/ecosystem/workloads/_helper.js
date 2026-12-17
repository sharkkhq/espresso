export function hashStr(s) {
  let h = 2166136261 >>> 0;
  for (let i = 0; i < s.length; i++) {
    h ^= s.charCodeAt(i);
    h = Math.imul(h, 16777619) >>> 0;
  }
  return h.toString(16).padStart(8, "0");
}

export function report(name, digest, t0) {
  const dt = performance.now() - t0;
  console.log("ECO_RESULT " + name + " " + digest);
  console.log("ECO_MS " + dt.toFixed(3));
}
