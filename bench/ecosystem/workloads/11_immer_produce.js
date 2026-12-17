import { produce, enablePatches, produceWithPatches, applyPatches } from "immer";

import { hashStr, report } from "./_helper.js";

enablePatches();
const base = {
  users: Array.from({length: 200}, (_, i) => ({
    id: i, name: `user_${i}`, score: i * 10, flags: { active: true, tier: i % 3 }
  })),
  stats: { total: 0, updates: 0 },
};

const t0 = performance.now();
let state = base;
let patchCount = 0;
const allPatches = [];
for (let step = 0; step < 80; step++) {
  const [next, patches] = produceWithPatches(state, draft => {
    const idx = (step * 17) % draft.users.length;
    draft.users[idx].score += step + 1;
    draft.users[idx].flags.tier = (draft.users[idx].flags.tier + 1) % 4;
    if (step % 5 === 0) draft.users[idx].flags.active = !draft.users[idx].flags.active;
    draft.stats.total += step + 1;
    draft.stats.updates++;
  });
  state = next;
  patchCount += patches.length;
  allPatches.push(...patches);
}
const replayed = applyPatches(base, allPatches);
const eq = JSON.stringify(state) === JSON.stringify(replayed);
const h = hashStr(JSON.stringify(state));
report("immer_produce", `eq=${eq},patches=${patchCount},total=${state.stats.total},hash=${h}`, t0);
