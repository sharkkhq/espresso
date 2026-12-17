import { h } from "preact";
import { renderToString } from "preact-render-to-string";

import { hashStr, report } from "./_helper.js";

function Badge({ text, kind }) {
  return h("span", { class: `badge badge-${kind}` }, text);
}
function Card({ item }) {
  return h("article", { class: "card", "data-id": item.id },
    h("header", null, h("h3", null, item.title), h(Badge, { text: item.tag, kind: item.kind })),
    h("p", null, item.body),
    h("ul", null, item.metrics.map((m, idx) => h("li", { key: idx }, `${m.k}: ${m.v}`))),
  );
}
function Page({ items }) {
  return h("main", { id: "app" },
    h("h1", null, `Dashboard (${items.length})`),
    h("div", { class: "grid" }, items.map(it => h(Card, { key: it.id, item: it }))),
  );
}

const items = Array.from({length: 250}, (_, i) => ({
  id: i,
  title: `Node <${i}> & "Host"`,
  tag: ["ok", "warn", "hot"][i % 3],
  kind: i % 3,
  body: `Telemetry packet #${i} with score ${(i * 3.14159).toFixed(2)}`,
  metrics: [{ k: "cpu", v: i % 100 }, { k: "mem", v: (i * 17) % 1024 }, { k: "io", v: i * 3 }],
}));

const t0 = performance.now();
let html = "";
for (let r = 0; r < 10; r++) html = renderToString(h(Page, { items }));
report("preact_ssr", `len=${html.length},hash=${hashStr(html)}`, t0);
