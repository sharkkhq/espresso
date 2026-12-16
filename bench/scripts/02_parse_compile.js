// 02_parse_compile.js — Lexer, Parser, Scope Analyzer & Bytecode Compiler Stress
// Dynamically synthesizes realistic modern ES modules/classes/functions and compiles+executes them.
const __t0 = performance.now();

function buildSource(seed, fnCount) {
  const parts = [];
  parts.push(`"use strict";\n`);
  parts.push(`const STATE_${seed} = { acc: ${seed}, log: [] };\n`);
  parts.push(`class Record_${seed} {\n`);
  parts.push(`  #secret;\n`);
  parts.push(`  constructor(id, label, tags = ["a", "b"]) {\n`);
  parts.push(`    this.id = id;\n`);
  parts.push(`    this.label = \`rec-\${label}-\${id}\`;\n`);
  parts.push(`    this.tags = [...tags, "s${seed}"];\n`);
  parts.push(`    this.#secret = (id * 31 + ${seed}) ^ 0x5a5a;\n`);
  parts.push(`  }\n`);
  parts.push(`  digest(mult = 3) {\n`);
  parts.push(`    const { id, label, tags } = this;\n`);
  parts.push(`    return ((this.#secret * mult) ^ (label.length * 17) ^ tags.length) >>> 0;\n`);
  parts.push(`  }\n`);
  parts.push(`}\n`);

  for (let i = 0; i < fnCount; i++) {
    const k = (seed * 131 + i * 17) & 0xff;
    parts.push(
      `function compute_${seed}_${i}(a = ${i + 1}, b = ${k}, ...rest) {\n` +
      `  let s = (a * 3 + b) | 0;\n` +
      `  const arr = [a, b, ...rest, s & 15];\n` +
      `  for (const v of arr) { s = ((s * 33) ^ (v ?? 0)) | 0; }\n` +
      `  const obj = { s, tag: \`t_${i}_\${s & 7}\`, nested: { ok: (s & 1) === 0 } };\n` +
      `  const flag = obj?.nested?.ok ? 1 : 2;\n` +
      `  const re = /^[a-z]+_\\d+_[0-7]$/;\n` +
      `  return (s + flag + (re.test(obj.tag) ? 10 : 0)) | 0;\n` +
      `}\n`
    );
  }

  parts.push(`let total = 0;\n`);
  parts.push(`for (let i = 0; i < ${fnCount}; i++) {\n`);
  parts.push(`  const r = new Record_${seed}(i, "x" + (i & 7));\n`);
  parts.push(`  total = (total + r.digest((i % 5) + 1)) | 0;\n`);
  parts.push(`}\n`);
  for (let i = 0; i < fnCount; i += 4) {
    parts.push(`total = (total + compute_${seed}_${i}(${i + 3}, ${(i * 7) & 63}, 1, 2)) | 0;\n`);
  }
  parts.push(`return total >>> 0;\n`);
  return parts.join("");
}

let checksum = 2166136261 >>> 0;
let totalBytes = 0;
for (let batch = 0; batch < 24; batch++) {
  const src = buildSource(batch, 40);
  totalBytes += src.length;
  const fn = new Function(src);
  const res = fn();
  checksum = Math.imul(checksum ^ res, 16777619) >>> 0;
}

// Also exercise direct eval with closures & destructuring
let evalSum = 0;
for (let i = 0; i < 60; i++) {
  const code = `((x, y = ${i}) => { const [a, b] = [x + y, x * 2 - y]; return (a ^ (b << 1)) | 0; })(${i + 7})`;
  evalSum = (evalSum + eval(code)) | 0;
}

const __t1 = performance.now();
console.log("CHECK bytes=" + totalBytes + " checksum=" + checksum + " evalSum=" + evalSum);
console.log("BENCH_TIME_MS=" + (__t1 - __t0).toFixed(3));
