import Handlebars from "handlebars";

import { hashStr, report } from "./_helper.js";

Handlebars.registerHelper("upper", s => String(s).toUpperCase());
const tpl = Handlebars.compile(`
<div class="report">
  <h1>{{upper title}}</h1>
  {{#each sections}}
    <section id="s-{{@index}}">
      <h2>{{name}}</h2>
      <ul>
        {{#each rows}}
          <li class="{{#if active}}on{{else}}off{{/if}}">{{label}}: {{val}}</li>
        {{/each}}
      </ul>
    </section>
  {{/each}}
</div>
`);

const data = {
  title: "Espresso Ecosystem Report",
  sections: Array.from({length: 40}, (_, s) => ({
    name: `Section ${s}`,
    rows: Array.from({length: 25}, (_, r) => ({
      label: `row_${s}_${r} & <tag>`,
      val: s * 100 + r,
      active: ((s + r) & 1) === 0,
    })),
  })),
};

const t0 = performance.now();
let html = "";
for (let r = 0; r < 15; r++) html = tpl(data);
report("handlebars_tpl", `len=${html.length},hash=${hashStr(html)}`, t0);
