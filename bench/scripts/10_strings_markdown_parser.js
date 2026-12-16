// 10_strings_markdown_parser.js — Real-world Markdown-to-HTML compiler (string scanning, slicing, escaping)
const __t0 = performance.now();

function escapeHtml(s) {
  let out = "";
  let last = 0;
  for (let i = 0; i < s.length; i++) {
    const c = s.charCodeAt(i);
    let rep = null;
    if (c === 38) rep = "&amp;";
    else if (c === 60) rep = "&lt;";
    else if (c === 62) rep = "&gt;";
    else if (c === 34) rep = "&quot;";
    if (rep !== null) {
      if (i > last) out += s.slice(last, i);
      out += rep;
      last = i + 1;
    }
  }
  return last === 0 ? s : out + s.slice(last);
}

function renderInline(src) {
  let out = "";
  let i = 0;
  const n = src.length;
  while (i < n) {
    const ch = src[i];
    if (ch === "`") {
      const end = src.indexOf("`", i + 1);
      if (end !== -1) {
        out += "<code>" + escapeHtml(src.slice(i + 1, end)) + "</code>";
        i = end + 1;
        continue;
      }
    } else if (ch === "*" && src[i + 1] === "*") {
      const end = src.indexOf("**", i + 2);
      if (end !== -1) {
        out += "<strong>" + renderInline(src.slice(i + 2, end)) + "</strong>";
        i = end + 2;
        continue;
      }
    } else if (ch === "*" || ch === "_") {
      const end = src.indexOf(ch, i + 1);
      if (end !== -1 && end > i + 1) {
        out += "<em>" + renderInline(src.slice(i + 1, end)) + "</em>";
        i = end + 1;
        continue;
      }
    } else if (ch === "[") {
      const closeBr = src.indexOf("]", i + 1);
      if (closeBr !== -1 && src[closeBr + 1] === "(") {
        const closePar = src.indexOf(")", closeBr + 2);
        if (closePar !== -1) {
          const text = renderInline(src.slice(i + 1, closeBr));
          const href = escapeHtml(src.slice(closeBr + 2, closePar));
          out += `<a href="${href}">${text}</a>`;
          i = closePar + 1;
          continue;
        }
      }
    }
    // Emit plain char escaped
    if (ch === "&") out += "&amp;";
    else if (ch === "<") out += "&lt;";
    else if (ch === ">") out += "&gt;";
    else if (ch === '"') out += "&quot;";
    else out += ch;
    i++;
  }
  return out;
}

function markdownToHtml(md) {
  const lines = md.split("\n");
  const out = [];
  let inCode = false;
  let codeLang = "";
  let codeBuf = [];
  let inList = false;

  const closeList = () => {
    if (inList) { out.push("</ul>"); inList = false; }
  };

  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    if (line.startsWith("```")) {
      closeList();
      if (!inCode) {
        inCode = true;
        codeLang = line.slice(3).trim();
        codeBuf = [];
      } else {
        const cls = codeLang ? ` class="lang-${escapeHtml(codeLang)}"` : "";
        out.push(`<pre><code${cls}>${escapeHtml(codeBuf.join("\n"))}</code></pre>`);
        inCode = false;
      }
      continue;
    }
    if (inCode) {
      codeBuf.push(line);
      continue;
    }
    const trimmed = line.trim();
    if (trimmed.length === 0) {
      closeList();
      continue;
    }
    if (trimmed.startsWith("#")) {
      closeList();
      let lvl = 0;
      while (lvl < 6 && trimmed[lvl] === "#") lvl++;
      if (trimmed[lvl] === " ") {
        out.push(`<h${lvl}>${renderInline(trimmed.slice(lvl + 1))}</h${lvl}>`);
        continue;
      }
    }
    if (trimmed.startsWith("> ")) {
      closeList();
      out.push(`<blockquote><p>${renderInline(trimmed.slice(2))}</p></blockquote>`);
      continue;
    }
    if (trimmed.startsWith("- ") || trimmed.startsWith("* ")) {
      if (!inList) { out.push("<ul>"); inList = true; }
      out.push(`<li>${renderInline(trimmed.slice(2))}</li>`);
      continue;
    }
    if (trimmed.startsWith("|") && trimmed.endsWith("|")) {
      closeList();
      const cells = trimmed.slice(1, -1).split("|").map(c => `<td>${renderInline(c.trim())}</td>`);
      out.push(`<tr>${cells.join("")}</tr>`);
      continue;
    }
    closeList();
    out.push(`<p>${renderInline(trimmed)}</p>`);
  }
  closeList();
  return out.join("\n");
}

// Build a large synthetic multi-section document (~120 KB)
const sectionTemplate = (idx) => `
# Section ${idx}: Engine Architecture & Performance

This document explores **bold _nested_ emphasis**, \`inline_code_${idx}()\`, and [documentation links](https://example.com/docs/${idx}?a=1&b=2).
Special characters like 1 < 2 && 3 > 0 & "quotes" must be escaped cleanly — café 🚀.

> Note ${idx}: Deterministic output verifies exact Unicode & string parity across runtimes.

- Item A for section ${idx} with \`O(n log n)\` complexity
- Item B with **strong** & *italic* formatting and [ref ${idx}](https://spec.tc39.es/#sec-${idx})
- Item C checking Unicode: 日本語テスト, Ελληνικά, and emojis 🎯

| Metric | Value | Notes |
| Latency | ${(idx * 1.25).toFixed(2)}ms | **target** < 10ms |
| Memory | ${idx * 64}KiB | \`rss\` bound |

\`\`\`js
function demo_${idx}(x) {
  return x < 10 ? x * 2 : x + ${idx};
}
\`\`\`
`;

const sections = [];
for (let i = 0; i < 160; i++) sections.push(sectionTemplate(i));
const bigDoc = sections.join("\n");

let htmlLen = 0;
let hash = 2166136261 >>> 0;
for (let rep = 0; rep < 4; rep++) {
  const html = markdownToHtml(bigDoc);
  htmlLen = html.length;
  for (let i = 0; i < html.length; i += 7) {
    hash = Math.imul(hash ^ html.charCodeAt(i), 16777619) >>> 0;
  }
}

const __t1 = performance.now();
console.log("CHECK inLen=" + bigDoc.length + " outLen=" + htmlLen + " fnv=" + hash);
console.log("BENCH_TIME_MS=" + (__t1 - __t0).toFixed(3));
