import { minify } from "terser";

import { hashStr, report } from "./_helper.js";

const src = Array.from({length: 40}, (_, i) => `
function computeValue_${i}(inputArray, multiplier, offset) {
  const unusedLocalVariable = 12345;
  let accumulator = 0;
  for (let index = 0; index < inputArray.length; index++) {
    const currentItem = inputArray[index];
    if (currentItem > 0) {
      accumulator += currentItem * multiplier + offset;
    } else if (false) {
      console.log("dead branch", unusedLocalVariable);
    }
  }
  return accumulator + (10 + 20 * 3);
}
export { computeValue_${i} };
`).join("\n");

(async () => {
  const t0 = performance.now();
  const res = await minify(src, { module: true, compress: true, mangle: true });
  report("terser_minify", `len=${res.code.length},hash=${hashStr(res.code)}`, t0);
})();
