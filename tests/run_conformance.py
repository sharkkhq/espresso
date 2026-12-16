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

    # ---- Deep & Adversarial ES1..ES2025 Coverage ----
    ("deep_try_finally_control_flow", r"""
const log = [];
function breakInTry() {
  for (let i = 0; i < 3; i++) {
    try {
      log.push("t" + i);
      if (i === 1) break;
      if (i === 0) continue;
    } finally {
      log.push("f" + i);
    }
    log.push("after" + i);
  }
}
breakInTry();
function finallyOverridesReturn() {
  try { return "try"; } finally { return "fin"; }
}
function finallyOverridesThrow() {
  try { throw new Error("ignored"); } finally { return "saved"; }
}
function nestedTry() {
  try {
    try { throw "inner"; }
    finally { log.push("inner_fin"); }
  } catch (e) {
    log.push("caught:" + e);
  } finally {
    log.push("outer_fin");
  }
}
nestedTry();
console.log(finallyOverridesReturn(), finallyOverridesThrow(), log.join("|"));
"""),
    ("deep_closures_and_block_scopes", r"""
const f1 = [];
for (const x of [10, 20, 30]) f1.push(() => x);
const f2 = [];
for (let k in { a: 1, b: 2 }) f2.push(() => k);
console.log(f1.map(f => f()).join(","), f2.map(f => f()).join(","));
function makeCounter(start) {
  let n = start;
  return {
    inc() { return ++n; },
    dec() { return --n; },
    get() { return n; }
  };
}
const c = makeCounter(5);
console.log(c.inc(), c.inc(), c.dec(), c.get());
// Mutual recursion & catch block scope
function isEven(n) { return n === 0 ? true : isOdd(n - 1); }
function isOdd(n) { return n === 0 ? false : isEven(n - 1); }
let e = "outer";
try { throw "inner"; } catch (e) { console.log("in_catch:" + e); }
console.log("after_catch:" + e, isEven(10), isOdd(11));
"""),
    ("deep_strict_sloppy_arguments", r"""
function sloppy(a, b) {
  a = 100;
  return [arguments[0], arguments[1], arguments.length, [...arguments].join("-")].join("|");
}
function strictFn(a, b) {
  "use strict";
  a = 100;
  return [arguments[0], arguments[1], arguments.length].join("|");
}
console.log(sloppy(1, 2, 3));
console.log(strictFn(1, 2, 3));
"""),
    ("deep_object_key_order_and_methods", r"""
const sym = Symbol("s");
const o = { b: 1, "10": 2, a: 3, "2": 4, [sym]: 5, "0": 6 };
console.log(Object.keys(o).join(","));
console.log(Reflect.ownKeys(o).map(k => typeof k === "symbol" ? "SYM" : k).join(","));
console.log(Object.values({ x: 1, y: 2 }).join(","), Object.entries({ x: 1, y: 2 }).map(e => e.join(":")).join(","));
const from = Object.fromEntries([["p", 10], ["q", 20]]);
console.log(from.p, from.q);
const dst = Object.assign({ a: 1 }, { b: 2 }, { a: 9, c: 3 });
console.log(dst.a, dst.b, dst.c);
console.log(Object.is(NaN, NaN), Object.is(+0, -0), Object.is(-0, -0));
const grp = Object.groupBy([1, 2, 3, 4, 5], x => x % 2 === 0 ? "even" : "odd");
console.log(grp.odd.join(","), grp.even.join(","));
const s = Object.seal({ k: 1 });
s.k = 2;
let delOk = delete s.k;
console.log(s.k, delOk, Object.isSealed(s), Object.isFrozen(s));
"""),
    ("deep_prototype_getters_and_super", r"""
const proto = {
  _x: 1,
  get x() { return this._x * 10; },
  set x(v) { this._x = v + 2; }
};
const inst = Object.create(proto);
inst._x = 5;
console.log(inst.x);
inst.x = 7;
console.log(inst._x, proto._x, inst.x);
const custom = { [Symbol.hasInstance](v) { return typeof v === "number" && v > 10; } };
console.log(15 instanceof custom, 5 instanceof custom);
const lit = { __proto__: { inherited: 42 }, own: 7 };
console.log(lit.inherited, lit.own, Object.getPrototypeOf(lit).inherited);
"""),
    ("deep_classes_private_static_newtarget", r"""
class Box {
  #val = 0;
  static #count = 0;
  static initLog = [];
  static {
    Box.initLog.push("static_block");
  }
  constructor(v) {
    this.#val = v;
    Box.#count++;
    this.nt = new.target.name;
  }
  #double() { return this.#val * 2; }
  get() { return this.#double(); }
  static hasVal(o) { return #val in o; }
  static getCount() { return Box.#count; }
}
class SubBox extends Box {
  constructor(v) { super(v + 1); }
}
const b1 = new Box(5);
const b2 = new SubBox(10);
console.log(b1.get(), b2.get(), b1.nt, b2.nt, Box.hasVal(b1), Box.hasVal({}), Box.getCount(), Box.initLog.join(","));
"""),
    ("deep_generators_throw_and_async_iter", r"""
function* catcher() {
  try {
    yield "a";
    yield "b";
  } catch (e) {
    yield "caught:" + e;
  }
}
const g = catcher();
console.log(g.next().value, g.throw("boom").value, g.next().done);
function* sub() {
  const x = yield 10;
  return x * 3;
}
function* deleg() {
  const r = yield* sub();
  yield r + 1;
}
const dg = deleg();
console.log(dg.next().value, dg.next(7).value, dg.next().done);
async function* agen() {
  yield await Promise.resolve(1);
  yield await Promise.resolve(2);
  yield await Promise.resolve(3);
}
(async () => {
  const vals = [];
  for await (const v of agen()) vals.push(v);
  console.log("async_gen:" + vals.join(","));
})();
"""),
    ("deep_promises_combinators_and_thenables", r"""
const out = [];
Promise.all([Promise.resolve(1), 2, { then(res) { res(3); } }]).then(v => out.push("all:" + v.join(",")));
Promise.race([Promise.resolve("fast"), Promise.reject("late")]).then(v => out.push("race:" + v));
Promise.allSettled([Promise.resolve("ok"), Promise.reject("bad")]).then(rs => {
  out.push("settled:" + rs.map(r => r.status + ":" + (r.value ?? r.reason)).join(";"));
});
Promise.any([Promise.reject("e1"), Promise.resolve("win")]).then(v => out.push("any:" + v));
Promise.any([Promise.reject("x"), Promise.reject("y")]).catch(e => {
  out.push("anyErr:" + (e instanceof AggregateError) + ":" + e.errors.join(","));
});
Promise.reject("fail")
  .finally(() => out.push("fin"))
  .catch(e => "recovered:" + e)
  .then(v => {
    out.push(v);
    console.log(out.join("|"));
  });
"""),
    ("deep_proxy_all_traps", r"""
const log = [];
const tgt = { a: 1, b: 2 };
const px = new Proxy(tgt, {
  get(t, k, r) { log.push("get:" + String(k)); return Reflect.get(t, k, r); },
  set(t, k, v, r) { log.push("set:" + String(k)); return Reflect.set(t, k, v, r); },
  deleteProperty(t, k) { log.push("del:" + String(k)); return Reflect.deleteProperty(t, k); },
  ownKeys(t) { log.push("keys"); return Reflect.ownKeys(t); },
  getOwnPropertyDescriptor(t, k) { return Reflect.getOwnPropertyDescriptor(t, k); }
});
px.c = 3;
const v = px.a;
delete px.b;
const ks = Object.keys(px);
console.log(v, ks.join(","), log.join("|"));
const fnPx = new Proxy(function(x, y) { return x + y; }, {
  apply(t, thisArg, args) { return t.apply(thisArg, args) * 10; }
});
console.log(fnPx(2, 3));
const rev = Proxy.revocable({ k: 9 }, {});
console.log(rev.proxy.k);
rev.revoke();
let revThrew = false;
try { void rev.proxy.k; } catch (e) { revThrew = e instanceof TypeError; }
console.log(revThrew);
"""),
    ("deep_regexp_lookaround_named_sticky", r"""
// Positive & negative lookahead
console.log("foo1 foo2 bar3".match(/foo(?=\d)/g).join(","));
console.log("foo1 foox".match(/foo(?!\d)/g).join(","));
// ES2018 positive & negative lookbehind
console.log("$10 €20 $30".match(/(?<=\$)\d+/g).join(","));
console.log("$10 20 €30".match(/(?<!\$)\b\d+/g).join(","));
// Named capture groups + backreference
const m = /(?<yr>\d{4})-(?<mo>\d{2})-\k<mo>/.exec("date: 2026-12-12");
console.log(m[0], m.groups.yr, m.groups.mo);
// Sticky /y flag
const sy = /\d+/y;
sy.lastIndex = 2;
const sm1 = sy.exec("ab123cd456");
console.log(sm1[0], sy.lastIndex, sy.exec("ab123cd456"));
// DotAll /s and multiline /m
console.log(/^b/m.test("a\nb"), /a.b/s.test("a\nb"), /a.b/.test("a\nb"));
// Lazy quantifier & zero-length loop guard
console.log("<a1><b2>".match(/<.*?>/g).join("|"));
console.log(/(?:a*)*/.exec("aaa")[0]);
"""),
    ("deep_string_methods", r"""
console.log("abcdef".slice(1, -1), "abcdef".substring(4, 1));
console.log("a,b,,c".split(",").join("|"), "a1b2c".split(/(\d)/).join("|"), "a,b,c".split(",", 2).join("|"));
console.log("hello world".replace(/(\w+)/g, (m, g1) => g1.toUpperCase()));
console.log("abc".replace("b", "$&-$`-$'-$$"));
console.log("  \t\nhi \r ".trim(), "  hi  ".trimStart().length, "  hi  ".trimEnd().length);
console.log("ab".repeat(3), "hello".startsWith("ell", 1), "hello".endsWith("ell", 4), "hello".includes("ll"));
console.log("7".padStart(4, "0"), "7".padEnd(4, "."));
console.log("hello".search(/l+/), [...("a1b2".matchAll(/([a-z])(\d)/g))].map(m => m[1] + ":" + m[2]).join(","));
const s = String.fromCodePoint(0x1F600);
console.log(s.length, s.codePointAt(0).toString(16), "abc".at(-1));
"""),
    ("deep_array_methods", r"""
const a = [1, 2, 3];
console.log(a.push(4, 5), a.pop(), a.shift(), a.unshift(0), a.join(","));
const b = [10, 20, 30, 40, 50];
const removed = b.splice(1, 2, 21, 22, 23);
console.log(removed.join(","), b.join(","));
console.log([1, 2, 3, 4, 5].copyWithin(0, 3).join(","), [1, 2, 3, 4].fill(9, 1, 3).join(","));
console.log([1, NaN, 3].includes(NaN), [1, 2, 3, 2].indexOf(2), [1, 2, 3, 2].lastIndexOf(2));
console.log([1, 2, 3].flatMap(x => [x, x * 10]).join(","));
console.log(Array.from("abc", (c, i) => c + i).join(","), Array.of(7).length, Array.isArray([]));
const c = [10, 2, 1, undefined, 20];
c.sort();
console.log(c.map(x => String(x)).join(","));
console.log([1, 2, 3, 4].toSpliced(1, 2, 99).join(","));
"""),
    ("deep_number_formatting_and_toPrimitive", r"""
console.log(Number.isInteger(4.0), Number.isInteger(4.5), Number.isSafeInteger(9007199254740991), Number.isSafeInteger(9007199254740992));
console.log((3.14159).toFixed(2), (1234.5).toExponential(2), (123.456).toPrecision(4));
console.log((255).toString(16), (-42).toString(2), (1295).toString(36));
console.log(String(0.1 + 0.2), String(-0), String(1e21), String(1e-7));
const custom = {
  [Symbol.toPrimitive](hint) {
    if (hint === "number") return 42;
    if (hint === "string") return "str42";
    return 100;
  }
};
console.log(+custom, `${custom}`, custom + 1);
"""),
    ("deep_json_reviver_replacer_cycles", r"""
const parsed = JSON.parse('{"a":1,"b":2,"c":3}', (k, v) => k === "b" ? undefined : (typeof v === "number" ? v * 10 : v));
console.log(parsed.a, "b" in parsed, parsed.c);
console.log(JSON.stringify({ a: 1, b: 2, c: 3 }, ["c", "a"]));
console.log(JSON.stringify({ a: 1, b: 2 }, (k, v) => typeof v === "number" ? v + 5 : v));
console.log(JSON.stringify({ a: 1 }, null, 2));
const withToJson = { x: 1, toJSON() { return { ok: true }; } };
console.log(JSON.stringify(withToJson));
const cyc = {}; cyc.self = cyc;
let cycErr = false;
try { JSON.stringify(cyc); } catch (e) { cycErr = e instanceof TypeError; }
let biErr = false;
try { JSON.stringify(10n); } catch (e) { biErr = e instanceof TypeError; }
console.log(cycErr, biErr);
"""),
    ("deep_typedarrays_dataview_resize_transfer", r"""
const ab = new ArrayBuffer(16);
const dv = new DataView(ab);
dv.setInt16(0, -1234, true);
dv.setInt16(2, -1234, false);
dv.setFloat32(4, 1.5, true);
dv.setBigInt64(8, -0x0102030405060708n, false);
console.log(dv.getInt16(0, true), dv.getInt16(2, false), dv.getFloat32(4, true), dv.getBigInt64(8, false).toString(16));
const i32 = new Int32Array([30, -10, 20, 0]);
i32.sort();
console.log([...i32].join(","), [...i32.subarray(1, 3)].join(","));
const bi = new BigUint64Array([1n, (1n << 64n) - 1n]);
console.log(bi[0].toString(), bi[1].toString(16));
// Resizable ArrayBuffer & transfer
const rab = new ArrayBuffer(8, { maxByteLength: 32 });
const u8 = new Uint8Array(rab);
u8[0] = 77;
rab.resize(16);
console.log(rab.byteLength, u8[0]);
const ab2 = rab.transfer(12);
console.log(ab2.byteLength, rab.detached, rab.byteLength, new Uint8Array(ab2)[0]);
let detErr = false;
try { u8.slice(0); } catch (e) { detErr = e instanceof TypeError; }
console.log(detErr);
"""),
    ("deep_date_calendar_and_setters", r"""
const d = new Date(Date.UTC(2024, 1, 29, 23, 59, 59, 999));
console.log(d.toISOString(), d.getUTCDay());
d.setUTCMilliseconds(1000);
console.log(d.toISOString());
const pre = new Date(Date.UTC(1969, 11, 31, 23, 59, 59, 0));
console.log(pre.getTime(), pre.toISOString());
const inv = new Date(NaN);
console.log(Number.isNaN(inv.getTime()), inv.toJSON());
console.log(Date.UTC(1900, 2, 1) - Date.UTC(1900, 1, 28) === 86400000);
console.log(Date.UTC(2000, 2, 1) - Date.UTC(2000, 1, 28) === 2 * 86400000);
"""),
    ("deep_map_set_mutation_and_weak", r"""
const s = new Set([1, 2, 3]);
const visited = [];
for (const v of s) {
  visited.push(v);
  if (v === 1) { s.delete(2); s.add(4); }
}
console.log(visited.join(","));
const mg = Map.groupBy([1, 2, 3, 4], x => x > 2);
console.log(mg.get(false).join(","), mg.get(true).join(","));
// ES2023 Symbol keys in WeakMap/WeakSet/WeakRef
const symKey = Symbol("unregistered");
const wm = new WeakMap();
wm.set(symKey, 123);
const ws = new WeakSet([symKey]);
const wr = new WeakRef(symKey);
let regSymErr = false;
try { wm.set(Symbol.for("registered"), 1); } catch (e) { regSymErr = e instanceof TypeError; }
console.log(wm.get(symKey), ws.has(symKey), wr.deref() === symKey, regSymErr);
"""),
    ("deep_function_ctor_bind_new_and_errors", r"""
const add = new Function("a", "b", "return a + b;");
console.log(add(17, 25), add.length);
function Pair(a, b) { this.a = a; this.b = b; }
const BoundPair = Pair.bind({ ignored: true }, 10);
const p = new BoundPair(20);
console.log(p.a, p.b, p instanceof Pair, p.ignored);
const tagged = { [Symbol.toStringTag]: "EspressoObj" };
console.log(Object.prototype.toString.call(tagged), Object.prototype.toString.call([]));
const err = new Error("top", { cause: new RangeError("root") });
console.log(err.name, err.message, err.cause.name, err.cause.message);
"""),
    ("deep_gc_stress_and_heap_growth", r"""
// Allocate >3 MiB of transient objects, strings, arrays, RegExps, Maps, BigInts across GC cycles
let checksum = 0;
const wm = new WeakMap();
const liveKey = { id: "survivor" };
wm.set(liveKey, { payload: "alive!" });
for (let i = 0; i < 400; i++) {
  const arr = [];
  for (let j = 0; j < 25; j++) {
    arr.push("item_" + i + "_" + j + "_padding_string_data");
  }
  const re = new RegExp("(?<tag>item_" + i + ")_(\\d+)", "g");
  const m = re.exec(arr[5]);
  if (m && m.groups.tag === "item_" + i) checksum += Number(m[2]);
  // Ephemeron garbage
  wm.set({ tmp: i }, arr);
  // Re-entrant HOF under allocation pressure
  const mapped = [1, 2, 3, 4].map(x => ({ v: x + i, s: "x".repeat(64) }));
  checksum += mapped[3].v;
}
console.log(checksum, wm.get(liveKey).payload);
"""),

    # ---- Milestone P0: Memory Safety, Crash Elimination & Sandboxing ----
    ("deep_js_recursion", r"""
function f() { return f() + 1; }
try { f(); } catch (e) { console.log(e.name); }
"""),
    ("parser_nested_parens_no_exponential_hang", r"""
let a = 0;
const x = (a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=(a=1))))))))))))))))))))))))))))))))))))))));
console.log(x, a);
"""),
    ("arrow_regex_inside_params", r"""
const f = (a = /foo\)/) => a.test("foo)");
console.log(f());
"""),
    ("super_prop_set_and_eval_super", r"""
class Base {
  set x(v) { this._x = v * 2; }
  get x() { return this._x; }
}
class Sub extends Base {
  test() {
    super.x = 21;
    super["y"] = 99;
    return [this._x, this.y];
  }
}
const s = new Sub();
console.log(s.test().join(","));
let evalErr = false;
try { eval("super()"); } catch (e) { evalErr = (e instanceof SyntaxError) || (e instanceof ReferenceError); }
console.log(evalErr);
"""),
    ("cyclic_array_flat_throws_rangeerror", r"""
const a = [];
a.push(a);
try { a.flat(Infinity); } catch (e) { console.log(e.name); }
"""),
    ("named_group_gt16_indices_and_replace", r"""
const re = /(?<a>x)(b)(b)(b)(b)(b)(b)(b)(b)(b)(b)(b)(b)(b)(b)(b)(b)/d;
const s = "x" + "b".repeat(16);
const m = re.exec(s);
console.log(m.groups.a, m.indices.groups.a.join(","), s.replace(re, "$<a>!"));
"""),
    ("std_regex_reentrant_and_gc_stress", r"""
// 1. Reentrant RegExp execution on same instance inside replace callback (std_in_use guard)
const re = /([a-z]+)/g;
const res = "foo bar baz".replace(re, m => {
  const inner = /([a-z]+)/.exec(m.toUpperCase().toLowerCase());
  const saved = re.lastIndex;
  const selfCheck = re.test("qux");
  re.lastIndex = saved;
  return m + ":" + inner[1] + ":" + selfCheck;
});
console.log(res);
// 2. GC sweep cleanup of 150 compiled std/regex DFA caches
let hits = 0;
for (let i = 0; i < 150; i++) {
  const r = new RegExp("key_" + i + "|alt_" + i + "|other_" + i);
  if (r.test("prefix alt_" + i + " suffix")) hits++;
}
console.log(hits);
"""),
    ("p0_gc_op_new_regexp_uaf", r"""
let matched = 0;
for (let i = 0; i < 200; i++) {
  const arr = [
    /foo0|bar0/, /foo1|bar1/, /foo2|bar2/, /foo3|bar3/, /foo4|bar4/,
    /foo5|bar5/, /foo6|bar6/, /foo7|bar7/, /foo8|bar8/, /foo9|bar9/
  ];
  if (arr[i % 10].test("bar" + (i % 10))) matched++;
}
console.log(matched);
"""),
    ("p0_gc_super_call_proxy_uaf", r"""
function churn() {
  for (let i = 0; i < 600; i++) {
    const tmp = { a: i, b: "str_" + i };
  }
}
class Base {
  constructor() { this.ok = 1; }
}
class Derived extends Base {
  constructor() { super(); this.d = 2; }
}
let ntProto = { tag: "custom" };
const nt = new Proxy(function() {}, {
  get(t, p, r) {
    if (p === "prototype") {
      churn();
      return ntProto;
    }
    return Reflect.get(t, p, r);
  }
});
let sum = 0;
for (let i = 0; i < 20; i++) {
  const inst = Reflect.construct(Derived, [], nt);
  if (inst.ok === 1 && inst.d === 2 && inst.tag === "custom") sum++;
}
console.log(sum);
"""),
    ("p0_gc_native_abuf_uaf", r"""
function churn() {
  for (let i = 0; i < 800; i++) {
    const tmp = [i, "gc_" + i];
  }
}
const gcValueOfObj = {
  valueOf() {
    churn();
    return 10;
  }
};
let total = 0;
for (let i = 0; i < 15; i++) {
  total += Math.max(gcValueOfObj, { valueOf() { return 42; } });
}
console.log(total);
"""),
    ("p0_gc_elem_and_in_uaf", r"""
function churn() {
  for (let i = 0; i < 800; i++) {
    const tmp = { k: "v_" + i };
  }
}
const gcKey0 = { toString() { churn(); return "0"; } };
const gcKeyX = { toString() { churn(); return "x"; } };
let ok = 0;
for (let i = 0; i < 15; i++) {
  if (["hello"][gcKey0] === "hello") ok++;
  if (gcKeyX in { x: 1 }) ok++;
  const obj = { [gcKeyX]: 7 };
  if (obj.x === 7) ok++;
  obj[gcKeyX] = 9;
  if (obj.x === 9) ok++;
}
console.log(ok);
"""),
    ("p0_derived_ctor_without_super", r"""
class B {}
class D extends B {
  constructor() {}
}
class DPrim extends B {
  constructor() { return 42; }
}
class DFin extends B {
  constructor() {
    try { return; } finally {}
  }
}
const ctors = [D, DPrim, DFin];
for (let i = 0; i < ctors.length; i++) {
  try {
    new ctors[i]();
    console.log("NO_THROW");
  } catch (e) {
    console.log(e.name);
  }
}
"""),
    ("p0_regex_nullable_captures", r"""
const cases = [
  [/(a?){0,2}/, "a"],
  [/(a?){0,2}/, ""],
  [/(a|){1,2}/, "a"],
  [/(a|){1,2}/, ""],
  [/(?:(a)|){0,2}/, "a"],
  [/(?:(a)|){0,2}/, ""],
  [/(a*){1,2}/, "aa"],
  [/(a*){1,2}/, ""],
  [/(a?)?/, "a"],
  [/(a?)?/, ""],
];
for (const [re, s] of cases) {
  const m = re.exec(s);
  console.log(m ? m.map(x => x === undefined ? "U" : JSON.stringify(x)).join(",") : "null");
}
"""),
    ("p0_std_regex_js_edge_semantics", r"""
console.log(
  /\s/.test("\u00A0"),
  /\S/.test("\u00A0"),
  /^b/m.test("a\rb"),
  /a$/m.test("a\r\nb"),
  /\u0141/.test("A"),
  /[\u0100-\u0200]/.test("\xff"),
  /[\b]/.test("\x08"),
  /[\b]/.test("b"),
  /[a-\d]/.test("5"),
  /[a-\d]/.test("b")
);
const re = /.*(?:a.{5}|b.{5}|c.{5}|d.{5}|e.{5}|f.{5}|g.{5}|h.{5}|i.{5}|j.{5}|k.{5}|l.{5}|m.{5}|n.{5}|o.{5}|p.{5}|q.{5}|r.{5}|s.{5}|t.{5}|u.{5}|v.{5}|w.{5}|x.{5})Z/;
let s = "";
for (let i = 0; i < 64; i++)
  for (let bit = 0; bit < 6; bit++) s += (i & (1 << bit)) ? "a" : "b";
s += "____a12345Z";
console.log(re.test(s));
"""),
    ("web_try_catch_in_for_of_and_iter_close", r"""
// 1. try/catch inside for..of preserves live iterator & unwinds lexical env
let seen = [];
let x = "outer";
for (const v of [1, 2, 3, 4]) {
  try {
    let x = "inner-" + v;
    if (v === 2) throw new Error("boom-" + x);
    seen.push(v + ":" + x);
  } catch (e) {
    seen.push(e.message + ":" + x);
  }
}
console.log(seen.join("|"), x);

// 2. break & continue inside catch still execute finally
let log = [];
for (let i = 0; i < 3; i++) {
  try {
    throw i;
  } catch (e) {
    log.push("c" + e);
    if (e === 0) continue;
    if (e === 1) break;
  } finally {
    log.push("f" + i);
  }
}
console.log(log.join(","));

// 3. IteratorClose (it.return()) on break, break outer, continue outer, return, throw, and NOT on normal exit
function makeIter(vals, throwInReturn) {
  let i = 0;
  let closed = 0;
  const it = {
    [Symbol.iterator]() { return this; },
    next() {
      if (i < vals.length) return { value: vals[i++], done: false };
      return { value: undefined, done: true };
    },
    return() {
      closed++;
      if (throwInReturn) throw new Error("return-err");
      return { value: undefined, done: true };
    },
    get closed() { return closed; }
  };
  return it;
}

const itNorm = makeIter([1, 2], false);
let sum = 0;
for (const v of itNorm) sum += v;

const itBrk = makeIter([1, 2, 3], false);
for (const v of itBrk) { if (v === 2) break; }

const itOut = makeIter([1, 2, 3], false);
outer1: for (let k = 0; k < 2; k++) {
  for (const v of itOut) { if (v === 1) break outer1; }
}

const itCont = makeIter([1, 2, 3], false);
let contRuns = 0;
outer2: for (let k = 0; k < 2; k++) {
  contRuns++;
  for (const v of itCont) { continue outer2; }
}

const itRet = makeIter([1, 2, 3], false);
function testRet() {
  for (const v of itRet) return v * 10;
}
const rv = testRet();

const itThr = makeIter([1, 2, 3], true);
let caught = "";
try {
  for (const v of itThr) { throw new Error("orig-err"); }
} catch (e) {
  caught = e.message;
}
console.log(sum, itNorm.closed, itBrk.closed, itOut.closed, contRuns, itCont.closed, rv, itRet.closed, caught, itThr.closed);

// 4. break outer out of nested switch & for..in without stack leak
let swRes = [];
outerSw: for (let i = 0; i < 3; i++) {
  switch (i) {
    case 0: swRes.push("z"); break;
    case 1: swRes.push("o"); break outerSw;
  }
  swRes.push("after-" + i);
}
console.log(swRes.join(","));
"""),
    ("web_classes_fields_super3_private_brands", r"""
// 1. Per-instance fields & arrow field capturing this
let order = [];
class Base {
  arr = [];
  tag = (order.push("base-field"), "B");
  onClick = () => this.tag + ":" + this.arr.length;
  constructor() { order.push("base-ctor"); }
}
class Derived extends Base {
  dtag = (order.push("derived-field"), this.tag + "D");
  constructor() {
    order.push("derived-pre");
    super();
    order.push("derived-post");
  }
}
const d1 = new Derived();
const d2 = new Derived();
d1.arr.push(99);
console.log(d1.arr.length, d2.arr.length, d1.onClick(), d2.onClick(), d1.dtag, order.join(","));

// 2. Static field `this` binding
class S {
  static self = this;
  static double = this.base * 2;
}
class S2 {
  static base = 21;
  static self = this;
  static double = this.base * 2;
}
console.log(S.self === S, S2.self === S2, S2.double);

// 3. 3-level super + static super + object literal super + arrow super
class A {
  m() { return "A:" + this.name; }
  static sm() { return "sA:" + this.name; }
  set p(v) { this._p = "A:" + v; }
}
class B extends A {
  m() { return "B>" + super.m(); }
  static sm() { return "sB>" + super.sm(); }
  set p(v) { super.p = "B:" + v; }
}
class C extends B {
  constructor(name) { super(); this.name = name; }
  m() { return "C>" + super.m(); }
  mArrow() { return (() => "arr>" + super.m())(); }
  static sm() { return "sC>" + super.sm(); }
  setP(v) { super.p = v; }
}
const c = new C("ok");
c.setP(7);
const protoObj = { m() { return "P:" + this.k; } };
const litObj = { __proto__: protoObj, k: 42, m() { return "L>" + super.m(); } };
console.log(c.m(), c.mArrow(), C.sm(), c._p, litObj.m());

// 4. Real #private brands: isolation, methods/accessors, invisibility
class Box1 {
  #val = 10;
  #double() { return this.#val * 2; }
  get #g() { return this.#val + 1; }
  set #g(v) { this.#val = v; }
  read(o) { return o.#val; }
  has(o) { return #val in o; }
  bump() { this.#val += 5; return this.#double() + this.#g; }
  setG(v) { this.#g = v; return this.#val; }
}
class Box2 {
  #val = 20;
  has(o) { return #val in o; }
}
const b1 = new Box1();
const b2 = new Box2();
let crossErr = false;
try { b1.read(b2); } catch (e) { crossErr = e instanceof TypeError; }
console.log(b1.has(b1), b1.has(b2), b2.has(b2), b2.has(b1), crossErr, b1.bump(), b1.setG(3));
console.log(
  Object.keys(b1).length,
  Object.getOwnPropertyNames(b1).length,
  Object.getOwnPropertySymbols(b1).length,
  JSON.stringify(b1)
);

// 5. Class constructor without `new` throws TypeError
let noNewErr = false;
try { Base(); } catch (e) { noNewErr = e instanceof TypeError; }
console.log(noNewErr);
"""),
    ("web_named_func_expr_and_optchain", r"""
// 1. Named Function Expressions (sloppy & strict)
var outerF = "outer";
const fac = function f(n) {
  f = 123; // sloppy mode: silently ignored!
  return n <= 1 ? 1 : n * f(n - 1);
};
const strictNfe = (function() {
  "use strict";
  return function g() {
    g = 999; // strict mode: TypeError!
  };
})();
let strictErr = false;
try { strictNfe(); } catch (e) { strictErr = e instanceof TypeError; }
console.log(fac(5), typeof f, outerF, strictErr);

// 2. Deep optional chaining short-circuiting & non-optional failure inside chain
let sideCount = 0;
function side() { sideCount++; return "k"; }
const a = null;
const r1 = a?.b.c[side()]()?.d;
const obj = { b: { c: { k: () => ({ d: 77 }) } } };
const r2 = obj?.b.c[side()]()?.d;

let nonOptCallErr = false;
try { ({ b: null })?.b(); } catch (e) { nonOptCallErr = e instanceof TypeError; }
const r3 = ({ b: null })?.b?.();

// 3. delete a?.b.c
const delObj = { a: { b: 1, c: 2 } };
const d1 = delete a?.b.c[side()];
const d2 = delete delObj?.a.b;
console.log(r1, r2, sideCount, nonOptCallErr, r3, d1, d2, "b" in delObj.a, "c" in delObj.a);
"""),
    ("web_gt32_const_and_async_gen_arguments", r"""
// 1. >32 const bindings in a single JsEnv
{
  const c0=0,c1=1,c2=2,c3=3,c4=4,c5=5,c6=6,c7=7,c8=8,c9=9;
  const c10=10,c11=11,c12=12,c13=13,c14=14,c15=15,c16=16,c17=17,c18=18,c19=19;
  const c20=20,c21=21,c22=22,c23=23,c24=24,c25=25,c26=26,c27=27,c28=28,c29=29;
  const c30=30,c31=31,c32=32,c33=33,c34=34,c35=35,c36=36,c37=37,c38=38,c39=39;
  let c35Err = false;
  try { eval("c35 = 999"); } catch (e) { c35Err = e instanceof TypeError; }
  console.log(c0 + c35 + c39, c35Err);
}

// 2. arguments inside generator & async function + queueMicrotask argc === 0
function* genArgs(a, b) {
  yield arguments.length;
  yield arguments[0] + arguments[2];
}
const g = genArgs(10, 20, 30);
console.log(g.next().value, g.next().value);

async function asyncArgs(x) {
  await Promise.resolve();
  return arguments.length + ":" + arguments[1];
}
asyncArgs("a", "b", "c").then(v => console.log("async", v));

queueMicrotask(function() {
  console.log("qm", arguments.length);
});
"""),
    ("web_b2_proto_error_stack_func_tostring", r"""
// 1. Object.prototype.__proto__ accessor
const pdesc = Object.getOwnPropertyDescriptor(Object.prototype, "__proto__");
console.log(typeof pdesc.get, typeof pdesc.set, pdesc.enumerable, pdesc.configurable);
const base = { x: 10 };
const child = {};
console.log(child.__proto__ === Object.prototype);
child.__proto__ = base;
console.log(child.__proto__ === base, child.x);
child.__proto__ = null;
console.log(Object.getPrototypeOf(child) === null);
const o2 = {};
o2.__proto__ = 123; // primitive ignored
console.log(Object.getPrototypeOf(o2) === Object.prototype);
let nullErr = false;
try { pdesc.set.call(null, {}); } catch (e) { nullErr = e instanceof TypeError; }
let cycErr = false;
try { base.__proto__ = base; } catch (e) { cycErr = e instanceof TypeError; }
console.log(nullErr, cycErr);

// 2. Error.prototype.stack, Error.isError, Error.captureStackTrace
function outerFn() {
  function innerFn() {
    return new TypeError("kaboom");
  }
  return innerFn();
}
const err = outerFn();
console.log(
  typeof err.stack === "string",
  err.stack.includes("TypeError: kaboom"),
  err.stack.includes("innerFn"),
  err.stack.includes("outerFn"),
  (Object.getOwnPropertyDescriptor(err, "stack") || Object.getOwnPropertyDescriptor(Error.prototype, "stack")).enumerable
);
console.log(
  Error.isError(err),
  Error.isError(new Error("x")),
  Error.isError({}),
  Error.isError(null),
  Error.isError(Object.create(Error.prototype))
);
const custom = { name: "CustomErr", message: "captured" };
function capHelper() { Error.captureStackTrace(custom); }
capHelper();
console.log(
  typeof custom.stack === "string",
  custom.stack.includes("CustomErr: captured"),
  custom.stack.includes("capHelper")
);

// 3. Function.prototype.toString() + bound .name/.length + property order
function add(a, b, c) { return a + b + c; }
const arrow = (x, y) => x * y;
class Widget { constructor(v) { this.v = v; } }
const bAdd = add.bind(null, 1);
const bAdd2 = bAdd.bind(null, 2, 3, 4);
console.log(add.toString());
console.log(arrow.toString());
console.log(Widget.toString());
console.log(Math.max.toString());
console.log(bAdd.toString());
console.log(bAdd.name, bAdd.length, bAdd2.name, bAdd2.length);
console.log(Object.getOwnPropertyNames(arrow).join(","));
console.log(Object.getOwnPropertyNames(bAdd).join(","));
console.log(Object.getOwnPropertyNames(Math.max).join(","));
"""),
    ("web_b2_proxy_accessors_json_object_traps", r"""
// 1. Proxy getOwnPropertyDescriptor returning accessor descriptor (Vue 3 reactive pattern)
const target = {};
const accProxy = new Proxy(target, {
  getOwnPropertyDescriptor(t, k) {
    if (k === "computed") {
      return {
        get() { return 42; },
        set(v) { t._v = v; },
        enumerable: true,
        configurable: true,
      };
    }
    return Reflect.getOwnPropertyDescriptor(t, k);
  },
  ownKeys() { return ["computed"]; },
});
const gopd = Object.getOwnPropertyDescriptor(accProxy, "computed");
console.log(typeof gopd.get, typeof gopd.set, gopd.get(), gopd.enumerable, gopd.configurable);
const allDescs = Object.getOwnPropertyDescriptors(accProxy);
console.log(typeof allDescs.computed.get, allDescs.computed.get());

// 2. Object.getOwnPropertyDescriptors exception propagation
const throwingProxy = new Proxy({ a: 1 }, {
  getOwnPropertyDescriptor() { throw new RangeError("gopd-boom"); },
});
let gopdsErr = "";
try { Object.getOwnPropertyDescriptors(throwingProxy); } catch (e) { gopdsErr = e.name + ":" + e.message; }
console.log(gopdsErr);

// 3. Proxy isExtensible / preventExtensions / seal / freeze traps + Object.isFrozen([])
const log = [];
const extTarget = { k: 1 };
const extProxy = new Proxy(extTarget, {
  isExtensible(t) { log.push("isExt"); return Reflect.isExtensible(t); },
  preventExtensions(t) { log.push("prevExt"); return Reflect.preventExtensions(t); },
});
console.log(Object.isExtensible(extProxy));
Object.freeze(extProxy);
console.log(Object.isExtensible(extProxy), Object.isSealed(extProxy), Object.isFrozen(extProxy));
console.log(log.join(","));

const sealedArr = [1];
Object.seal(sealedArr);
console.log(Object.isSealed(sealedArr), Object.isFrozen(sealedArr));
Object.freeze(sealedArr);
console.log(Object.isFrozen(sealedArr));

// 4. JSON.stringify on Proxy wrapping Array + Proxy replacer Array
const arrProxy = new Proxy([1, 2, { a: 3, b: 4 }], {});
const repProxy = new Proxy(["a"], {});
console.log(JSON.stringify(arrProxy));
console.log(JSON.stringify({ a: 1, b: 2, c: 3 }, repProxy));
const rev = Proxy.revocable([1, 2], {});
rev.revoke();
let revErr = false;
try { JSON.stringify(rev.proxy); } catch (e) { revErr = e instanceof TypeError; }
console.log(revErr);
"""),
    ("web_b2_typedarray_exotic_and_methods", r"""
// 1. Exotic integer-indexed access on TypedArray
const u8 = new Uint8Array([10, 20, 30]);
console.log(u8["0"], u8["2"], "0" in u8, "2" in u8, "3" in u8);
console.log(Object.keys(u8).join(","));
const fk = [];
for (const k in u8) fk.push(k);
console.log(fk.join(","));
console.log(Reflect.get(u8, 1), JSON.stringify(u8));
u8["1"] = 99;
u8["5"] = 123; // out-of-bounds no-op
console.log(u8[1], u8["5"], "5" in u8);

// 2. Array.prototype.join on Uint8ClampedArray (PRIV_JOIN_ACTIVE collision fix)
const u8c = new Uint8ClampedArray([1, 2, 3, 300, -5]);
console.log(Array.prototype.join.call(u8c), Array.prototype.join.call(u8c, "-"));

// 3. TypedArray.from & TypedArray.of
const f1 = Int16Array.from([1, 2, 3], (x, i) => x * 10 + i);
const f2 = Uint8Array.from({ length: 3, 0: 5, 1: 6, 2: 7 });
const o1 = Float32Array.of(1.5, 2.5, 3.5);
console.log(f1.join(","), f2.join(","), o1.join(","));

// 4. Missing %TypedArray%.prototype methods & [Symbol.toStringTag]
const a = new Int32Array([10, 20, 30, 20, 40]);
console.log(Array.from(a.keys()).join(","));
console.log(Array.from(a.entries()).map(p => p[0] + ":" + p[1]).join(","));
console.log(a.every(x => x >= 10), a.every(x => x > 10));
console.log(a.some(x => x === 30), a.some(x => x === 99));
console.log(a.findIndex(x => x === 20), a.findLast(x => x < 35), a.findLastIndex(x => x === 20));
console.log(a.lastIndexOf(20), a.lastIndexOf(20, 2), a.lastIndexOf(99));
console.log(a.reduceRight((acc, v) => acc + "-" + v, "S"));
const cw = new Uint8Array([1, 2, 3, 4, 5]);
cw.copyWithin(2, 0, 3);
console.log(cw.join(","));
console.log(
  Object.prototype.toString.call(u8),
  Object.prototype.toString.call(u8c),
  Object.prototype.toString.call(Uint8Array.prototype)
);
"""),
    ("web_b2_utf16_eval_and_for_await_sync_promises", r"""
// 1. Direct eval, indirect eval, and new Function with 4-byte UTF-16 surrogate pairs & Latin-1 non-ASCII
const emoji = "\uD83D\uDE00"; // U+1F600 😀
function testDirectEval(x) {
  return eval("'" + emoji + ":' + x + ':é'");
}
const indirectEval = eval;
const fn = new Function("x", "return '" + emoji + ":' + x + ':é'");
const dRes = testDirectEval(1);
const iRes = indirectEval("'" + emoji + ":2:é'");
const fRes = fn(3);
console.log(dRes, dRes.length, dRes.codePointAt(0).toString(16));
console.log(iRes, iRes.length, iRes.codePointAt(0).toString(16));
console.log(fRes, fRes.length, fRes.codePointAt(0).toString(16));

// 2. for await over sync iterable yielding Promises (AsyncFromSyncIterator)
async function runForAwait() {
  const out = [];
  const items = [Promise.resolve(10), 20, Promise.resolve(30)];
  for await (const x of items) {
    out.push(x);
  }
  console.log("for-await:", out.join(","));
}
runForAwait();
"""),
    ("web_b2_escape_unescape_and_u32_keys", r"""
// 1. Annex B escape() and unescape()
console.log(escape("abc123@*_+-./"));
console.log(escape("hello world! %20"));
console.log(escape("\u0100\u1234"));
console.log(unescape("hello%20world%21%20%2520"));
console.log(unescape("%u0100%u1234%ZZ%u12G4"));
console.log(unescape(escape("café \u4E2D\u6587 100%")) === "café \u4E2D\u6587 100%");

// 2. Object.keys with >= 2^31 array-index keys (u32 -> i64 string formatting)
const bigIdx = { 3000000000: "a", 4294967294: "b", 1: "c", foo: "d" };
console.log(Object.keys(bigIdx).join(","));
"""),
    ("web_c1_regexp_unicode_and_prop_escapes", r"""
// 1. /u full code-point mode (astral dot, quantifiers, ranges, lone surrogates, \D)
console.log(
  /^.$/u.test("😀"),
  /^😀+$/u.test("😀😀"),
  /[😀-🙏]/u.test("😂"),
  /[😀-🙏]/u.test("a"),
  /\uD83D/u.test("😀"),
  /^\D$/u.test("😀"),
  /(?<=😀)x/u.test("😀x"),
  /\uD83D\uDE00/u.test("😀")
);

// 2. \p{...} and \P{...} Unicode Property Escapes
console.log(
  /^\p{Letter}+$/u.test("héllo"),
  /^\p{Lu}\p{Ll}+$/u.test("Hello"),
  /^\p{Nd}+$/u.test("123"),
  /^\p{gc=Lu}+$/u.test("ABC"),
  /^\p{General_Category=Decimal_Number}+$/u.test("456"),
  /[\P{ASCII}]/u.test("é"),
  /[\P{ASCII}]/u.test("a"),
  /[^\P{Letter}]/u.test("é"),
  /[^\P{Letter}]/u.test("5"),
  /\p{Emoji}/u.test("😀"),
  /\p/.test("p")
);

// 3. Invalid \p{...} under /u throws SyntaxError
let bogusErr = false;
try { new RegExp("\\p{Bogus}", "u"); } catch (e) { bogusErr = e instanceof SyntaxError; }
let unclosedErr = false;
try { new RegExp("\\p{Letter", "u"); } catch (e) { unclosedErr = e instanceof SyntaxError; }
let emptyErr = false;
try { new RegExp("\\p{}", "u"); } catch (e) { emptyErr = e instanceof SyntaxError; }
console.log(bogusErr, unclosedErr, emptyErr);

// 4. ES2025 RegExp.escape
console.log(RegExp.escape("foo.bar+1"));
console.log(RegExp.escape("1a^$\\.*+?()[]{}|/"));
console.log(RegExp.escape("\t\n\v\f\r -"));
console.log(RegExp.escape("😀"));
let escTypeErr = false;
try { RegExp.escape(123); } catch (e) { escTypeErr = e instanceof TypeError; }
console.log(escTypeErr);
"""),
    ("web_c1_regexp_well_known_symbols", r"""
// 1. Custom [Symbol.match], [Symbol.replace], [Symbol.search], [Symbol.split] + uncoerced numeric this
const customMatch = {
  [Symbol.match](target) { return [typeof target, target]; }
};
const customReplace = {
  [Symbol.replace](target, rep) { return typeof target + ":" + target + "->" + rep; }
};
const customSearch = {
  [Symbol.search](target) { return typeof target === "number" ? target + 1 : -1; }
};
const customSplit = {
  [Symbol.split](target, lim) { return [typeof target, target, lim]; }
};
console.log(String.prototype.match.call(42, customMatch).join(","));
console.log(String.prototype.replace.call(42, customReplace, "X"));
console.log(String.prototype.search.call(42, customSearch));
console.log(String.prototype.split.call(42, customSplit, 3).join(","));

// 2. Direct RegExp.prototype[Symbol.*].call
console.log(RegExp.prototype[Symbol.match].call(/a+/g, "baaaabaa").join(","));
console.log(RegExp.prototype[Symbol.replace].call(/(\w+)/g, "hi yo", "[$1]"));
console.log(RegExp.prototype[Symbol.search].call(/world/, "hello world"));
console.log(RegExp.prototype[Symbol.split].call(/[,;]/, "a,b;c").join("|"));
console.log(Array.from(RegExp.prototype[Symbol.matchAll].call(/(\d+)/g, "x1y22")).map(m => m[1]).join(","));

// 3. Overridden re.exec invoked by [Symbol.match], [Symbol.replace], [Symbol.search]
let execCalls = 0;
const fakeRe = /abc/;
fakeRe.exec = function(s) {
  execCalls++;
  if (execCalls === 1) {
    const r = ["CUSTOM"];
    r.index = 2;
    r.input = s;
    return r;
  }
  return null;
};
console.log("xxabc".match(fakeRe)[0], execCalls);
execCalls = 0;
console.log("xxabc".search(fakeRe), execCalls);
execCalls = 0;
console.log("xxCUSTOMyy".replace(fakeRe, "OK"), execCalls);
"""),
    ("web_c1_date_rfc2822_and_proto", r"""
// 1. RFC-2822, legacy formats, ISO calendar validation, and round-trips
const d = new Date("2026-12-14T12:00:00.000Z");
console.log(
  Date.parse("Mon, 14 Dec 2026 12:00:00 GMT") === d.getTime(),
  Date.parse(d.toUTCString()) === d.getTime(),
  Date.parse(d.toString()) === d.getTime(),
  Date.parse("14 Dec 2026 12:00:00 +0000") === d.getTime(),
  Date.parse("Mon, 14 Dec 2026 14:30:00 +0230") === d.getTime(),
  Date.parse("Mon, 14 Dec 2026 07:00:00 EST") === d.getTime(),
  !Number.isNaN(Date.parse("Dec 14, 2026")),
  !Number.isNaN(Date.parse("2026/12/14")),
  !Number.isNaN(Date.parse("12/14/2026")),
  Number.isNaN(Date.parse("2026-02-32")),
  Number.isNaN(Date.parse("not-a-date"))
);

// 2. Date.prototype completeness & toGMTString === toUTCString
console.log(
  Date.prototype.toGMTString === Date.prototype.toUTCString,
  typeof d.toDateString() === "string" && d.toDateString().includes("2026"),
  typeof d.toTimeString() === "string" && d.toTimeString().includes(":"),
  typeof d.toLocaleString() === "string",
  typeof d.toLocaleDateString() === "string",
  typeof d.toLocaleTimeString() === "string",
  new Date(NaN).toDateString() === "Invalid Date",
  new Date(NaN).toTimeString() === "Invalid Date"
);

// 3. Date.prototype[Symbol.toPrimitive]
const tpDesc = Object.getOwnPropertyDescriptor(Date.prototype, Symbol.toPrimitive);
console.log(tpDesc.writable, tpDesc.enumerable, tpDesc.configurable, tpDesc.value.length, tpDesc.value.name);
console.log(
  d[Symbol.toPrimitive]("number") === d.getTime(),
  d[Symbol.toPrimitive]("default") === d.toString(),
  d[Symbol.toPrimitive]("string") === d.toString()
);
let badHintErr = false;
try { d[Symbol.toPrimitive]("bogus"); } catch (e) { badHintErr = e instanceof TypeError; }
let primThisErr = false;
try { Date.prototype[Symbol.toPrimitive].call(123, "number"); } catch (e) { primThisErr = e instanceof TypeError; }
console.log(badHintErr, primThisErr);

// 4. Deleting Date.prototype[Symbol.toPrimitive] makes default hint fall back to "number"
const savedTp = Date.prototype[Symbol.toPrimitive];
delete Date.prototype[Symbol.toPrimitive];
console.log(typeof (d + 1), (d + 1) === d.getTime() + 1);
Object.defineProperty(Date.prototype, Symbol.toPrimitive, { value: savedTp, configurable: true });
"""),

    # ---- Milestone C2: Timers & WHATWG Web Platform Core Globals ----
    ("web_c2_timers_and_microtask_order", r"""
const events = [];
const cancelled = setTimeout(() => events.push("BAD_CANCELLED"), 0);
clearTimeout(cancelled);
clearTimeout(999999);
clearInterval(null);

setTimeout((a, b) => {
  events.push("t0:" + a + ":" + b);
}, 0, "hello", 42);

queueMicrotask(() => events.push("micro1"));
Promise.resolve().then(() => events.push("micro2"));

let ticks = 0;
const iv = setInterval((tag) => {
  ticks++;
  events.push("iv:" + tag + ":" + ticks);
  if (ticks >= 3) clearTimeout(iv); // cross-cancel setInterval with clearTimeout!
}, 2, "x");

async function runAsync() {
  await new Promise(r => setTimeout(r, 15));
  events.push("after_sleep");
  console.log(events.join("|"));
}
runAsync();
"""),

    ("web_c2_atob_btoa_and_text_codec", r"""
// btoa / atob
console.log(btoa("Hello, World!"), atob("SGVsbG8sIFdvcmxkIQ=="));
console.log(atob("  SGVs\tbG8\n"), atob("YQ"), atob("YWI"));
let btoaErr = "";
try { btoa("\u2603"); } catch (e) { btoaErr = e.name; }
let atobErr1 = "";
try { atob("a"); } catch (e) { atobErr1 = e.name; }
let atobErr2 = "";
try { atob("!!!!"); } catch (e) { atobErr2 = e.name; }
console.log(btoaErr, atobErr1, atobErr2);

// TextEncoder
const te = new TextEncoder();
console.log(te.encoding);
const enc1 = te.encode("A\u00E9\u20AC\uD83D\uDE00");
console.log(Array.from(enc1).join(","));
// Lone surrogate -> U+FFFD (239,191,189)
const encLone = te.encode("x\uD800y");
console.log(Array.from(encLone).join(","));

// encodeInto with subarray byteOffset & astral boundary (cannot split 4-byte emoji)
const backing = new Uint8Array(10);
const sub = backing.subarray(2, 7); // length 5
const r1 = te.encodeInto("ab\uD83D\uDE00", sub);
console.log(r1.read, r1.written, Array.from(backing).join(","));
const sub2 = backing.subarray(1, 7); // length 6
const r2 = te.encodeInto("ab\uD83D\uDE00", sub2);
console.log(r2.read, r2.written, Array.from(sub2).join(","));

// TextDecoder
const td = new TextDecoder();
console.log(td.encoding, td.fatal, td.ignoreBOM);
console.log(td.decode(enc1));
// Leading BOM stripped by default, kept with ignoreBOM: true
const withBom = new Uint8Array([0xEF, 0xBB, 0xBF, 0x68, 0x69]);
console.log(td.decode(withBom), td.decode(withBom).length);
const tdKeepBom = new TextDecoder("utf-8", { ignoreBOM: true });
console.log(tdKeepBom.decode(withBom).charCodeAt(0) === 0xFEFF, tdKeepBom.decode(withBom).length);
// Invalid UTF-8: replacement vs fatal
const badUtf8 = new Uint8Array([0x61, 0xFF, 0x62]);
console.log(td.decode(badUtf8).charCodeAt(1) === 0xFFFD);
const tdFatal = new TextDecoder("utf-8", { fatal: true });
let fatalErr = false;
try { tdFatal.decode(badUtf8); } catch (e) { fatalErr = e instanceof TypeError; }
console.log(fatalErr);
"""),

    ("web_c2_url_and_search_params", r"""
const u = new URL("https://user:pass@Example.COM:443/a/b/../c?x=1&y=hello+world#sec");
console.log(u.protocol, u.username, u.password, u.hostname, u.port, u.host);
console.log(u.origin, u.pathname, u.search, u.hash);
console.log(u.href, u.toString() === u.href, u.toJSON() === u.href);

// Relative resolution
const rel = new URL("../d?z=9", u);
console.log(rel.href, rel.pathname, rel.search);

// Live bidirectional sync & identity
const sp = u.searchParams;
console.log(u.searchParams === sp, sp.get("x"), sp.get("y"));
sp.append("k", "a b");
console.log(u.search, u.href);
u.search = "?p=2&p=1&a=9";
console.log(u.searchParams === sp, sp.getAll("p").join(","), sp.size);
sp.sort();
console.log(sp.toString(), u.search);
sp.delete("p");
console.log(sp.toString(), u.search);

// Static URL.canParse & URL.parse
console.log(URL.canParse("https://ok.example/path"), URL.canParse("not a url"), URL.canParse("/rel", "https://ok.example"));
console.log(URL.parse("not a url"), URL.parse("/rel", "https://ok.example").href);

// URLSearchParams init variants & iteration
const sp2 = new URLSearchParams([["b", "2"], ["a", "1"], ["b", "3"]]);
const sp3 = new URLSearchParams({ foo: "bar baz", num: 7 });
console.log([...sp2].map(p => p[0] + "=" + p[1]).join(";"));
console.log(sp3.toString(), sp3.has("foo"), sp3.get("foo"));
"""),

    ("web_c2_structured_clone_perf_crypto", r"""
// structuredClone: primitives, Date, RegExp, Map, Set, ArrayBuffer/TypedArray shared views, cycles
const ab = new ArrayBuffer(8);
const v1 = new Uint8Array(ab, 0, 4);
const v2 = new Uint8Array(ab, 4, 4);
v1[0] = 11; v2[0] = 22;

const re = /abc/gi;
re.lastIndex = 5;
const orig = {
  n: 42,
  bi: 12345678901234567890n,
  d: new Date(1700000000000),
  re,
  m: new Map([["k", { v: 1 }]]),
  s: new Set([10, 20]),
  a: [1, 2, 3],
  v1,
  v2,
};
orig.self = orig;

const cl = structuredClone(orig);
console.log(cl !== orig, cl.self === cl, cl.n, cl.bi === 12345678901234567890n, cl.bi.toString());
console.log(cl.d !== orig.d, cl.d.getTime() === 1700000000000);
console.log(cl.re !== orig.re, cl.re.source, cl.re.flags, cl.re.lastIndex);
console.log(cl.m !== orig.m, cl.m.get("k") !== orig.m.get("k"), cl.m.get("k").v);
console.log(cl.s !== orig.s, cl.s.has(10), cl.s.has(20), cl.s.size);
console.log(cl.v1.buffer !== ab, cl.v1.buffer === cl.v2.buffer, cl.v1[0], cl.v2[0]);

let fnErr = "";
try { structuredClone(() => {}); } catch (e) { fnErr = e.name; }
let symErr = "";
try { structuredClone(Symbol("s")); } catch (e) { symErr = e.name; }
console.log(fnErr, symErr);

// performance.now()
const t0 = performance.now();
const t1 = performance.now();
console.log(typeof t0 === "number", t0 >= 0, t1 >= t0);

// crypto.getRandomValues & crypto.randomUUID
const rnd = new Uint8Array(16);
const ret = crypto.getRandomValues(rnd);
console.log(ret === rnd, rnd.length === 16);
let floatErr = "";
try { crypto.getRandomValues(new Float32Array(4)); } catch (e) { floatErr = e.name; }
let quotaErr = "";
try { crypto.getRandomValues(new Uint8Array(65537)); } catch (e) { quotaErr = e.name; }
console.log(floatErr, quotaErr);

const u1 = crypto.randomUUID();
const u2 = crypto.randomUUID();
const uuidRe = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;
console.log(uuidRe.test(u1), uuidRe.test(u2), u1 !== u2);
"""),
    ("audit_web_rab_and_clone", r"""
// 1. Resizable ArrayBuffer shrunk views: TextDecoder, TextEncoder.encodeInto, crypto.getRandomValues, structuredClone
const rab = new ArrayBuffer(16, { maxByteLength: 32 });
const u8 = new Uint8Array(rab, 4, 8);
for (let i = 0; i < 8; i++) u8[i] = 65 + i;
const td = new TextDecoder();
console.log(td.decode(u8));
rab.resize(6); // u8 (offset 4, len 8 -> end 12 > 6) is now OOB!
console.log("td_oob", JSON.stringify(td.decode(u8)));
const encRes = new TextEncoder().encodeInto("hi", u8);
console.log("enc_oob", encRes.read, encRes.written);
let crErr = false;
try { crypto.getRandomValues(u8); } catch (e) { crErr = true; }
console.log("crypto_oob", crErr);
let scErr = false;
try { structuredClone(u8); } catch (e) { scErr = true; }
console.log("clone_oob", scErr);

// 2. URL & URLSearchParams GC stress
const sp = new URLSearchParams("b=2&a=1&c=3");
for (let i = 0; i < 120; i++) {
  sp.append("k" + i, "v" + i);
  const tmp = { x: "pad_" + i, arr: [i, i + 1, i + 2] };
  if (i % 10 === 0) sp.delete("k" + (i - 5));
}
sp.sort();
console.log(sp.get("a"), sp.get("b"), sp.get("c"), sp.has("k119"));

// 3. structuredClone GC stress + getter mutation on Map/Set/Object
const srcMap = new Map([[{ k: 1 }, [1, 2, 3]], [{ k: 2 }, { nested: "ok" }]]);
const srcSet = new Set(["x", "y", { z: 9 }]);
const mutObj = {
  get a() {
    for (let i = 0; i < 40; i++) ({ g: "gc_" + i });
    this.extra = 99;
    return "val_a";
  },
  m: srcMap,
  s: srcSet,
};
const cloned = structuredClone(mutObj);
console.log(cloned.a, cloned.m instanceof Map, cloned.m.size, cloned.s instanceof Set, cloned.s.size);
"""),
    ("audit_vm_gc_and_semantics", r"""
// 1. Proxy apply/construct & bound function GC stress
function targetFn(a, b, c) {
  return this.tag + ":" + a.v + ":" + b.v + ":" + c.v;
}
const pfn = new Proxy(targetFn, {
  apply(t, thisArg, args) {
    for (let i = 0; i < 60; i++) ({ junk: "p_" + i });
    return t.apply(thisArg, args);
  },
});
const bfn = pfn.bind({ tag: "B" }, { v: "x" });
let pRes = "";
for (let i = 0; i < 40; i++) {
  pRes = bfn({ v: "y" + i }, { v: "z" + i });
}
console.log(pRes);

// 2. for-of: throw in next() must NOT call return(); continue must NOT call return(); break/body throw MUST call return()
function makeIter(mode) {
  let retCalled = 0;
  let step = 0;
  return {
    get retCalled() { return retCalled; },
    [Symbol.iterator]() {
      return {
        next() {
          step++;
          if (mode === "next_throw" && step === 2) throw new Error("boom_next");
          if (step > 3) return { value: undefined, done: true };
          return { value: step, done: false };
        },
        return() {
          retCalled++;
          return { value: undefined, done: true };
        },
      };
    },
  };
}
const it1 = makeIter("next_throw");
let e1 = "";
try { for (const x of it1) {} } catch (e) { e1 = e.message; }
console.log("next_throw", e1, it1.retCalled);

const it2 = makeIter("ok");
let sum2 = 0;
for (const x of it2) { if (x === 2) continue; sum2 += x; }
console.log("continue", sum2, it2.retCalled);

const it3 = makeIter("ok");
for (const x of it3) { if (x === 2) break; }
console.log("break", it3.retCalled);

const it4 = makeIter("ok");
let e4 = "";
try { for (const x of it4) { if (x === 2) throw new Error("boom_body"); } } catch (e) { e4 = e.message; }
console.log("body_throw", e4, it4.retCalled);

// 3. Non-object iterator result throws TypeError across for-of, array spread, destructuring rest, yield*
const badIt = { [Symbol.iterator]() { return { next() { return 42; } }; } };
const badErrs = [];
try { for (const x of badIt) {} } catch (e) { badErrs.push(e.name); }
try { [...badIt]; } catch (e) { badErrs.push(e.name); }
try { const [...r] = badIt; } catch (e) { badErrs.push(e.name); }
try { function* g() { yield* badIt; } g().next(); } catch (e) { badErrs.push(e.name); }
console.log("bad_iter", badErrs.join(","));

// 4. Derived constructor super.x TDZ check before super()
class Base {
  constructor(a, b) { this.a = a; this.b = b; }
  greet() { return "hi"; }
}
class BadGet extends Base {
  constructor() { const v = super.greet; super(1, 2); }
}
class BadSet extends Base {
  constructor() { super.x = 1; super(1, 2); }
}
class GoodDerived extends Base {
  constructor(...args) { super(...args); }
  test() { return super.greet() + ":" + this.a + ":" + this.b; }
}
let sgErr = "", ssErr = "";
try { new BadGet(); } catch (e) { sgErr = e.name; }
try { new BadSet(); } catch (e) { ssErr = e.name; }
console.log("super_tdz", sgErr, ssErr, new GoodDerived("p", "q").test());

// 5. Abrupt exit out of finally (break / continue / return / throw) loop stress (no comp_stack leak!)
let finSum = 0;
for (let i = 0; i < 1500; i++) {
  try {
    finSum += 1;
  } finally {
    continue;
  }
}
let finThrow = 0;
for (let i = 0; i < 1500; i++) {
  try {
    try {
      finThrow += 1;
    } finally {
      throw 1;
    }
  } catch (e) {}
}
function finRet(n) {
  try {
    try { return -1; } finally { return n; }
  } finally {
    // normal exit
  }
}
console.log("fin_stress", finSum, finThrow, finRet(77));
"""),
    ("audit_regex_conformance", r"""
// 1. Character class range case-folding (no endpoint-folding false positives!)
console.log("cc_ci", /[0-Z]/ui.test("_"), /[0-Z]/ui.test("a"), /[0-Z]/i.test("_"), /[A-Z]/i.test("z"), /[0-Z]/ui.test("Z"));

// 2. Lookbehind anchors ($ and \b use full input, not sliced prefix!)
console.log("lb_anchor", /(?<=a$)b/.test("ab"), /(?<=a\b)b/.test("ab"), /(?<=a)b/.test("ab"), /(?<!a$)b/.test("ab"));

// 3. \u{...} brace escape gating (non-/u vs /u) and invalid /u syntax errors
console.log("u_non_u", /\u{3}/.test("uuu"), /\u{61}/u.test("a"));
const badU = ["\\u{xyz}", "\\u{}", "\\u{110000}", "\\u{61"];
const badURes = badU.map(p => {
  try { new RegExp(p, "u"); return "OK"; } catch (e) { return e.name; }
});
console.log("u_errs", badURes.join(","));

// 4. Named capture groups & backrefs
const m = /(?<first>\w+)-(?<second>\w+)-\k<first>/.exec("foo-bar-foo");
console.log("named", m ? (m.groups.first + ":" + m.groups.second) : "null");

// 5. /u backreference must not split surrogate pairs
console.log("u_backref_split", /(\uD83D)\1/u.exec("\uD83D\uD83D\uDE00") === null);
console.log("u_backref_pair", /(\uD83D\uDE00)\1/u.test("\uD83D\uDE00\uD83D\uDE00"));
"""),
    ("t262_d1_crashes_intrinsics_proxy_fn", r"""
// 1. Nested object destructuring inside array rest (previously SIGSEGV)
let length = "outer";
for (var [...{ 0: v, 1: w, 2: x, 3: y, length: z }] = [7, 8, 9]; false; ) {}
console.log("rest_dstr", v, w, x, y, z, length);

// 2. Promise.allSettled iterator close when Promise.resolve throws (previously infinite loop / SIGBUS)
let closeCnt = 0;
const infIter = {
  [Symbol.iterator]() {
    return {
      next() { return { value: 1, done: false }; },
      return() { closeCnt++; return { done: true }; },
    };
  },
};
const origResolve = Promise.resolve;
Promise.resolve = function() { throw new Error("stop"); };
const pRej = Promise.allSettled(infIter);
Promise.resolve = origResolve;
pRej.catch(e => console.log("prom_close", closeCnt, e.message));

// 3. %TypedArray% super-constructor & ordinary prototypes (previously SIGSEGV on TA.prototype.findIndex)
const TA = Object.getPrototypeOf(Int8Array);
const errs = [];
for (const fn of [
  () => new TA(4),
  () => TA.prototype.findIndex(),
  () => TA.prototype.reduce(),
  () => Map.prototype.get(1),
  () => Set.prototype.has(1),
]) {
  try { fn(); errs.push("NO"); } catch (e) { errs.push(e.name); }
}
console.log("ta_proto", TA.name, TA.length, Object.getPrototypeOf(Float64Array) === TA, TA[Symbol.species] === TA, Error.isError(Error.prototype), errs.join(","));

// 4. [Symbol.species] across all 7 constructors
console.log("species",
  Array[Symbol.species] === Array,
  ArrayBuffer[Symbol.species] === ArrayBuffer,
  Map[Symbol.species] === Map,
  Set[Symbol.species] === Set,
  RegExp[Symbol.species] === RegExp,
  Promise[Symbol.species] === Promise
);

// 5. Class method non-enumerability, fn .name inference, Function.prototype.caller poison pill, Proxy construct invariant
class K { m() {} get g() { return 1; } static sm() {} }
const arrow = () => {};
const [cls = class {}] = [];
let callerErr = "", proxyCtorErr = "";
try { Function.prototype.caller; } catch (e) { callerErr = e.name; }
try { new (new Proxy(function(){}, { construct() { return 42; } }))(); } catch (e) { proxyCtorErr = e.name; }
console.log("cls_fn_proxy",
  Object.getOwnPropertyDescriptor(K.prototype, "m").enumerable,
  Object.getOwnPropertyDescriptor(K.prototype, "g").enumerable,
  Object.getOwnPropertyDescriptor(K, "sm").enumerable,
  arrow.name, cls.name, callerErr, proxyCtorErr
);

// 6. RegExp duplicate named capture groups & General_Category sub-categories
console.log("re_d1",
  "axb".replaceAll(/(?<x>a)|(?<x>b)/g, "[$<x>]"),
  /^\p{Po}+$/u.test("!?.,"),
  /^\p{Sc}+$/u.test("$€"),
  /^\p{Hex_Digit}+$/u.test("09aF")
);
"""),
    ("audit_d_hardening", r"""
// #5: Top-level let/const visible to new Function and indirect eval
let topLet = 42;
const topConst = 7;
console.log("d5", new Function("return topLet + topConst")(), (0, eval)("topLet"));

// #2: Proxy.revocable revoked inside getPrototypeOf, isExtensible, preventExtensions, defineProperty, apply traps
const revRes = [];
{
  const r = Proxy.revocable({}, { getPrototypeOf(t) { r.revoke(); return Object.getPrototypeOf(t); } });
  revRes.push(Object.getPrototypeOf(r.proxy) === Object.prototype);
}
{
  const r = Proxy.revocable({}, { isExtensible(t) { r.revoke(); return Reflect.isExtensible(t); } });
  revRes.push(Object.isExtensible(r.proxy));
}
{
  const r = Proxy.revocable({}, { preventExtensions(t) { r.revoke(); return Reflect.preventExtensions(t); } });
  Object.preventExtensions(r.proxy);
  revRes.push(true);
}
{
  const r = Proxy.revocable({}, { defineProperty(t, k, d) { r.revoke(); return Reflect.defineProperty(t, k, d); } });
  Object.defineProperty(r.proxy, "a", { value: 1, configurable: true });
  revRes.push(true);
}
{
  const r = Proxy.revocable(function(x) { return x + 1; }, { apply(t, th, args) { r.revoke(); return Reflect.apply(t, th, args); } });
  revRes.push(r.proxy(41));
}
console.log("d2", revRes.join(","));

// #6: Computed class field keys referencing outer local binding
function f6() {
  let k = "foo";
  class C { [k] = 42; static [k] = 99; }
  return new C().foo + ":" + C.foo;
}
console.log("d6", f6());

// #7: Computed key evaluated only once with object rest destructuring
let idx = 0;
const { [idx++]: first, ...rest } = { 0: "zero", 1: "one" };
console.log("d7", idx, first, JSON.stringify(rest));

// #8: Class expression .name inference before static fields & static name field override
const C1 = class { static x = this.name; };
const C2 = class { static name = ""; };
console.log("d8", C1.x, JSON.stringify(C2.name));

// #9: Proxy defineProperty invariant on non-configurable/frozen target
let d9Err = "";
try {
  Object.defineProperty(new Proxy(Object.freeze({ x: 1 }), { defineProperty: () => true }), "x", { value: 2 });
} catch (e) { d9Err = e.name; }
console.log("d9", d9Err);

// #10: RegExp duplicate named groups in same alt, forward \k<name>, unknown \k<name>, parent GC unions
let reDupErr = "", reUnkErr = "";
try { new RegExp("(?<a>x)(?<a>y)"); } catch (e) { reDupErr = e.name; }
try { new RegExp("\\k<nope>", "u"); } catch (e) { reUnkErr = e.name; }
console.log("d10",
  reDupErr,
  reUnkErr,
  /(?:b\k<a>|(?<a>a))+/.test("aba"),
  /(?<a>x)|(?<a>y)/.test("y"),
  /\p{C}/u.test("\u{F0000}"),
  /\p{N}/u.test("\u3007")
);

// #1: Promise.allSettled GC stress loop
async function runD1() {
  const lens = [];
  for (const n of [300, 600, 1200]) {
    const arr = [];
    for (let i = 0; i < n; i++) arr.push(i % 2 === 0 ? Promise.resolve(i) : Promise.reject(i));
    const res = await Promise.allSettled(arr);
    lens.push(res.length);
  }
  console.log("d1", lens.join(","));
}
runD1();
"""),
    ("audit_e_hardening", r"""
// 1. vm_fast Array .length fast path must reject 6-code-unit UTF-16 property names
const arr = [10, 20, 30];
console.log("e1", arr.length, arr.\u656c\u676e\u6874aaa);

// 2. Array.prototype.push must respect numeric setters & non-writable inherited index props
let pushLog = "";
Object.defineProperty(Array.prototype, "0", { set(v) { pushLog += "A:" + v + ","; }, configurable: true });
[].push(42);
delete Array.prototype[0];
Object.defineProperty(Object.prototype, "0", { set(v) { pushLog += "O:" + v + ","; }, configurable: true });
[].push(99);
delete Object.prototype[0];
Object.defineProperty(Array.prototype, "0", { value: 1, writable: false, configurable: true });
let nwErr = "";
try { [].push(7); } catch (e) { nwErr = e.name; }
delete Array.prototype[0];
console.log("e2", pushLog, nwErr);

// 3. JSON.stringify must honor EnumerableOwnPropertyNames snapshot across compaction & attr mutation
const o2 = {
  a: { toJSON() { delete o2.a; delete o2.b; delete o2.c; delete o2.d; o2.z = 9; return 1; } },
  b: 2, c: 3, d: 4, e: 5, f: 6, g: 7, h: 8,
};
const o1 = {
  get a() { Object.defineProperty(this, "b", { enumerable: false }); return 1; },
  b: 2,
};
console.log("e3", JSON.stringify(o2), JSON.stringify(o1));
"""),
    ("f2_shapes_polyic_proto_epoch", r"""
// 1. 4-shape polymorphic property reads & writes
function polyRW(objs) {
  let sum = 0;
  for (let i = 0; i < 400; i++) {
    const o = objs[i & 3];
    sum += o.x + o.y;
    o.x = o.x + 1;
  }
  return sum;
}
const s4 = [
  { x: 1, y: 10 },
  { a: 0, x: 2, y: 20 },
  { a: 0, b: 0, x: 3, y: 30 },
  { a: 0, b: 0, c: 0, x: 4, y: 40 },
];
console.log("poly4", polyRW(s4), s4[0].x, s4[1].x, s4[2].x, s4[3].x);

// 2. Prototype method mutation invalidating proto_epoch (Foo.prototype & Array.prototype)
function Foo(v) { this.v = v; }
Foo.prototype.m = function() { return this.v + 1; };
function callM(f) { return f.m(); }
const fInst = new Foo(10);
let m1 = 0;
for (let i = 0; i < 20; i++) m1 += callM(fInst);
function mutateProto(p, fn) { p.m = fn; }
mutateProto(Foo.prototype, function() { return this.v + 100; });
let m2 = 0;
for (let i = 0; i < 20; i++) m2 += callM(fInst);

const origPush = Array.prototype.push;
function doPush(a, x) { return a.push(x); }
const pa = [];
for (let i = 0; i < 10; i++) doPush(pa, i);
let customPushes = 0;
Array.prototype.push = function(x) { customPushes += x; return -1; };
let pRet = 0;
for (let i = 0; i < 5; i++) pRet += doPush(pa, i + 1);
Array.prototype.push = origPush;
console.log("proto_epoch", m1, m2, pa.length, customPushes, pRet);

// 3. Subclasses sharing the same polymorphic call site with DIFFERENT inherited methods
class A { f() { return 1; } }
class B { f() { return 2; } }
class SubA extends A {}
function callF(x) { return x.f(); }
const abArr = [new A(), new B(), new SubA(), new B()];
let abSum = 0;
for (let i = 0; i < 40; i++) abSum += callF(abArr[i & 3]);
console.log("subclasses", abSum);

// 4. Shape invalidation: delete, freeze, defineProperty (non-writable / getter), setPrototypeOf
function getX(o) { return o.x; }
function setX(o, v) { "use strict"; o.x = v; }

const oDel = { x: 7, y: 8 };
for (let i = 0; i < 10; i++) getX(oDel);
delete oDel.x;
const delRes = getX(oDel);

const oFrz = { x: 11 };
for (let i = 0; i < 10; i++) setX(oFrz, 12);
Object.freeze(oFrz);
let frzErr = "";
try { setX(oFrz, 99); } catch (e) { frzErr = e.name; }

const oNW = { x: 21 };
for (let i = 0; i < 10; i++) setX(oNW, 22);
Object.defineProperty(oNW, "x", { writable: false });
let nwErr = "";
try { setX(oNW, 99); } catch (e) { nwErr = e.name; }

const oGet = { x: 31 };
for (let i = 0; i < 10; i++) getX(oGet);
let getCalls = 0;
Object.defineProperty(oGet, "x", { get() { getCalls++; return 777; } });
const getterRes = getX(oGet) + getX(oGet);

function getP(o) { return o.p; }
const p1 = { p: "one" };
const p2 = { p: "two" };
const oProto = Object.create(p1);
let prBefore = "";
for (let i = 0; i < 10; i++) prBefore = getP(oProto);
Object.setPrototypeOf(oProto, p2);
const prAfter = getP(oProto);
console.log("inval", delRes, oFrz.x, frzErr, oNW.x, nwErr, getterRes, getCalls, prBefore, prAfter);

// 5. Weak-string GC stress creating objects with dynamic keys across GC
let gcSum = 0;
for (let i = 0; i < 3000; i++) {
  const o = {};
  o["dyn_key_" + i] = i;
  o.fixed = i & 7;
  gcSum += o.fixed;
}
console.log("gc_stress", gcSum);
"""),
    ("t262_f4a_zero_crashes", r"""
// 1. Function.prototype direct call, .call(), .length, .name, and non-constructibility
let fpNewErr = "";
try { new Function.prototype(); } catch (e) { fpNewErr = e.name; }
console.log(
  "fp",
  Function.prototype(),
  Function.prototype(1, 2, 3),
  Function.prototype.call(null, 42),
  Function.prototype.apply(null, [1]),
  Function.prototype.length,
  JSON.stringify(Function.prototype.name),
  fpNewErr
);

// 2. Numeric & BigInt literal class methods, getters, setters, instance & static fields
let setLog = "";
class NumClass {
  get 0x10() { return 1; }
  set 0x10(v) { setLog += "hex:" + v + ","; }
  static 0b10() { return 2; }
  static get 0o10() { return 8; }
  0.5 = 3;
  static 1e2 = 4;
  get 1n() { return 5; }
  static 2n() { return 6; }
  3n = 7;
}
const nc = new NumClass();
nc[16] = 99;
console.log("nc", nc[16], NumClass[2](), NumClass[8], nc["0.5"], NumClass[100], nc["1"], NumClass["2"](), nc["3"], setLog);

// 3. Dynamic import() returns a Promise and cleanly rejects on missing module / bad specifier
const p1 = import("./nonexistent_espresso_test_mod.js");
const p2 = import(Symbol("bad"));
console.log("imp", p1 instanceof Promise, p2 instanceof Promise);
Promise.all([
  p1.then(() => "ok", e => e instanceof Error),
  p2.then(() => "ok", e => e instanceof TypeError),
]).then(r => console.log("impRes", r[0], r[1]));
"""),
    ("audit_f5_hardening", r"""
// 1. arr_set_length shape invalidation (sparse props deleted -> shape_id = 0) & proto_epoch bump
function getQux(o) { return o.qux; }
const a1 = [];
a1[100000] = 1; a1[100001] = 2; a1[100002] = 3; a1[100003] = 4; a1[100004] = 5;
a1.qux = 10;
const b1 = [];
b1[100000] = 1; b1[100001] = 2; b1[100002] = 3; b1[100003] = 4; b1[100004] = 5;
b1.qux = 20;
for (let i = 0; i < 10; i++) { getQux(a1); getQux(b1); }
a1.length = 0;
a1.extra = 99;
a1.qux = 42;
console.log("f5_arr_len", getQux(a1), getQux(b1));

// 2. JSON.stringify mid-serialization Object.prototype.toJSON mutation
let jsonRes = "";
try {
  const target = {
    a: { toJSON() { Object.prototype.toJSON = function() { return "MUTATED"; }; return 1; } },
    b: { x: 2 },
  };
  jsonRes = JSON.stringify(target);
} finally {
  delete Object.prototype.toJSON;
}
console.log("f5_json_tojson", jsonRes);

// 3. OP_OBJ_SET_PROTO: { __proto__: null } after warming {} toString IC + { __proto__: p } mutation invalidation
function getTS(o) { return typeof o.toString; }
const warmO = {};
for (let i = 0; i < 10; i++) getTS(warmO);
const nullProtoO = { __proto__: null };
const customP = { k: "v1" };
const litP = { __proto__: customP };
function getK(o) { return o.k; }
let kBefore = "";
for (let i = 0; i < 10; i++) kBefore = getK(litP);
customP.k = "v2";
const kAfter = getK(litP);
console.log("f5_set_proto", getTS(warmO), getTS(nullProtoO), kBefore, kAfter);

// 4. OP_CLASS_SETUP: class Sub extends Base where Base.prototype.m is mutated after warming IC
class BaseF5 { m() { return "base1"; } }
class SubF5 extends BaseF5 {}
function callMF5(x) { return x.m(); }
const subInst = new SubF5();
let bmBefore = "";
for (let i = 0; i < 10; i++) bmBefore = callMF5(subInst);
BaseF5.prototype.m = function() { return "base2"; };
const bmAfter = callMF5(subInst);
console.log("f5_class_ic", bmBefore, bmAfter);

// 5. OP_GET_PROP proto-IC array-index guard & Array .length on prototype chain guard
let idxRes = "", lenRes = "";
try {
  Array.prototype[0] = "PROTO0";
  function read0(a) { const { "0": x } = a; return x; }
  const emptyA = [];
  for (let i = 0; i < 10; i++) read0(emptyA);
  idxRes = read0(emptyA) + ":" + read0([42]);
} finally {
  delete Array.prototype[0];
}
try {
  Object.prototype.length = 99;
  function readLen(o) { return o.length; }
  const plain = {};
  for (let i = 0; i < 10; i++) readLen(plain);
  const subArr = Object.create([1, 2, 3]);
  lenRes = readLen(plain) + ":" + readLen(subArr);
} finally {
  delete Object.prototype.length;
}
console.log("f5_proto_ic_guards", idxRes, lenRes);

// 6. TypedArray.prototype.set detach inside offset.valueOf() -> TypeError (no SIGSEGV!)
let taErr1 = "", taErr2 = "";
try {
  const ta1 = new Uint8Array(4);
  const src1 = new Uint8Array([1, 2]);
  ta1.set(src1, { valueOf() { ta1.buffer.transfer(); return 0; } });
} catch (e) { taErr1 = e.name; }
try {
  const ta2 = new Uint8Array(4);
  ta2.set([1, 2], { valueOf() { ta2.buffer.transfer(); return 0; } });
} catch (e) { taErr2 = e.name; }
console.log("f5_ta_set_detach", taErr1, taErr2);
"""),
    ("audit_g6_hardening", r"""
// 1. TypedArray.prototype.slice overlapping same-buffer view via [Symbol.species] returning subarray
class OverlapU8 extends Uint8Array {
  static get [Symbol.species]() {
    return function(len) { return overlapView; };
  }
}
const overlapAb = new ArrayBuffer(8);
const overlapSrc = new OverlapU8(overlapAb, 2, 6);
overlapSrc.set([1, 2, 3, 4, 5, 6]);
const overlapView = new Uint8Array(overlapAb, 0, 6);
const overlapRes = overlapSrc.slice(0, 6);
console.log("g6_overlap", Array.from(overlapRes).join(","));

// 2. Resizable ArrayBuffer shrunk to 0: TypedArray slice / toReversed throw TypeError; ab.slice resizing in valueOf
let rErr1 = "", rErr2 = "", rErr3 = "";
const rab1 = new ArrayBuffer(16, { maxByteLength: 32 });
const rta1 = new Uint8Array(rab1, 4, 4);
rab1.resize(0);
try { rta1.slice(0, 4); } catch (e) { rErr1 = e.name; }
try { rta1.toReversed(); } catch (e) { rErr2 = e.name; }
const rab2 = new ArrayBuffer(16, { maxByteLength: 32 });
try {
  const sl = rab2.slice({ valueOf() { rab2.resize(0); return 0; } });
  rErr3 = "len:" + sl.byteLength;
} catch (e) { rErr3 = e.name; }
console.log("g6_resize", rErr1, rErr2, rErr3);

// 3. Iterator.prototype.chunks > 65536 (no SIGSEGV!)
if (typeof Iterator !== "undefined" && typeof Iterator.prototype.chunks === "function") {
  const ch = (function*() { for (let i = 0; i < 70000; i++) yield i; })().chunks(70000).next().value;
  if (ch.length !== 70000 || ch[0] !== 0 || ch[69999] !== 69999) throw new Error("chunks_mismatch");
}
console.log("g6_chunks_ok");

// 4. Promise.prototype.then custom [Symbol.species] getter called TWICE across two p.then() calls
const origSpecies = Object.getOwnPropertyDescriptor(Promise, Symbol.species);
let spCnt = 0;
try {
  Object.defineProperty(Promise, Symbol.species, {
    get() { spCnt++; return Promise; },
    configurable: true,
  });
  const p = Promise.resolve(1);
  p.then(() => {});
  p.then(() => {});
} finally {
  Object.defineProperty(Promise, Symbol.species, origSpecies);
}
console.log("g6_species_cnt", spCnt);

// 5. Array.fromAsync GC stress ([100, 1000, 2500])
(async () => {
  const lens = [];
  for (const n of [100, 1000, 2500]) {
    async function* gen() {
      for (let i = 0; i < n; i++) yield i;
    }
    const a = await Array.fromAsync(gen());
    lens.push(a.length + ":" + a[a.length - 1]);
  }
  console.log("g6_from_async", lens.join(","));
})();
"""),

    ("h1_inline_str_lazy_fn_json", r"""
// 1. Inline short Latin-1 strings (len 0, 1, 48, 49, concat, UTF-8 Latin-1, GC stress)
const s0 = "".slice(0);
const s1 = "a" + "";
const s48 = "a".repeat(24) + "b".repeat(24);
const s49 = "a".repeat(24) + "b".repeat(25);
const u48 = "\u00e9".repeat(48);
const u49 = "\u00e9".repeat(49);
let gcSum = 0;
for (let i = 0; i < 4000; i++) {
  const k = "k" + i;
  const k48 = "x".repeat(44) + (i % 10000);
  const k49 = "y".repeat(45) + (i % 10000);
  gcSum += k.length + k48.length + k49.length;
}
console.log("h1_str", s0.length, s1, s48.length, s48[0], s48[47], s49.length, s49[48], u48.length, u48.charCodeAt(47), u49.length, gcSum);

// 2. Lazy arrow/method .length & .name
const arrOwnNames = Object.getOwnPropertyNames(() => {}).join(",");
const peFn = Object.preventExtensions((a, b, c) => {});
const namedArrow = (a, b) => {};
const descLen = Object.getOwnPropertyDescriptor(x => x, "length");
async function asyncFn(a, b, c) {}
const fnList = [() => 1, (a) => a, (a, b) => a + b, (a, b, c) => a + b + c];
let icLens = [];
for (let i = 0; i < 20; i++) {
  icLens.push(fnList[i % 4].length);
}
const delFn = (a, b) => {};
const hasBefore = "length" in (() => {});
const delOk = delete delFn.length;
console.log("h1_fn",
  arrOwnNames,
  peFn.length, peFn.name, Object.isExtensible(peFn),
  namedArrow.name, namedArrow.length,
  descLen.value, descLen.writable, descLen.enumerable, descLen.configurable,
  Object.getOwnPropertyNames(asyncFn).join(","), asyncFn.name, asyncFn.length,
  hasBefore, delOk, delFn.length,
  icLens.slice(0, 8).join(",")
);

// 3. JSON.parse duplicate keys, __proto__, >16 keys, dense arrays, stringify shape mutation
const dup = JSON.parse('{"a":1,"b":2,"a":3,"b":4,"c":5}');
const protoObj = JSON.parse('{"__proto__":{"polluted":1},"x":2}');
const bigObj = {};
for (let i = 0; i < 25; i++) bigObj["k" + i] = i * 2;
const bigParsed = JSON.parse(JSON.stringify(bigObj));
const bigArr = [];
for (let i = 0; i < 120; i++) bigArr.push(i);
const arrParsed = JSON.parse(JSON.stringify(bigArr));

// Stringify child toJSON shape mutation (delete + redefine accessor + mutate value)
const mutDel = {
  a: { toJSON() { delete mutDel.b; mutDel.c = 99; return 1; } },
  b: 2,
  c: 3
};
const mutAcc = {
  a: { toJSON() { Object.defineProperty(mutAcc, "b", { get() { return 42; }, enumerable: true, configurable: true }); return 10; } },
  b: 20
};
console.log("h1_json",
  JSON.stringify(dup),
  Object.getPrototypeOf(protoObj) === Object.prototype,
  Object.prototype.hasOwnProperty.call(protoObj, "__proto__"),
  protoObj.__proto__.polluted,
  protoObj.x,
  Object.keys(bigParsed).length, bigParsed.k0, bigParsed.k24,
  arrParsed.length, arrParsed[0], arrParsed[119],
  JSON.stringify(mutDel),
  JSON.stringify(mutAcc)
);
"""),
    ("h2_jit_callbacks_native_reentrancy", r"""
// 1. Nested JIT -> Array.prototype.map(cb) -> JIT -> native exception caught by outer try/catch
function innerHelper(x) {
  if (x === 75) {
    // Throw a native exception from inside nested JIT callback!
    JSON.parse("{bad");
  }
  return x * 2 + 1;
}
function runMap(arr) {
  return arr.map(function cb(v) { return innerHelper(v); });
}
const smallArr = [];
for (let i = 0; i < 60; i++) smallArr.push(i);
let okSum = 0;
for (let r = 0; r < 5; r++) {
  const mapped = runMap(smallArr);
  okSum += mapped[59];
}
const boomArr = [];
for (let i = 0; i < 80; i++) boomArr.push(i);
let caughtName = "none";
try {
  runMap(boomArr);
} catch (e) {
  caughtName = e.name;
}
console.log("nested_exc", okSum, caughtName);

// 2. Top-level OSR + OP_SET_VAR fast path + const assignment TypeError
let s = 0;
for (let i = 0; i < 2000; i++) s += i;
const c = 1;
let constErr = "none";
try { c = 2; } catch (e) { constErr = e.name; }
console.log("set_var", s, c, constErr);

// 3. Top-level Map.set + JIT OP_ADD str_concat_i32 + JIT CLS_NATIVE_FN
let m = new Map();
for (let i = 0; i < 500; i++) m.set("k" + i, i);
console.log("map_str", m.size, m.get("k0"), m.get("k250"), m.get("k499"));

// 4. Self-recursive JIT fib + ENV_SLOT_COUNT invalidation + global fib rebinding
function fib(n) {
  if (n < 2) return n;
  return fib(n - 1) + fib(n - 2);
}
const f12 = fib(12);
function readFib(x) { return fib(x); }
let beforeEval = 0;
for (let i = 0; i < 60; i++) beforeEval = readFib(6);
eval("let _h2_shadow_bump = 123;");
const afterBump = readFib(6);
fib = () => 999;
const afterRebind = readFib(6);
console.log("fib_eval", f12, beforeEval, afterBump, afterRebind);

// 5. new Foo() on a previously-JITted ES5 function (verifies fr.flags == 0 guard!)
function Foo(a) {
  this.x = a + 10;
  return 42; // primitive return in constructor must be ignored -> returns `this`!
}
let plainRes = 0;
const dummy = { x: 0 };
for (let i = 0; i < 80; i++) plainRes = Foo.call(dummy, i);
const inst = new Foo(5);
console.log("ctor_guard", plainRes, dummy.x, typeof inst, inst instanceof Foo, inst.x);
"""),
    ("i2_inobject_slots_and_shapes", r"""
// 1. 1..12 properties (inline slots 0..7 -> spill at 9th prop) + hot IC/JIT loops
function makeObj(n) {
  const o = {};
  for (let i = 0; i < n; i++) o["p" + i] = i * 10 + 1;
  return o;
}
function sumInline(o) {
  return o.a + o.b + o.c + o.d + o.e + o.f + o.g + o.h;
}
function bumpInline(o, delta) {
  o.a = o.a + delta;
  o.h = o.h + delta;
  return o.a + o.h;
}
const o8 = { a: 1, b: 2, c: 3, d: 4, e: 5, f: 6, g: 7, h: 8 };
let s8 = 0;
for (let i = 0; i < 80; i++) s8 = sumInline(o8);
let b8 = 0;
for (let i = 0; i < 80; i++) b8 = bumpInline(o8, 1);
const o12 = makeObj(12);
console.log("inline8", s8, b8, Object.keys(o8).join(","), Object.keys(o12).length, o12.p0, o12.p7, o12.p8, o12.p11);

// Spill via 9th property after warming IC on 8-prop shape!
o8.extra9 = 999;
console.log("spill9", sumInline(o8), o8.extra9, Object.keys(o8).length);

// 2. delete spilling (non-existent key vs existing key)
const dObj = { x: 10, y: 20, z: 30 };
delete dObj.nope;
console.log("del_noop", dObj.x, dObj.y, dObj.z, Object.keys(dObj).join(","));
delete dObj.y;
console.log("del_real", dObj.x, dObj.y, dObj.z, "y" in dObj, Object.keys(dObj).join(","));

// 3. Object.freeze spilling
const fObj = { k1: 1, k2: 2, k3: 3 };
Object.freeze(fObj);
fObj.k1 = 99;
fObj.k4 = 4;
console.log("freeze", Object.isFrozen(fObj), fObj.k1, fObj.k2, fObj.k3, fObj.k4);

// 4. Object.defineProperty non-writable & accessor spilling
const dp1 = { a: 1, b: 2 };
Object.defineProperty(dp1, "a", { writable: false });
dp1.a = 42;
const dp2 = { x: 5 };
let backing = 7;
Object.defineProperty(dp2, "y", { get() { return backing; }, set(v) { backing = v * 2; }, enumerable: true, configurable: true });
dp2.y = 10;
console.log("defprop", dp1.a, dp1.b, dp2.x, dp2.y, Object.keys(dp2).join(","));

// 5. Object.create(inlineObj) prototype spilling
const protoInline = { base: 100, tag: "P" };
const child = Object.create(protoInline);
child.own = 23;
protoInline.base = 200;
console.log("proto_spill", child.base, child.tag, child.own, Object.getPrototypeOf(child) === protoInline);

// 6. JSON.parse / JSON.stringify: 0/5/12 keys, duplicate keys, __proto__, Symbol, child toJSON mutation
const j0 = JSON.parse("{}");
const j5 = JSON.parse('{"a":1,"b":2,"c":3,"d":4,"e":5,"b":22}');
const j12 = JSON.parse('{"k0":0,"k1":1,"k2":2,"k3":3,"k4":4,"k5":5,"k6":6,"k7":7,"k8":8,"k9":9,"k10":10,"k11":11}');
const jProto = JSON.parse('{"__proto__":{"polluted":1},"ok":true}');
console.log("json_basic", JSON.stringify(j0), JSON.stringify(j5), JSON.stringify(j12), Object.getPrototypeOf(jProto) === Object.prototype, jProto["__proto__"].polluted, JSON.stringify(jProto));

const sym = Symbol("hidden");
const withSym = { a: 1, [sym]: 2, b: 3 };
console.log("json_sym", JSON.stringify(withSym));

const mutParent = {
  first: { toJSON() { mutParent.second = 999; mutParent.p3 = 3; mutParent.p4 = 4; mutParent.p5 = 5; mutParent.p6 = 6; mutParent.p7 = 7; mutParent.p8 = 8; mutParent.p9 = 9; return "M"; } },
  second: 2
};
console.log("json_mut", JSON.stringify(mutParent));

// 7. GC stress: sweep thousands of unused interned keys while keeping live inline object keys alive!
const liveObjs = [];
for (let i = 0; i < 40; i++) {
  const o = {};
  o["liveA_" + i] = i;
  o["liveB_" + i] = i * 2;
  o["liveC_" + i] = "v" + i;
  liveObjs.push(o);
}
for (let i = 0; i < 4000; i++) {
  const tmp = {};
  tmp["dead_" + i] = i;
  tmp["dead2_" + i] = "x" + i;
}
let okLive = 0;
for (let i = 0; i < 40; i++) {
  const o = liveObjs[i];
  if (o["liveA_" + i] === i && o["liveB_" + i] === i * 2 && o["liveC_" + i] === "v" + i) okLive++;
}
console.log("gc_live", okLive);
"""),
    ("i3_lazy_frame_self_recursion", r"""
// 1. Classic fib(28) + nested caller wrap(x) (compiled to lazy-frame .self_entry)
function fib(n) {
  if (n < 2) return n;
  return fib(n - 1) + fib(n - 2);
}
function wrap(x) {
  return fib(x) + 1;
}
console.log("fib28", fib(28));
let wrapSum = 0;
for (let i = 0; i < 60; i++) wrapSum += wrap(10);
console.log("wrap", wrap(20), wrapSum);

// 2. i32 overflow at root & deep inside lazy-frame stack (proves bottom-up materialization!)
function fibOvf(n) {
  if (n <= 2) return 1000000000;
  return fibOvf(n - 1) + fibOvf(n - 2);
}
function sumBig(n) {
  if (n <= 0) return 2147483640;
  return 1 + sumBig(n - 1);
}
for (let i = 0; i < 50; i++) { fibOvf(2); sumBig(2); }
console.log("ovf", fibOvf(4), fibOvf(10), sumBig(20));

// 3. Outer +0 wrapper guards: non-i32 arg, missing arg, constructor call (new fib)
let fibUndefErr = "";
try { fib(); } catch (e) { fibUndefErr = e.name; }
console.log("guards", fib(1.5), fib("1"), fibUndefErr, typeof new fib(5));

// 4. Global rebinding guard: origFib(10) after fib = () => 999
const origFib = fib;
fib = () => 999;
console.log("rebind", origFib(10), origFib(1));
fib = origFib;

// 5. Depth > 256 native cap: unwinds at 256, resumes in vm_fast.asm + re-enters JIT cleanly
function sum(n) {
  return n <= 0 ? 0 : n + sum(n - 1);
}
for (let i = 0; i < 40; i++) sum(5);
console.log("sum300", sum(300), sum(600));

// 6. Infinite self-recursion -> RangeError at max_call_depth (16,384)
function inf(n) {
  return inf(n + 1);
}
let infErr = "";
try { inf(0); } catch (e) { infErr = e.name; }
console.log("inf", infErr);
"""),
    ("audit_i4_hardening", r"""
// 1. Multi-reaction Promise GC stress during _prom_trigger_reactions
let resFn;
{
  let p = new Promise(r => { resFn = r; });
  p.then(() => {});
  p.then((function(k) { return v => { console.log("p_ok:" + v + k.a); }; })({ a: ":live" }));
}
for (let i = 0; i < 3000; i++) ({ x: i });
resFn("hello");
let junk = [];
for (let i = 0; i < 500; i++) junk.push(new Uint8Array(40).fill(0x41));

// 2. Self-recursive extra arg > param_count must NOT overwrite local var slot
function extraArg(n) {
  var x;
  if (n <= 0) return x;
  return extraArg(n - 1, 999);
}
for (let i = 0; i < 50; i++) extraArg(2);
console.log("extra", extraArg(2));

// 3. Promise subclassing with inline-slot custom prototype + warmed PropIC
function getThen(x) { return x.then; }
for (let i = 0; i < 10; i++) getThen(new Promise(() => {}));
const myProto = { then() { return 42; } };
function Sub() {}
Sub.prototype = myProto;
const subP = Reflect.construct(Promise, [() => {}], Sub);
console.log("sub_then", getThen(subP)());

// 4. Non-recursive helper calling another global must NOT hit pure-self deopt storm
function targetG(x) { return x * 2; }
function helperH(x) { return targetG(x + 1); }
let hSum = 0;
for (let i = 0; i < 100; i++) hSum += helperH(i);
console.log("helper_h", hSum);
"""),
    ("hr_perf_now_and_timers", r"""
const t0 = performance.now();
const origin = performance.timeOrigin;
let prev = t0;
let monotonic = true;
let sawFrac = false;
let sink = 0;
for (let i = 0; i < 2000; i++) {
  for (let j = 0; j < 200; j++) sink += (j ^ i) & 7;
  const cur = performance.now();
  if (cur < prev) monotonic = false;
  if (Math.floor(cur) !== cur) sawFrac = true;
  prev = cur;
  if (sawFrac && i >= 20) break;
}
console.log(
  typeof t0,
  t0 >= 0,
  prev >= t0,
  monotonic,
  typeof origin,
  origin > 1500000000000,
  sawFrac,
  sink >= 0
);

const log = [];
const cancelled = setTimeout(() => log.push("BAD"), 0);
clearTimeout(cancelled);
setTimeout((v) => log.push("t0:" + v), 0, "a");
setTimeout((v) => log.push("t8:" + v), 8, "b");
let ticks = 0;
const iv = setInterval(() => {
  ticks++;
  log.push("iv:" + ticks);
  if (ticks >= 2) {
    clearInterval(iv);
    console.log(log.join(","));
  }
}, 5);
"""),
    ("array_hof_jit_edge_cases", r"""
// 1. Sparse arrays with holes + trailing hole (small and >32 length to trigger JIT batch)
const sp = [1, , 3];
console.log("sp_map", sp.map(x => x * 2).join(","), sp.map(x => x * 2).length, 1 in sp.map(x => x * 2));
console.log("sp_flt", sp.filter(() => true).join(","));
console.log("sp_red", sp.reduce((a, b) => a + b, 0));
const tr = [10, , ];
console.log("tr_len", tr.map(x => x).length, 1 in tr.map(x => x));
const spBig = [];
for (let i = 0; i < 60; i++) if (i % 7 !== 3) spBig[i] = i;
spBig.length = 64;
const spBigMap = spBig.map(x => x + 1);
console.log("spBig", spBigMap.length, 3 in spBigMap, 63 in spBigMap, spBig.filter(x => (x & 1) === 0).length, spBig.reduce((a, b) => a + b, 0));

// 2. Callbacks with 0 params, 1 param + uninitialized local, default params, rest params, float deopts
const a64 = [];
for (let i = 0; i < 64; i++) a64.push(i);
console.log("zero_p", a64.map(() => 1).reduce((a, b) => a + b, 0));
const uninitRes = a64.map(x => { var y; if (x === 0) y = 99; return y; });
console.log("uninit", uninitRes[0], uninitRes[1], uninitRes[63]);
console.log("def_p", a64.map((x = 1) => x + 2).reduce((a, b) => a + b, 0));
console.log("rest_p", a64.map((...a) => a.length).reduce((a, b) => a + b, 0));
const flts = [];
for (let i = 0; i < 100; i++) flts.push(i + 0.5);
console.log("flt_deopt", flts.map(x => x * 2).reduce((a, b) => a + b, 0));

// 3. filter callback returning strings/floats/objects and mutating arr[k] during callback (kValue captured before call!)
const vals = [0, 1, 2, 3, 4, 5, 6, 7];
const retVals = ["", "x", 0, -0, NaN, {}, false, true];
const bigIdx = [];
for (let i = 0; i < 48; i++) bigIdx.push(i);
const fltMixed = bigIdx.filter(i => retVals[i % 8]);
console.log("flt_mixed", fltMixed.length, fltMixed[0], fltMixed[1], fltMixed[2]);
const mut = [];
for (let i = 0; i < 48; i++) mut.push(i + 10);
const mutFlt = mut.filter((v, i, arr) => { arr[i] = 9999; return (v & 1) === 0; });
console.log("flt_mut", mutFlt.length, mutFlt[0], mutFlt[1], mut[0]);

// 4. Sloppy thisArg primitive boxing
const boxed = [1, 2].map(function() { return this; }, 42);
console.log("boxed", typeof boxed[0], Number(boxed[0]), boxed[0] !== boxed[1]);
const boxed40 = [];
for (let i = 0; i < 40; i++) boxed40.push(i);
const b40 = boxed40.map(function() { return this; }, 7);
console.log("boxed40", b40[0] !== b40[1], Number(b40[39]));

// 5. Exceptions thrown mid-loop & nested HOFs
let caught = "";
try {
  a64.forEach(x => { if (x === 40) throw new Error("mid40"); });
} catch (e) {
  caught = e.message;
}
console.log("exc", caught);
const nested = a64.map(x => [x, x + 1, x + 2].reduce((a, b) => a + b, 0));
console.log("nested", nested[0], nested[63]);

// 6. Large 50k filter / map / reduce / forEach
const big = [];
for (let i = 0; i < 50000; i++) big.push(i);
let feSum = 0;
big.forEach(x => { feSum += (x & 3); });
const mapped = big.map(x => x * 2 + 1);
const filtered = mapped.filter(x => (x & 7) === 3);
const reduced = filtered.reduce((a, b) => a + b, 0);
console.log("big50k", feSum, mapped.length, mapped[49999], filtered.length, reduced);
"""),
    ("jit_peephole_edge_cases", """
// 1. Forward/backward jump targets & nullish coalescing (OP_JMP_NULLISH) around fused ops
function jumpInterior(n) {
  let s = 0;
  let a = 11, b = 22;
  for (let i = 0; i < n; i++) {
    let c = (i & 1) === 0;
    let v = (c ? (a, 5) : b) & 7;
    let q = (c ? null : i) ?? (b & 15);
    s += (v | 3) + (q ^ 1);
  }
  return s;
}
console.log("jmp", jumpInterior(200));

// 2. let TDZ on fused SET_LOCAL + POP and GET_LOCAL
function tdzSink(trigger) {
  let res = "none";
  if (trigger) {
    try {
      x = 1 + 2;
    } catch (e) {
      res = e.name;
    }
  }
  let x = 10;
  let s = 0;
  for (let i = 0; i < 80; i++) s += (i & 15);
  return res + ":" + x + ":" + s;
}
for (let k = 0; k < 40; k++) tdzSink(false);
console.log("tdz", tdzSink(true));

// 3. int32 overflow in Fusion 1A (s += i & 255), Fusion 2 (o.a + o.b), and ADD_LOCAL_I32 sink
function overflowFusions() {
  let s = 2147483600;
  for (let i = 0; i < 80; i++) s += (i & 255);
  const o = { a: 2147483640, b: 100 };
  let p = 0;
  for (let i = 0; i < 80; i++) {
    p = o.a + o.b;
  }
  let m = 2147483640;
  for (let i = 0; i < 80; i++) {
    let t = m + 10;
    if (i === 79) m = t;
  }
  return [s, p, m].join(",");
}
console.log("ovf", overflowFusions());

// 4. Non-int32 string concat in fused GET_LOCAL + GET_PROP + OP_ADD
function strPropAdd(arr) {
  let out = "";
  for (let i = 0; i < arr.length; i++) {
    const o = arr[i];
    if (i < 50) {
      let n = o.a + o.b;
      if (i === 49) out += n;
    } else {
      out += o.a + o.b;
    }
  }
  return out;
}
const mixArr = [];
for (let i = 0; i < 52; i++) mixArr.push(i < 50 ? { a: i, b: 1 } : { a: "hi_", b: i });
console.log("strprop", strPropAdd(mixArr));

// 5. Polymorphic 5-shape IC miss mid-fusion + prototype getter on o.b
const protoWithGetter = {
  _calls: 0,
  get b() { this._calls++; return 77; }
};
function polyAndGetter(arr) {
  let s = 0;
  for (let r = 0; r < 4; r++) {
    for (let i = 0; i < arr.length; i++) {
      const o = arr[i];
      s += o.a + o.b;
    }
  }
  return s;
}
const polyObjs = [
  { a: 1, b: 2 },
  { x: 0, a: 3, b: 4 },
  { y: 0, z: 0, a: 5, b: 6 },
  { w: 0, a: 7, b: 8, q: 9 },
  { k1: 1, k2: 2, k3: 3, k4: 4, a: 9, b: 10 },
];
const getterObj = Object.create(protoWithGetter);
getterObj.a = 100;
polyObjs.push(getterObj);
console.log("poly", polyAndGetter(polyObjs), protoWithGetter._calls);

// 6. Sparse array hole + TypedArray (Uint8, Uint8Clamped, Int32) OOB & negative index in const x = a[i]
function elemEdges(arr, u8, u8c, i32) {
  let s = 0;
  for (let i = 0; i < 60; i++) {
    const a = arr[i];
    const b = u8[i];
    const c = u8c[i];
    const d = i32[i];
    if (a !== undefined) s += a;
    if (b !== undefined) s += b;
    if (c !== undefined) s += c;
    if (d !== undefined) s += d;
  }
  let negIdx = -1;
  const negVal = u8[negIdx];
  return s + ":" + String(negVal);
}
const sparse = new Array(60);
for (let i = 0; i < 60; i += 2) sparse[i] = i;
const u8 = new Uint8Array(50);
const u8c = new Uint8ClampedArray(50);
const i32 = new Int32Array(50);
for (let i = 0; i < 50; i++) { u8[i] = i; u8c[i] = i + 200; i32[i] = -i; }
console.log("elem", elemEdges(sparse, u8, u8c, i32));

// 7. OP_MUL sink -0 preservation
function mulNegZero(a, b) {
  let x = 0;
  for (let i = 0; i < 50; i++) {
    x = a * b;
  }
  return Object.is(x, -0);
}
console.log("neg0", mulNegZero(-1, 0), mulNegZero(1, 0));

// 8. Stack-cap stress with fused push expressions
function stackStress(n) {
  let sum = 0;
  const o = { a: 1, b: 2 };
  for (let i = 0; i < n; i++) {
    sum += (o.a + (o.b + (o.a + (o.b + (i & 7)))));
  }
  return sum;
}
console.log("stk", stackStress(100));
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
    ap.add_argument("--no-jit", action="store_true", help="Pass --no-jit to Espresso")
    args = ap.parse_args()

    esp_cmd = ([args.qemu] if args.qemu else []) + [args.bin] + (["--no-jit"] if args.no_jit else []) + ["-"]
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

    # CLI-specific tests (fuel cutoff on infinite loop, -e eval flag, --version)
    if not args.filter or "cli" in args.filter:
        base_cmd = ([args.qemu] if args.qemu else []) + [args.bin]
        # 1. --fuel cutoff stops infinite loop cleanly
        frc, fout, ferr = run_cmd(base_cmd + ["--fuel", "5000", "-e", "while (true) {}"], "")
        if frc != 0 and "Fuel" in ferr:
            passed += 1
        else:
            print(f"FAIL [cli_fuel_cutoff]: rc={frc} out={fout!r} err={ferr!r}")
            failed += 1
        # 2. -e evaluates expression and prints console.log
        erc, eout, eerr = run_cmd(base_cmd + ["-e", "console.log(6 * 7);"], "")
        if erc == 0 and eout == "42\n":
            passed += 1
        else:
            print(f"FAIL [cli_eval_flag]: rc={erc} out={eout!r} err={eerr!r}")
            failed += 1
        # 3. try/catch cannot swallow fuel exhaustion
        trc, tout, terr = run_cmd(base_cmd + ["--fuel", "5000", "-e", "try { while (true) {} } catch (e) { console.log('SWALLOWED'); }"], "")
        if trc != 0 and "SWALLOWED" not in tout:
            passed += 1
        else:
            print(f"FAIL [try_catch_cannot_swallow_fuel]: rc={trc} out={tout!r} err={terr!r}")
            failed += 1
        # 4. Pure-regular ReDoS solved in linear time (<50ms) by Sapphire std/regex Lazy DFA (no fuel exhaustion!)
        lrc, lout, lerr = run_cmd(base_cmd + ["-e", "console.log(/(a+)+$/.test('a'.repeat(50) + '!'));"], "", timeout=2.0)
        if lrc == 0 and lout == "false\n":
            passed += 1
        else:
            print(f"FAIL [redos_linear_time_immunity]: rc={lrc} out={lout!r} err={lerr!r}")
            failed += 1
        # 5. Backreference ReDoS fuel cutoff aborts fallback backtracker cleanly
        rrc, rout, rerr = run_cmd(base_cmd + ["--fuel", "10000", "-e", r"/(a+)+\1$/.test('a'.repeat(28) + '!')"], "", timeout=5.0)
        if rrc != 0 and "Fuel" in rerr:
            passed += 1
        else:
            print(f"FAIL [redos_backref_fuel_cutoff]: rc={rrc} out={rout!r} err={rerr!r}")
            failed += 1

    print(f"CONFORMANCE SUMMARY: {passed}/{passed + failed} passed ({failed} failed)")
    return 0 if failed == 0 else 1

if __name__ == "__main__":
    sys.exit(main())
