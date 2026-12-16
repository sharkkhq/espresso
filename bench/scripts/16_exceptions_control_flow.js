// 16_exceptions_control_flow.js — try/catch/finally unwinding, custom Error hierarchies, Error cause, generator throw/return
const __t0 = performance.now();

class ParseError extends Error {
  constructor(msg, pos, options) {
    super(msg, options);
    this.name = "ParseError";
    this.pos = pos;
  }
}

class EvalErrorEx extends Error {
  constructor(msg, code, options) {
    super(msg, options);
    this.name = "EvalErrorEx";
    this.code = code;
  }
}

// Nested try/catch/finally with return/break/continue interactions
let finallyRuns = 0;
function unwindTest(mode) {
  let acc = 0;
  outer: for (let i = 0; i < 6; i++) {
    try {
      acc += i + 1;
      try {
        if (mode === 0 && i === 2) return acc + 100;
        if (mode === 1 && i === 3) break outer;
        if (mode === 2 && (i & 1) === 0) continue;
        if (mode === 3 && i === 4) throw new ParseError("bad token", i, { cause: "eof" });
        acc += 10;
      } catch (e) {
        if (e instanceof ParseError && e.cause === "eof") {
          acc += e.pos * 7;
          throw new EvalErrorEx("wrapped", 42, { cause: e });
        }
      } finally {
        finallyRuns++;
        acc += 1;
      }
    } catch (e2) {
      if (e2 instanceof EvalErrorEx && e2.cause instanceof ParseError) {
        acc += e2.code;
      }
    } finally {
      finallyRuns++;
      acc += 2;
    }
  }
  return acc;
}

// Exception-driven backtracking expression parser
function parseExpr(tokens, idx) {
  if (idx >= tokens.length) throw new ParseError("unexpected eof", idx);
  const t = tokens[idx];
  if (typeof t === "number") return [t, idx + 1];
  if (t === "(") {
    const [lhs, i1] = parseExpr(tokens, idx + 1);
    const op = tokens[i1];
    if (op !== "+" && op !== "*") throw new ParseError("bad op", i1);
    const [rhs, i2] = parseExpr(tokens, i1 + 1);
    if (tokens[i2] !== ")") throw new ParseError("missing )", i2);
    return [op === "+" ? lhs + rhs : lhs * rhs, i2 + 1];
  }
  throw new ParseError("unexpected token", idx);
}

// Generator .throw() and .return() with finally cleanup
function* resourceGen() {
  let cleaned = 0;
  try {
    yield 10;
    try {
      yield 20;
    } catch (e) {
      cleaned += e;
      yield 30 + e;
    } finally {
      cleaned += 100;
    }
    yield 40 + cleaned;
  } finally {
    finallyRuns++;
  }
}

let unwindSum = 0;
for (let r = 0; r < 6000; r++) {
  unwindSum = (unwindSum + unwindTest(r & 3)) | 0;
}

const samples = [
  ["(", 2, "+", "(", 3, "*", 4, ")", ")"],
  ["(", 5, "*", "(", 1, "+", 9, ")"],      // missing ')' -> throws
  ["(", "?", "+", 2, ")"],                 // bad token -> throws
  ["(", "(", 7, "+", 8, ")", "*", 3, ")"],
  ["(", 4, "-", 2, ")"],                   // bad op -> throws
];
let parseOk = 0, parseErr = 0, parseVal = 0;
for (let r = 0; r < 2500; r++) {
  const s = samples[r % samples.length];
  try {
    const [val] = parseExpr(s, 0);
    parseOk++;
    parseVal = (parseVal + val) | 0;
  } catch (e) {
    if (e instanceof ParseError) parseErr += e.pos + 1;
  }
}

let genAcc = 0;
for (let r = 0; r < 2000; r++) {
  const g = resourceGen();
  genAcc += g.next().value;
  genAcc += g.next().value;
  genAcc += g.throw(7).value;
  genAcc += g.next().value;
  g.return(999);
}

const __t1 = performance.now();
console.log(
  "CHECK unwind=" + unwindSum + " fin=" + finallyRuns +
  " parse=" + parseOk + "/" + parseErr + "/" + parseVal + " gen=" + genAcc
);
console.log("BENCH_TIME_MS=" + (__t1 - __t0).toFixed(3));
