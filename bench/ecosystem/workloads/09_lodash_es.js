import { groupBy, sortBy, uniqBy, cloneDeep, merge, chunk, flattenDeep, keyBy, sumBy, orderBy } from "lodash-es";

import { hashStr, report } from "./_helper.js";

const records = Array.from({length: 2000}, (_, i) => ({
  id: i,
  dept: ["eng", "ops", "sec", "ml", "ui"][i % 5],
  score: ((i * 7919) % 1000) / 10,
  tags: [`t${i % 13}`, `g${i % 7}`],
  meta: { active: (i & 1) === 0, nested: { level: i % 4, v: [i, i + 1] } },
}));

const t0 = performance.now();
const grouped = groupBy(records, "dept");
const ordered = orderBy(records, ["dept", "score"], ["asc", "desc"]);
const uniq = uniqBy(ordered, r => `${r.dept}:${Math.floor(r.score / 50)}`);
const cloned = cloneDeep(uniq);
const merged = cloned.map((r, i) => merge(r, { meta: { patched: true, rank: i } }));
const chunks = chunk(merged, 7);
const flat = flattenDeep(chunks.map(c => c.map(x => x.meta.nested.v)));
const byId = keyBy(merged, "id");
const total = sumBy(merged, "score");
const summary = JSON.stringify({
  depts: Object.keys(grouped).sort().map(k => [k, grouped[k].length]),
  uniq: uniq.length,
  flatLen: flat.length,
  byIdKeys: Object.keys(byId).length,
  total: Math.round(total * 100),
});
report("lodash_es", hashStr(summary) + ":" + summary, t0);
