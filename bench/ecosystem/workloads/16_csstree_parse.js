import * as csstree from "css-tree";

import { hashStr, report } from "./_helper.js";

const css = Array.from({length: 120}, (_, i) => `
@media (min-width: ${400 + i * 4}px) {
  .card-${i} > header.title:hover::after, #item-${i}[data-state="active"] {
    display: grid;
    grid-template-columns: repeat(3, minmax(0, 1fr));
    background: linear-gradient(135deg, rgba(${i % 255}, 120, 240, 0.85), #1a2b3c);
    padding: ${i % 16}px ${8 + (i % 8)}px;
    transform: translate3d(0, -${i % 5}px, 0) scale(1.02);
  }
}
`).join("\n");

const t0 = performance.now();
let rules = 0, decls = 0, gen = "";
for (let r = 0; r < 4; r++) {
  const ast = csstree.parse(css);
  csstree.walk(ast, node => {
    if (node.type === "Rule") rules++;
    else if (node.type === "Declaration") decls++;
  });
  gen = csstree.generate(ast);
}
report("csstree_parse", `rules=${rules},decls=${decls},len=${gen.length},hash=${hashStr(gen)}`, t0);
