import { z } from "zod";

import { hashStr, report } from "./_helper.js";

const UserSchema = z.object({
  id: z.number().int().positive(),
  email: z.string().email(),
  name: z.string().min(2).max(60),
  role: z.enum(["admin", "editor", "viewer"]),
  tags: z.array(z.string().min(1)).max(10),
  profile: z.object({
    age: z.number().int().min(13).max(120),
    active: z.boolean(),
    score: z.number().finite(),
  }),
});

const payload = Array.from({length: 800}, (_, i) => ({
  id: i % 10 === 0 ? -1 : i + 1,
  email: i % 15 === 0 ? "not-an-email" : `user${i}@example.com`,
  name: i % 20 === 0 ? "x" : `User Number ${i}`,
  role: ["admin", "editor", "viewer", "bad"][i % 4],
  tags: ["js", `group-${i % 9}`],
  profile: { age: 18 + (i % 60), active: (i & 1) === 0, score: i * 1.5 },
}));

const t0 = performance.now();
let ok = 0, fail = 0, issues = 0;
for (let r = 0; r < 3; r++) {
  for (let i = 0; i < payload.length; i++) {
    const res = UserSchema.safeParse(payload[i]);
    if (res.success) ok++;
    else { fail++; issues += res.error.issues.length; }
  }
}
report("zod_validate", `ok=${ok},fail=${fail},issues=${issues}`, t0);
