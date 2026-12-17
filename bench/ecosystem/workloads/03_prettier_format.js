import * as prettier from "prettier/standalone";
import babelPlugin from "prettier/plugins/babel";
import estreePlugin from "prettier/plugins/estree";

import { hashStr, report } from "./_helper.js";

const messy = Array.from({length: 30}, (_, i) => `
function   calc_${i}(a,b,c={x:1,y:[1,2,3,4,5,6,7,8,9,10]}){const res=a+b>10?{alpha:a*2,beta:b*3,gamma:c.y.filter(v=>v%2===0).map(v=>v*v)}:{alpha:0,beta:1,gamma:[]};return Object.entries(res).map(([k,v])=>k+"="+JSON.stringify(v)).join(";");}
`).join("\n");

(async () => {
  const t0 = performance.now();
  const out = await prettier.format(messy, {
    parser: "babel",
    plugins: [babelPlugin, estreePlugin],
    semi: true,
    singleQuote: true,
    printWidth: 80,
  });
  report("prettier_format", `len=${out.length},hash=${hashStr(out)}`, t0);
})();
