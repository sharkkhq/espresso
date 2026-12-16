// 12_compiler_mini_lisp.js — Self-contained Scheme/Lisp Lexer, Parser & Closure Evaluator in JS
// Exercises recursive AST traversal, lexical environments, closures, polymorphic dispatch, and GC.
const __t0 = performance.now();

function tokenize(src) {
  const tokens = [];
  let i = 0;
  const n = src.length;
  while (i < n) {
    const c = src[i];
    if (c === " " || c === "\t" || c === "\n" || c === "\r") { i++; continue; }
    if (c === ";") { while (i < n && src[i] !== "\n") i++; continue; }
    if (c === "(" || c === ")" || c === "'") { tokens.push(c); i++; continue; }
    let j = i;
    while (j < n && src[j] !== " " && src[j] !== "\t" && src[j] !== "\n" && src[j] !== "\r" && src[j] !== "(" && src[j] !== ")") j++;
    tokens.push(src.slice(i, j));
    i = j;
  }
  return tokens;
}

function parseAll(src) {
  const toks = tokenize(src);
  let pos = 0;
  function readExpr() {
    const tok = toks[pos++];
    if (tok === "(") {
      const list = [];
      while (toks[pos] !== ")") list.push(readExpr());
      pos++;
      return list;
    }
    if (tok === "'") return ["quote", readExpr()];
    if (tok === "#t") return true;
    if (tok === "#f") return false;
    const num = Number(tok);
    if (!Number.isNaN(num) && tok !== "") return num;
    return { sym: tok };
  }
  const exprs = [];
  while (pos < toks.length) exprs.push(readExpr());
  return exprs;
}

class Env {
  constructor(parent = null) {
    this.map = Object.create(null);
    this.parent = parent;
  }
  define(k, v) { this.map[k] = v; return v; }
  lookup(k) {
    let e = this;
    while (e !== null) {
      if (k in e.map) return e.map[k];
      e = e.parent;
    }
    throw new Error("Unbound symbol: " + k);
  }
  set(k, v) {
    let e = this;
    while (e !== null) {
      if (k in e.map) { e.map[k] = v; return v; }
      e = e.parent;
    }
    throw new Error("Unbound symbol in set!: " + k);
  }
}

class Closure {
  constructor(params, body, env) {
    this.params = params;
    this.body = body;
    this.env = env;
  }
}

function makeGlobalEnv() {
  const env = new Env();
  env.define("+", (...a) => a.reduce((x, y) => x + y, 0));
  env.define("-", (a, ...r) => r.length === 0 ? -a : r.reduce((x, y) => x - y, a));
  env.define("*", (...a) => a.reduce((x, y) => x * y, 1));
  env.define("/", (a, b) => Math.trunc(a / b));
  env.define("mod", (a, b) => a % b);
  env.define("=", (a, b) => a === b);
  env.define("<", (a, b) => a < b);
  env.define("<=", (a, b) => a <= b);
  env.define(">", (a, b) => a > b);
  env.define(">=", (a, b) => a >= b);
  env.define("not", (a) => a === false);
  env.define("cons", (a, b) => ({ car: a, cdr: b }));
  env.define("car", (p) => p.car);
  env.define("cdr", (p) => p.cdr);
  env.define("null?", (x) => x === null);
  env.define("pair?", (x) => x !== null && typeof x === "object" && "car" in x);
  env.define("nil", null);
  env.define("list", (...a) => {
    let r = null;
    for (let i = a.length - 1; i >= 0; i--) r = { car: a[i], cdr: r };
    return r;
  });
  return env;
}

