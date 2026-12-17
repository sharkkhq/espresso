import dayjs from "dayjs";
import utc from "dayjs/plugin/utc";
import customParseFormat from "dayjs/plugin/customParseFormat";
import relativeTime from "dayjs/plugin/relativeTime";

import { hashStr, report } from "./_helper.js";

dayjs.extend(utc);
dayjs.extend(customParseFormat);
dayjs.extend(relativeTime);

const t0 = performance.now();
const acc = [];
let d = dayjs.utc("2026-01-01T00:00:00Z");
for (let i = 0; i < 1500; i++) {
  d = d.add(i % 7, "day").add(i % 24, "hour").subtract(i % 60, "minute");
  const s = d.format("YYYY-MM-DD HH:mm:ss ddd");
  if (i % 50 === 0) acc.push(s + "|" + d.from(dayjs.utc("2026-06-15T12:00:00Z")));
}
const out = acc.join(";");
report("dayjs_dates", `n=${acc.length},hash=${hashStr(out)}`, t0);
