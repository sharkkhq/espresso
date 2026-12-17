import * as acorn from "acorn";

import { hashStr, report } from "./_helper.js";

const sample = Array.from({length: 80}, (_, i) => `
export class Service_${i} extends Base {
  #state = { count: ${i}, items: [1, 2, 3] };
  static version = "1.0.${i}";
  async compute(x, y = ${i}) {
    const { a, b = 10, ...rest } = x ?? {};
    for (const item of this.#state.items) {
      if ((item & 1) === 0) this.#state.count += item * y;
    }
    return { sum: a + b + this.#state.count, tag: \`svc-\${y}-\${Object.keys(rest).length}\` };
  }
}
`).join("\n");

const t0 = performance.now();
let nodes = 0, bodyLen = 0;
for (let r = 0; r < 5; r++) {
  const ast = acorn.parse(sample, { ecmaVersion: 2024, sourceType: "module", locations: true });
  bodyLen += ast.body.length;
  // Walk AST
  const stack = [ast];
  while (stack.length) {
    const n = stack.pop();
    if (!n || typeof n !== "object") continue;
    if (n.type) nodes++;
    for (const k of Object.keys(n)) {
      if (k === "loc" || k === "start" || k === "end") continue;
      const v = n[k];
      if (Array.isArray(v)) { for (let i = 0; i < v.length; i++) stack.push(v[i]); }
      else if (v && typeof v === "object") stack.push(v);
    }
  }
}
report("acorn_parse", `body=${bodyLen},nodes=${nodes}`, t0);
