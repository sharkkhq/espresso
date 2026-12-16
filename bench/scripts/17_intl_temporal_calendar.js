// 17_intl_temporal_calendar.js — ES2026 Temporal (PlainDate, ZonedDateTime, Duration) & ECMA-402 Intl
const __t0 = performance.now();

// 1. Temporal calendar & timezone scheduling across DST transitions
let tzChecksum = 0;
const zones = ["America/New_York", "Europe/London", "Asia/Tokyo", "UTC"];
let baseDate = Temporal.PlainDate.from("2026-01-15");

for (let i = 0; i < 600; i++) {
  const d = baseDate.add({ days: i, months: i % 3 });
  const dt = d.toPlainDateTime({ hour: (i * 5) % 24, minute: (i * 13) % 60, second: i % 60 });
  const zdt = dt.toZonedDateTime(zones[i % zones.length]);
  const shifted = zdt.add({ hours: 36, minutes: 45 });
  const diff = zdt.until(shifted, { largestUnit: "hours" });
  tzChecksum = (tzChecksum + shifted.year + shifted.month * 31 + shifted.day * 7 + diff.hours + diff.minutes) | 0;
}

// 2. Non-ISO calendar conversions (hebrew, islamic-civil, japanese, persian)
const calendars = ["iso8601", "japanese", "hebrew", "persian"];
let calHash = 0;
for (let i = 0; i < 200; i++) {
  const pd = Temporal.PlainDate.from("2026-03-01").add({ days: i * 17 });
  const calDate = pd.withCalendar(calendars[i % calendars.length]);
  calHash = (calHash + calDate.year * 13 + calDate.month * 7 + calDate.day) | 0;
}

// 3. Intl.NumberFormat, Intl.Collator, Intl.PluralRules, Intl.Segmenter
const nfEn = new Intl.NumberFormat("en-US", { minimumFractionDigits: 2, maximumFractionDigits: 2 });
const nfDe = new Intl.NumberFormat("de-DE", { minimumFractionDigits: 2, maximumFractionDigits: 2 });
const prEn = new Intl.PluralRules("en-US");
const coll = new Intl.Collator("en-US", { numeric: true, sensitivity: "base" });
const seg = new Intl.Segmenter("en-US", { granularity: "word" });

let numLen = 0;
let pluralOne = 0;
for (let i = 0; i < 1500; i++) {
  const v = i * 123.456 - 5000;
  numLen += nfEn.format(v).length + nfDe.format(v).length;
  if (prEn.select(i) === "one") pluralOne++;
}

const names = [];
for (let i = 0; i < 400; i++) {
  names.push("item-" + ((i * 73) % 400) + "-" + (i & 1 ? "Alpha" : "beta"));
}
names.sort(coll.compare);
const firstLast = names[0] + "|" + names[names.length - 1];

let wordCount = 0;
const sampleText = "Espresso runs ECMAScript 2026 with 100% Test262 conformance, Temporal, and Intl! ";
for (let r = 0; r < 120; r++) {
  for (const s of seg.segment(sampleText)) {
    if (s.isWordLike) wordCount++;
  }
}

const __t1 = performance.now();
console.log(
  "CHECK tz=" + tzChecksum + " cal=" + calHash +
  " numLen=" + numLen + " pluralOne=" + pluralOne +
  " sort=" + firstLast + " words=" + wordCount
);
console.log("BENCH_TIME_MS=" + (__t1 - __t0).toFixed(3));
