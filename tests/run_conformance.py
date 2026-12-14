#!/usr/bin/env python3
"""Espresso ECMAScript Conformance & V8 Differential Test Suite (ES1 -> ES2025).
Runs every test case on Espresso (x86_64 and/or qemu-aarch64) AND differential-checks
exact stdout parity against Node.js (V8)!
"""

import argparse
import os
import subprocess
import sys

TESTS = [
    # ---- ES1 (1997): Primitives, Coercion, Control Flow, Functions, Prototypes ----
    ("es1_arith_and_coercion", r"""
console.log(1 + 2 * 3, (1 + 2) * 3, 10 / 4, 10 % 3, -0 === 0, 1 / -0);
console.log("a" + 1 + 2, 1 + 2 + "a", "5" - 2, "5" * "3", +true, +false, +null, +undefined);
console.log(typeof undefined, typeof null, typeof true, typeof 42, typeof "hi", typeof {}, typeof function(){});
console.log(isNaN(NaN), isNaN("abc"), isNaN("123"), isFinite(42), isFinite(Infinity), isFinite(NaN));
console.log(parseInt("0x2a"), parseInt("  -42px", 10), parseInt("1010", 2), parseFloat("  3.14xyz"));
"""),
    ("es1_var_hoisting_and_scopes", r"""
function f() {
  var a = x;
  var x = 10;
  function inner(n) { return n + x; }
  return [a, inner(5)];
}
console.log(f().join(","));
var sum = 0;
for (var i = 1; i <= 10; i++) sum += i;
console.log(sum, i);
"""),
    ("es1_prototypes_and_new", r"""
function Point(x, y) { this.x = x; this.y = y; }
Point.prototype.norm2 = function() { return this.x * this.x + this.y * this.y; };
var p = new Point(3, 4);
console.log(p.x, p.y, p.norm2(), p instanceof Point, p instanceof Object);
"""),
    ("es1_with_and_eval", r"""
var obj = { a: 7, b: 35 };
var r = 0;
with (obj) { r = a + b; }
console.log(r, eval("6 * 7"));
function directEval(k) {
  var local = 100;
  return eval("local + k");
}
console.log(directEval(23));
"""),
    ("es1_bitwise_and_shifts", r"""
console.log(5 & 3, 5 | 2, 5 ^ 3, ~5, 1 << 31, (-1) >> 1, (-1) >>> 1, (-8) >>> 2);
"""),

    # ---- ES3 (1999): try/catch/finally, switch, RegExp, call/apply, Error, URI ----
    ("es3_try_catch_finally", r"""
var log = [];
function testFinally() {
  try {
    log.push("try");
    return 1;
  } finally {
    log.push("finally");
  }
}
function testOverride() {
  try {
    throw new TypeError("boom");
  } catch (e) {
    log.push(e.name + ":" + e.message);
    return 2;
  } finally {
    log.push("fin2");
  }
}
console.log(testFinally(), testOverride(), log.join("|"));
"""),
    ("es3_switch_do_while_labels", r"""
var out = [];
for (var x = 0; x < 4; x++) {
  switch (x) {
    case 0: out.push("z"); break;
    case 1:
    case 2: out.push("m" + x); break;
    default: out.push("d");
  }
}
var n = 0;
do { n++; } while (n < 3);
var hit = "";
outer: for (var i = 0; i < 3; i++) {
  for (var j = 0; j < 3; j++) {
    if (i === 1 && j === 1) break outer;
    hit += i + "" + j + ";";
  }
}
console.log(out.join(","), n, hit);
"""),
    ("es3_equality_and_in", r"""
console.log(null == undefined, null === undefined, 0 == false, 0 === false, "" == 0, "0" == false, NaN == NaN, NaN !== NaN);
var o = { a: 1 };
console.log("a" in o, "toString" in o, "missing" in o, delete o.a, "a" in o);
"""),
    ("es3_call_apply_arguments", r"""
function add(a, b) {
  return this.base + a + b + arguments.length;
}
console.log(add.call({ base: 10 }, 2, 3), add.apply({ base: 100 }, [20, 30]));
"""),
    ("es3_uri_and_regexp", r"""
var u = encodeURIComponent("a b/c?d=1&e=é");
console.log(u, decodeURIComponent(u));
var re = /([a-z]+)-(\d+)/gi;
var m1 = re.exec("foo-12 bar-34");
var m2 = re.exec("foo-12 bar-34");
console.log(m1[0], m1[1], m1[2], m1.index, m2[0], m2[1], m2[2], m2.index, re.test("none"));
"""),

    # ---- ES5 / ES5.1 (2009/2011): strict, descriptors, accessors, Array HOFs, bind, JSON ----
    ("es5_strict_and_descriptors", r"""
"use strict";
var o = {};
Object.defineProperty(o, "x", { value: 42, writable: false, enumerable: true, configurable: false });
var threw = false;
try { o.x = 99; } catch (e) { threw = e instanceof TypeError; }
console.log(o.x, threw, Object.getOwnPropertyDescriptor(o, "x").writable);
var g = {
  _v: 10,
  get v() { return this._v * 2; },
  set v(n) { this._v = n + 1; }
};
g.v = 20;
console.log(g.v, g._v);
"""),
    ("es5_object_methods_and_freeze", r"""
var base = { a: 1 };
var child = Object.create(base);
child.b = 2;
console.log(child.a, child.b, Object.keys(child).join(","), Object.getPrototypeOf(child) === base);
var f = Object.freeze({ k: 5 });
console.log(Object.isFrozen(f), Object.isSealed(f), Object.isExtensible(f));
"""),
    ("es5_array_hofs_and_bind", r"""
var arr = [1, 2, 3, 4, 5];
console.log(arr.map(function(x){ return x * x; }).join(","));
console.log(arr.filter(function(x){ return x % 2 === 1; }).join(","));
console.log(arr.reduce(function(a, b){ return a + b; }, 0));
console.log(arr.reduceRight(function(a, b){ return a + "-" + b; }));
console.log(arr.every(function(x){ return x > 0; }), arr.some(function(x){ return x > 4; }));
function mul(a, b) { return this.k * a * b; }
var fn = mul.bind({ k: 2 }, 3);
console.log(fn(7));
"""),
    ("es5_json_and_date", r"""
var data = JSON.parse('{"a":1,"b":[true,null,"hi\\n\\u0041"]}');
console.log(data.a, data.b[0], data.b[1], data.b[2].length);
console.log(JSON.stringify({ x: 1, y: [2, undefined, 3], z: undefined }));
var d = new Date("2026-12-14T18:30:45.123Z");
console.log(d.toISOString(), d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate(), d.getUTCHours());
console.log(Date.UTC(2000, 1, 29));
"""),

    # ---- ES6 / ES2015: let/const/TDZ, arrows, classes, templates, destructuring, Symbols, Map/Set, Generators, Proxy ----
    ("es6_let_const_tdz_for_closures", r"""
var fns = [];
for (let i = 0; i < 4; i++) {
  fns.push(() => i * 10);
}
console.log(fns.map(f => f()).join(","));
let tdzErr = false;
try {
  {
    let a = b;
    let b = 1;
  }
} catch (e) { tdzErr = e instanceof ReferenceError; }
let constErr = false;
try {
  const c = 5;
  c = 6;
} catch (e) { constErr = e instanceof TypeError; }
console.log(tdzErr, constErr);
"""),
    ("es6_arrow_destructuring_defaults_spread", r"""
const obj = {
  val: 10,
  make() { return (x = 5, ...rest) => this.val + x + rest.reduce((a, b) => a + b, 0); }
};
console.log(obj.make()(), obj.make()(2, 3, 4));
const [a, , b = 99, ...tail] = [1, 2, undefined, 4, 5];
const { x: renamed, y = 7, ...others } = { x: 42, p: 1, q: 2 };
console.log(a, b, tail.join(","), renamed, y, others.p, others.q);
const merged = { ...{ a: 1, b: 2 }, b: 20, c: 3 };
console.log(merged.a, merged.b, merged.c);
"""),
    ("es6_classes_extends_super", r"""
class Animal {
  constructor(name) { this.name = name; }
  speak() { return this.name + " makes a noise"; }
  static kind() { return "animal"; }
}
class Dog extends Animal {
  constructor(name, breed) {
    super(name);
    this.breed = breed;
  }
  speak() { return super.speak() + " (woof)"; }
}
const d = new Dog("Rex", "Lab");
console.log(d.speak(), d.breed, d instanceof Dog, d instanceof Animal, Dog.kind());
"""),
    ("es6_templates_tagged_and_untagged", r"""
const who = "Espresso";
console.log(`Hello, ${who}! ${2 + 3}`);
function tag(strings, ...vals) {
  return strings.raw.join("|") + "::" + vals.join(",");
}
console.log(tag`a\nb${10}c\td${20}e`);
"""),
    ("es6_symbols_and_custom_iterable", r"""
const s1 = Symbol("id");
const s2 = Symbol("id");
const g1 = Symbol.for("shared");
const g2 = Symbol.for("shared");
console.log(s1 === s2, g1 === g2, Symbol.keyFor(g1), s1.description);
const range = {
  from: 1, to: 4,
  [Symbol.iterator]() {
    let cur = this.from, end = this.to;
    return { next() { return cur <= end ? { value: cur++, done: false } : { value: undefined, done: true }; } };
  }
};
const collected = [];
for (const v of range) collected.push(v);
console.log(collected.join(","), [...range].join("-"));
"""),
    ("es6_map_set_weakmap", r"""
const m = new Map([["a", 1], [NaN, 2]]);
m.set(-0, 3);
console.log(m.size, m.get("a"), m.get(NaN), m.get(0), m.has(NaN));
const s = new Set([1, 2, 2, NaN, NaN, -0, 0]);
console.log(s.size, [...s].join(","));
const wm = new WeakMap();
const k = {};
wm.set(k, "secret");
console.log(wm.has(k), wm.get(k));
"""),
    ("es6_generators_and_try_finally", r"""
function* gen() {
  try {
    const a = yield 1;
    yield a + 10;
  } finally {
    console.log("gen_finally");
  }
}
const it = gen();
console.log(it.next().value, it.next(5).value, it.next().done);
const it2 = gen();
console.log(it2.next().value, it2.return(99).value, it2.next().done);
function* outer() { yield 0; yield* [1, 2]; yield 3; }
console.log([...outer()].join(","));
"""),
    ("es6_proxy_and_reflect", r"""
const target = { a: 1, b: 2 };
const px = new Proxy(target, {
  get(t, prop, recv) {
    if (prop === "a") return 100;
    return Reflect.get(t, prop, recv);
  },
  has(t, prop) { return prop === "virtual" || Reflect.has(t, prop); }
});
console.log(px.a, px.b, "virtual" in px, "b" in px, "z" in px);
"""),
    ("es6_promises_and_async_await", r"""
const order = [];
Promise.resolve(10).then(x => { order.push("t1:" + x); return x * 2; }).then(x => order.push("t2:" + x));
async function compute() {
  order.push("a1");
  const v = await Promise.resolve(21);
  order.push("a2:" + (v * 2));
  return v * 2;
}
compute().then(r => {
  order.push("done:" + r);
  console.log(order.join("|"));
});
"""),

    # ---- ES2016..ES2025: **, BigInt, ??, ?., logical assign, Array ES2023, Set ES2025, Iterator ES2025, TypedArrays ----
    ("es2020_bigint_uncapped", r"""
const a = 1234567890123456789012345678901234567890n;
const b = 987654321098765432109876543210n;
console.log((a + b).toString());
console.log((a / b).toString(), (a % b).toString());
console.log((2n ** 128n).toString(16));
console.log((-10n >> 2n).toString(), (~0n).toString(), (-5n & 3n).toString());
console.log(10n == 10, 10n === 10, 10n < 10.5, 10n > 9.5);
console.log(BigInt.asIntN(8, 255n).toString(), BigInt.asUintN(8, -1n).toString());
"""),
    ("es2020_nullish_optchain_logassign", r"""
const o = { a: { b: 0, c: "" } };
console.log(o?.a?.b ?? 99, o?.missing?.x ?? "fallback", o?.a?.c ?? "no");
let x = null, y = 0, z = 5;
x ??= 42;
y ||= 11;
z &&= 99;
console.log(x, y, z, 2 ** 3 ** 2);
"""),
    ("es2022_2023_array_string_object", r"""
const a = [3, 1, 4, 1, 5];
console.log(a.at(-1), a.findLast(x => x < 4), a.findLastIndex(x => x === 1));
console.log(a.toReversed().join(","), a.toSorted((x,y)=>x-y).join(","), a.with(2, 99).join(","), a.join(","));
console.log([1, [2, [3, [4]]]].flat(2).join(","));
console.log(Object.hasOwn({ k: 1 }, "k"), Object.hasOwn({}, "toString"));
console.log("hi".padStart(5, "0"), "a-b-c".replaceAll("-", "_"));
"""),
    ("es2025_set_iterator_promise_float16", r"""
const s1 = new Set([1, 2, 3]);
const s2 = new Set([2, 3, 4]);
console.log([...s1.union(s2)].join(","), [...s1.intersection(s2)].join(","), [...s1.difference(s2)].join(","), [...s1.symmetricDifference(s2)].join(","));
console.log(new Set([1, 2]).isSubsetOf(s1), s1.isSupersetOf(new Set([2, 3])), s1.isDisjointFrom(new Set([8, 9])));
const itRes = Iterator.from([1, 2, 3, 4, 5, 6]).filter(x => x % 2 === 0).map(x => x * 10).take(2).toArray();
console.log(itRes.join(","));
const wr = Promise.withResolvers();
wr.resolve("ok");
wr.promise.then(v => console.log("wr:" + v));
console.log(Math.f16round(1.337));
"""),
    ("es_typedarray_and_nanboxing_security", r"""
const ab = new ArrayBuffer(16);
const dv = new DataView(ab);
// Adversarial NaN-boxing forgery attempt: write 0xFFF9123456789ABC and 0xFFFFDEADBEEFCAFE
dv.setUint32(0, 0xFFF91234, false);
dv.setUint32(4, 0x56789ABC, false);
dv.setUint32(8, 0xFFFFDEAD, false);
dv.setUint32(12, 0xBEEFCAFE, false);
const f64 = new Float64Array(ab);
const v0 = f64[0], v1 = f64[1];
console.log(Number.isNaN(v0), Number.isNaN(-v0), Number.isNaN(v1), Number.isNaN(-v1), typeof v0, typeof v1);
const u8 = new Uint8ClampedArray([-5, 128, 300]);
console.log(u8[0], u8[1], u8[2], u8.byteLength);
"""),
    ("es_stable_sort_and_sparse_array", r"""
const items = [{k:2,v:"a"}, {k:1,v:"b"}, {k:2,v:"c"}, {k:1,v:"d"}];
items.sort((x, y) => x.k - y.k);
console.log(items.map(o => o.k + o.v).join(","));
const sp = [];
sp[100000000] = 77;
console.log(sp.length, sp[100000000], 5000 in sp);
"""),
    ("es_math_edge_cases", r"""
console.log(Math.imul(0xffffffff, 5), Math.clz32(1), Math.trunc(-3.9), Math.sign(-5), Object.is(Math.round(-0.5), -0));
console.log(Math.min(), Math.max(), Object.is(Math.min(-0, 0), -0), Math.pow(1, NaN), Math.pow(NaN, 0));
console.log(Math.hypot(3, 4), Math.cbrt(27), Math.log2(1024), Math.log10(1000));
"""),
]

