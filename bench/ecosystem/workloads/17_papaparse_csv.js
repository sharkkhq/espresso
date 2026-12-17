import Papa from "papaparse";

import { hashStr, report } from "./_helper.js";

const rows = ["id,name,city,amount,note"];
for (let i = 0; i < 3000; i++) {
  rows.push(`${i},"User, \x22\x22#${i}\x22\x22",City_${i % 25},${(i * 19.75).toFixed(2)},"Line ${i} with, comma"`);
}
const csv = rows.join("\n");

const t0 = performance.now();
let parsedCount = 0, unparsed = "";
for (let r = 0; r < 3; r++) {
  const res = Papa.parse(csv, { header: true, dynamicTyping: true });
  parsedCount += res.data.length;
  unparsed = Papa.unparse(res.data);
}
report("papaparse_csv", `rows=${parsedCount},len=${unparsed.length},hash=${hashStr(unparsed)}`, t0);
