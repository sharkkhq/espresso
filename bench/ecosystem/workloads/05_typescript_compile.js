import ts from "ts5";

import { hashStr, report } from "./_helper.js";

const tsCode = Array.from({length: 60}, (_, i) => `
export enum Status_${i} { Pending = "PENDING", Active = "ACTIVE", Done = "DONE" }
export interface Record_${i}<T> { id: number; status: Status_${i}; payload: T; tags?: readonly string[]; }
export class Repo_${i}<T extends { id: number }> {
  private items = new Map<number, Record_${i}<T>>();
  add(payload: T, status: Status_${i} = Status_${i}.Active): Record_${i}<T> {
    const rec: Record_${i}<T> = { id: payload.id, status, payload, tags: ["v1", "t${i}"] };
    this.items.set(payload.id, rec);
    return rec;
  }
  list(filter?: Status_${i}): Record_${i}<T>[] {
    return [...this.items.values()].filter(r => !filter || r.status === filter);
  }
}
`).join("\n");

const t0 = performance.now();
const out = ts.transpileModule(tsCode, {
  compilerOptions: {
    module: ts.ModuleKind.ESNext,
    target: ts.ScriptTarget.ES2022,
    strict: true,
    sourceMap: true,
  },
});
report("typescript_compile", `js=${out.outputText.length},map=${out.sourceMapText.length},hash=${hashStr(out.outputText)}`, t0);
