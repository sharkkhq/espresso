// 14_meta_proxy_reactive.js — Proxy, Reflect, Symbols, WeakMap & #private fine-grained reactive graph
const __t0 = performance.now();

const RAW = Symbol("raw");
const depsMap = new WeakMap();
let activeEffect = null;

function track(target, key) {
  if (!activeEffect) return;
  let tMap = depsMap.get(target);
  if (!tMap) { tMap = new Map(); depsMap.set(target, tMap); }
  let deps = tMap.get(key);
  if (!deps) { deps = new Set(); tMap.set(key, deps); }
  deps.add(activeEffect);
}

function trigger(target, key) {
  const tMap = depsMap.get(target);
  if (!tMap) return;
  const deps = tMap.get(key);
  if (!deps) return;
  const toRun = [...deps];
  for (let i = 0; i < toRun.length; i++) toRun[i]();
}

function reactive(obj) {
  return new Proxy(obj, {
    get(target, key, receiver) {
      if (key === RAW) return target;
      const res = Reflect.get(target, key, receiver);
      track(target, key);
      if (res !== null && typeof res === "object") return reactive(res);
      return res;
    },
    set(target, key, value, receiver) {
      const oldVal = Reflect.get(target, key, receiver);
      const ok = Reflect.set(target, key, value, receiver);
      if (oldVal !== value) trigger(target, key);
      return ok;
    },
    has(target, key) {
      track(target, key);
      return Reflect.has(target, key);
    },
  });
}

class Computed {
  #getter;
  #value;
  #dirty = true;
  #runs = 0;
  constructor(getter) {
    this.#getter = getter;
  }
  get value() {
    if (this.#dirty) {
      const prev = activeEffect;
      activeEffect = () => { this.#dirty = true; };
      try {
        this.#value = this.#getter();
        this.#runs++;
      } finally {
        activeEffect = prev;
      }
      this.#dirty = false;
    }
    return this.#value;
  }
  get runs() { return this.#runs; }
}

const store = reactive({
  taxRate: 0.08,
  discount: 5,
  items: { a: 10, b: 20, c: 30, d: 40 },
  counter: 0,
});

const subtotal = new Computed(() =>
  store.items.a + store.items.b + store.items.c + store.items.d
);
const total = new Computed(() =>
  Math.round((subtotal.value - store.discount) * (1 + store.taxRate) * 100)
);

let effectCount = 0;
let effectAccum = 0;
function watchEffect(fn) {
  const runner = () => {
    const prev = activeEffect;
    activeEffect = runner;
    try { fn(); } finally { activeEffect = prev; }
  };
  runner();
}

watchEffect(() => {
  effectCount++;
  effectAccum = (effectAccum + store.counter + store.items.a) | 0;
});

let totalAcc = 0;
for (let i = 1; i <= 4000; i++) {
  store.counter = i;
  store.items.a = (i % 50) + 1;
  if ((i & 3) === 0) store.items.b = (i % 80) + 5;
  if ((i & 7) === 0) store.discount = i % 15;
  if ((i & 15) === 0) store.taxRate = 0.05 + (i % 6) * 0.01;
  totalAcc = (totalAcc + total.value) | 0;
}

const __t1 = performance.now();
console.log(
  "CHECK totalAcc=" + totalAcc + " effCnt=" + effectCount +
  " effAcc=" + effectAccum + " subRuns=" + subtotal.runs + " totRuns=" + total.runs
);
console.log("BENCH_TIME_MS=" + (__t1 - __t0).toFixed(3));
