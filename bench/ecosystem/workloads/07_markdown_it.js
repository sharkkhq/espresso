import MarkdownIt from "markdown-it";

import { hashStr, report } from "./_helper.js";

const md = new MarkdownIt({ html: true, linkify: true, typographer: true });
const doc = Array.from({length: 80}, (_, i) => `
## Chapter ${i} -- "Typographer" & 'Quotes'...

Visit https://example.com/item/${i} or contact dev${i}@example.org.

1. First **bold** item with *italics* and \`code_${i}\`
2. Second item with [reference](https://example.com/${i} "Title ${i}")

> Nested > blockquote for chapter ${i}

\`\`\`ts
const x: number = ${i} + 42;
\`\`\`
`).join("\n");

const t0 = performance.now();
let html = "";
for (let r = 0; r < 5; r++) html = md.render(doc);
report("markdown_it", `len=${html.length},hash=${hashStr(html)}`, t0);