def run_cmd(cmd, code, timeout=10.0):
    p = subprocess.run(cmd, input=code.encode("utf-8"), stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=timeout)
    return p.returncode, p.stdout.decode("utf-8", errors="replace"), p.stderr.decode("utf-8", errors="replace")

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--bin", required=True, help="Espresso CLI binary path")
    ap.add_argument("--qemu", default="", help="Optional QEMU prefix (e.g. qemu-aarch64)")
    ap.add_argument("--node", default="node", help="Node.js oracle binary")
    ap.add_argument("--filter", default="", help="Only run tests containing substring")
    args = ap.parse_args()

    esp_cmd = ([args.qemu] if args.qemu else []) + [args.bin, "-"]
    passed = 0
    failed = 0

    for name, code in TESTS:
        if args.filter and args.filter not in name:
            continue
        nrc, nout, nerr = run_cmd([args.node, "-"], code)
        if nrc != 0:
            print(f"ORACLE FAIL [{name}]: rc={nrc} err={nerr.strip()}")
            failed += 1
            continue
        erc, eout, eerr = run_cmd(esp_cmd, code)
        if erc != 0 or eout != nout:
            print(f"FAIL [{name}]: rc={erc}")
            print(f"  expected (V8): {nout!r}")
            print(f"  actual  (Esp): {eout!r}")
            if eerr.strip():
                print(f"  stderr:        {eerr.strip()}")
            failed += 1
        else:
            passed += 1

    print(f"CONFORMANCE SUMMARY: {passed}/{passed + failed} passed ({failed} failed)")
    return 0 if failed == 0 else 1

if __name__ == "__main__":
    sys.exit(main())
