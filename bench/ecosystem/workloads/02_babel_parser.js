import { parse } from "@babel/parser";

import { hashStr, report } from "./_helper.js";

const tsx = Array.from({length: 60}, (_, i) => `
interface Props_${i}<T extends Record<string, unknown>> {
  id: number;
  data: T;
  onSelect?: (item: T) => Promise<void>;
}
export function Component_${i}<T extends { name: string }>({ id, data, onSelect }: Props_${i}<T>) {
  const label = \`Item #\${id}: \${data.name}\`;
  return <section className="card" data-id={id}><h2>{label}</h2><button onClick={() => onSelect?.(data)}>Go</button></section>;
}
`).join("\n");

const t0 = performance.now();
let stmts = 0, tokens = 0;
for (let r = 0; r < 4; r++) {
  const ast = parse(tsx, { sourceType: "module", plugins: ["typescript", "jsx", "decorators"], tokens: true });
  stmts += ast.program.body.length;
  tokens += ast.tokens.length;
}
report("babel_parser", `stmts=${stmts},tokens=${tokens}`, t0);