// Tail-call-optimizing trampoline evaluator
function evalExpr(expr, env) {
  while (true) {
    if (typeof expr === "number" || typeof expr === "boolean" || expr === null) return expr;
    if (!Array.isArray(expr)) return env.lookup(expr.sym);
    const head = expr[0];
    if (head && typeof head === "object" && "sym" in head) {
      const s = head.sym;
      if (s === "quote") return expr[1];
      if (s === "if") {
        const cond = evalExpr(expr[1], env);
        expr = cond !== false ? expr[2] : (expr.length > 3 ? expr[3] : null);
        continue;
      }
      if (s === "define") {
        if (Array.isArray(expr[1])) {
          const name = expr[1][0].sym;
          const params = expr[1].slice(1).map(p => p.sym);
          return env.define(name, new Closure(params, expr.slice(2), env));
        }
        return env.define(expr[1].sym, evalExpr(expr[2], env));
      }
      if (s === "set!") return env.set(expr[1].sym, evalExpr(expr[2], env));
      if (s === "lambda") {
        const params = expr[1].map(p => p.sym);
        return new Closure(params, expr.slice(2), env);
      }
      if (s === "begin") {
        for (let i = 1; i < expr.length - 1; i++) evalExpr(expr[i], env);
        expr = expr[expr.length - 1];
        continue;
      }
      if (s === "let") {
        const child = new Env(env);
        const bindings = expr[1];
        for (let i = 0; i < bindings.length; i++) {
          child.define(bindings[i][0].sym, evalExpr(bindings[i][1], env));
        }
        for (let i = 2; i < expr.length - 1; i++) evalExpr(expr[i], child);
        expr = expr[expr.length - 1];
        env = child;
        continue;
      }
      if (s === "cond") {
        let matched = false;
        for (let i = 1; i < expr.length; i++) {
          const cl = expr[i];
          if ((cl[0].sym === "else") || evalExpr(cl[0], env) !== false) {
            for (let j = 1; j < cl.length - 1; j++) evalExpr(cl[j], env);
            expr = cl[cl.length - 1];
            matched = true;
            break;
          }
        }
        if (matched) continue;
        return null;
      }
    }
    const fn = evalExpr(head, env);
    const args = new Array(expr.length - 1);
    for (let i = 1; i < expr.length; i++) args[i - 1] = evalExpr(expr[i], env);
    if (typeof fn === "function") return fn(...args);
    if (fn instanceof Closure) {
      const child = new Env(fn.env);
      for (let i = 0; i < fn.params.length; i++) child.define(fn.params[i], args[i]);
      for (let i = 0; i < fn.body.length - 1; i++) evalExpr(fn.body[i], child);
      expr = fn.body[fn.body.length - 1];
      env = child;
      continue;
    }
    throw new Error("Not callable");
  }
}

const program = `
(define (append a b)
  (if (null? a) b (cons (car a) (append (cdr a) b))))

(define (filter pred xs)
  (cond ((null? xs) nil)
        ((pred (car xs)) (cons (car xs) (filter pred (cdr xs))))
        (else (filter pred (cdr xs)))))

(define (qsort xs)
  (if (null? xs) nil
      (let ((pivot (car xs))
            (rest (cdr xs)))
        (append (qsort (filter (lambda (x) (< x pivot)) rest))
                (cons pivot (qsort (filter (lambda (x) (>= x pivot)) rest)))))))

(define (make-lcg-list n seed acc)
  (if (= n 0) acc
      (let ((next (mod (+ (* seed 1103515245) 12345) 65536)))
        (make-lcg-list (- n 1) next (cons next acc)))))

(define (sum-weighted xs idx acc)
  (if (null? xs) acc
      (sum-weighted (cdr xs) (+ idx 1) (+ acc (* idx (car xs))))))

(define (fib n)
  (if (< n 2) n (+ (fib (- n 1)) (fib (- n 2)))))

(define (ack m n)
  (cond ((= m 0) (+ n 1))
        ((= n 0) (ack (- m 1) 1))
        (else (ack (- m 1) (ack m (- n 1))))))

(define (compose f g) (lambda (x) (f (g x))))
(define (repeat f n)
  (if (= n 0) (lambda (x) x) (compose f (repeat f (- n 1)))))

(define sorted (qsort (make-lcg-list 220 42 nil)))
(define sort-hash (sum-weighted sorted 1 0))
(define fib-val (fib 18))
(define ack-val (ack 3 5))
(define church-val ((repeat (lambda (x) (+ x 3)) 200) 10))
(+ sort-hash fib-val ack-val church-val)
`;

const env = makeGlobalEnv();
const ast = parseAll(program);
let result = 0;
for (let i = 0; i < ast.length; i++) result = evalExpr(ast[i], env);

// Re-run sorting inside the same env a few times for solid measurement
let extra = 0;
const reRunAst = parseAll(`(sum-weighted (qsort (make-lcg-list 220 99 nil)) 1 0)`)[0];
for (let r = 0; r < 5; r++) {
  extra += evalExpr(reRunAst, env);
}

const __t1 = performance.now();
console.log("CHECK lispResult=" + result + " extra=" + extra);
console.log("BENCH_TIME_MS=" + (__t1 - __t0).toFixed(3));
