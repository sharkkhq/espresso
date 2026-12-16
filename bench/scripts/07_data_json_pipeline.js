// 07_data_json_pipeline.js — JSON.stringify/parse, reviver/replacer, deep object graphs & aggregation
const __t0 = performance.now();

function buildDataset(count) {
  const regions = ["us-east", "eu-west", "ap-northeast", "sa-east", "us-west"];
  const statuses = ["paid", "pending", "shipped", "refunded"];
  const items = ["espresso-shot", "matcha-latte", "croissant", "cold-brew", "cortado", "scone"];
  const records = [];
  for (let i = 0; i < count; i++) {
    const nLines = (i % 4) + 1;
    const lines = [];
    for (let j = 0; j < nLines; j++) {
      lines.push({
        sku: items[(i + j * 3) % items.length],
        qty: ((i + j) % 5) + 1,
        unitCents: 250 + ((i * 37 + j * 91) % 1200),
        notes: j === 0 ? `Order #${i} — "quoted"\nline\t${j} café` : null,
      });
    }
    records.push({
      id: "ord_" + String(100000 + i),
      userId: i % 180,
      region: regions[i % regions.length],
      status: statuses[(i * 7) % statuses.length],
      priority: (i % 10) === 0,
      createdAt: 1700000000000 + i * 60000,
      tags: ["v2", regions[i % regions.length], (i & 1) ? "mobile" : "web"],
      lines,
      meta: { score: (i * 1.375) % 100, retries: i % 3 },
    });
  }
  return { version: 3, generated: "2026-12-16T00:00:00.000Z", records };
}

const dataset = buildDataset(650);

// 1. Plain round-trips
let jsonLen = 0;
let parsed = null;
for (let r = 0; r < 12; r++) {
  const s = JSON.stringify(dataset);
  jsonLen = s.length;
  parsed = JSON.parse(s);
}

// 2. Replacer + Reviver round-trips
let reviverSum = 0;
for (let r = 0; r < 6; r++) {
  const s = JSON.stringify(parsed, (k, v) => {
    if (k === "retries" && v === 0) return undefined;
    if (k === "unitCents") return v + 5;
    return v;
  });
  const back = JSON.parse(s, (k, v) => {
    if (k === "unitCents") {
      reviverSum += v;
      return v - 5;
    }
    return v;
  });
  parsed = back;
}

// 3. Functional aggregation pipeline
const byRegion = Object.create(null);
const totals = parsed.records
  .filter(o => o.status !== "refunded")
  .map(o => {
    const subtotal = o.lines.reduce((acc, l) => acc + l.qty * l.unitCents, 0);
    return { region: o.region, subtotal, priority: o.priority };
  });

for (const t of totals) {
  byRegion[t.region] = (byRegion[t.region] || 0) + t.subtotal + (t.priority ? 500 : 0);
}

const summary = Object.keys(byRegion)
  .sort()
  .map(k => k + ":" + byRegion[k])
  .join(",");

const __t1 = performance.now();
console.log("CHECK jsonLen=" + jsonLen + " revSum=" + reviverSum + " regions=" + summary);
console.log("BENCH_TIME_MS=" + (__t1 - __t0).toFixed(3));
