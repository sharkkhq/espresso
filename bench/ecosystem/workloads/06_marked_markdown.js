import { marked } from "marked";

import { hashStr, report } from "./_helper.js";

const md = Array.from({length: 80}, (_, i) => `
# Section ${i}: Real-World **Markdown** *Rendering*

Here is a paragraph with \`inline code\`, a [link](https://example.com/${i}), ~~strikethrough~~, and **nested _emphasis_**.

- Bullet item ${i}.1 with \`const x = ${i} * 2;\`
- Bullet item ${i}.2 with https://example.org/auto/${i}
  - Sub-item A
  - Sub-item B

| Key | Value | Ratio |
| --- | ---: | :---: |
| alpha_${i} | ${i * 10} | 0.50 |
| beta_${i} | ${i * 25} | 0.75 |

> Blockquote line 1 for section ${i}
> Blockquote line 2

\`\`\`js
function f_${i}(n) { return n <= 1 ? n : f_${i}(n - 1) + f_${i}(n - 2); }
\`\`\`
`).join("\n");

const t0 = performance.now();
let html = "";
for (let r = 0; r < 5; r++) html = marked.parse(md);
report("marked_markdown", `len=${html.length},hash=${hashStr(html)}`, t0);
