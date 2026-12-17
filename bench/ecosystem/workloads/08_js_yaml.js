import * as yaml from "js-yaml";

import { hashStr, report } from "./_helper.js";

const doc = "services:\n" + Array.from({length: 120}, (_, i) => `
  svc_${i}:
    image: registry.example.com/app/svc-${i}:1.2.${i}
    replicas: ${(i % 5) + 1}
    enabled: ${i % 2 === 0}
    ratio: ${(i * 0.125).toFixed(3)}
    env:
      NODE_ENV: production
      PORT: ${8000 + i}
      FEATURE_FLAGS: "a,b,c_${i}"
    ports:
      - "${8000 + i}:8080"
      - "${9000 + i}:9090"
    healthcheck:
      path: /healthz/${i}
      interval: 15s
`).join("");

const t0 = performance.now();
let dumped = "";
let count = 0;
for (let r = 0; r < 5; r++) {
  const obj = yaml.load(doc);
  count += Object.keys(obj.services).length;
  dumped = yaml.dump(obj, { sortKeys: true });
}
report("js_yaml", `count=${count},len=${dumped.length},hash=${hashStr(dumped)}`, t0);
