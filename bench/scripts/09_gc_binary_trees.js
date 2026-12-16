// 09_gc_binary_trees.js — Allocator & Mark-Sweep GC Torture (Binary Trees + Mixed Churn)
const __t0 = performance.now();

class TreeNode {
  constructor(left, right, item) {
    this.left = left;
    this.right = right;
    this.item = item;
  }
}

function makeTree(depth, item) {
  if (depth === 0) return new TreeNode(null, null, item);
  const d = depth - 1;
  return new TreeNode(makeTree(d, item * 2 - 1), makeTree(d, item * 2), item);
}

function checkTree(node) {
  if (node.left === null) return node.item;
  return node.item + checkTree(node.left) - checkTree(node.right);
}

const minDepth = 4;
const maxDepth = 13;
const stretchDepth = maxDepth + 1;

const stretchCheck = checkTree(makeTree(stretchDepth, 0));
const longLivedTree = makeTree(maxDepth, 0);

let totalCheck = 0;
const weakMap = new WeakMap();
const liveAnchors = [];

for (let depth = minDepth; depth <= maxDepth; depth += 2) {
  const iterations = 1 << (maxDepth - depth + minDepth);
  let check = 0;
  for (let i = 1; i <= iterations; i++) {
    const t1 = makeTree(depth, i);
    const t2 = makeTree(depth, -i);
    check += checkTree(t1) + checkTree(t2);
    // Mixed-size transient allocation churn (arrays, strings, closures, WeakMap entries)
    if ((i & 7) === 0) {
      const tmp = { id: i, arr: [i, depth, check], label: "node_" + depth + "_" + i };
      weakMap.set(tmp, () => tmp.id + tmp.arr.length);
      if ((i & 63) === 0 && liveAnchors.length < 256) {
        liveAnchors.push(tmp);
      }
    }
  }
  totalCheck += check;
}

const longCheck = checkTree(longLivedTree);
let anchorSum = 0;
for (let i = 0; i < liveAnchors.length; i++) {
  anchorSum += weakMap.get(liveAnchors[i])();
}

const __t1 = performance.now();
console.log(
  "CHECK stretch=" + stretchCheck + " total=" + totalCheck +
  " long=" + longCheck + " anchors=" + liveAnchors.length + ":" + anchorSum
);
console.log("BENCH_TIME_MS=" + (__t1 - __t0).toFixed(3));
