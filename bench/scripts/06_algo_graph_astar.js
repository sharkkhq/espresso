// 06_algo_graph_astar.js — Dijkstra, A* Search (Binary Heap), and Tarjan's SCC on deterministic graphs
const __t0 = performance.now();

function makeRng(seed) {
  let s = seed >>> 0;
  return function next() {
    s = (s + 0x6D2B79F5) >>> 0;
    let t = Math.imul(s ^ (s >>> 15), 1 | s);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0);
  };
}

class MinHeap {
  constructor() {
    this.nodes = [];
    this.keys = [];
  }
  push(node, key) {
    let i = this.nodes.length;
    this.nodes.push(node);
    this.keys.push(key);
    while (i > 0) {
      const p = (i - 1) >> 1;
      if (this.keys[p] <= key) break;
      this.nodes[i] = this.nodes[p];
      this.keys[i] = this.keys[p];
      i = p;
    }
    this.nodes[i] = node;
    this.keys[i] = key;
  }
  pop() {
    const top = this.nodes[0];
    const lastN = this.nodes.pop();
    const lastK = this.keys.pop();
    const len = this.nodes.length;
    if (len > 0) {
      let i = 0;
      while (true) {
        let l = (i << 1) + 1;
        if (l >= len) break;
        let r = l + 1;
        let best = (r < len && this.keys[r] < this.keys[l]) ? r : l;
        if (this.keys[best] >= lastK) break;
        this.nodes[i] = this.nodes[best];
        this.keys[i] = this.keys[best];
        i = best;
      }
      this.nodes[i] = lastN;
      this.keys[i] = lastK;
    }
    return top;
  }
  get size() { return this.nodes.length; }
}

// Build weighted 80x80 grid with deterministic obstacles & diagonal shortcuts
const W = 80, H = 80, V = W * H;
const rng = makeRng(42);
const adj = Array.from({ length: V }, () => []);
const blocked = new Uint8Array(V);
for (let i = 0; i < V; i++) {
  if (i !== 0 && i !== V - 1 && (rng() % 100) < 18) blocked[i] = 1;
}
const dirs = [[1, 0, 10], [-1, 0, 10], [0, 1, 10], [0, -1, 10], [1, 1, 14], [-1, -1, 14]];
for (let y = 0; y < H; y++) {
  for (let x = 0; x < W; x++) {
    const u = y * W + x;
    if (blocked[u]) continue;
    for (let d = 0; d < dirs.length; d++) {
      const nx = x + dirs[d][0], ny = y + dirs[d][1];
      if (nx >= 0 && nx < W && ny >= 0 && ny < H) {
        const v = ny * W + nx;
        if (!blocked[v]) adj[u].push({ to: v, w: dirs[d][2] + (rng() & 7) });
      }
    }
  }
}

function shortestPath(start, goal, useHeuristic) {
  const dist = new Int32Array(V).fill(0x3fffffff);
  const gx = goal % W, gy = (goal / W) | 0;
  dist[start] = 0;
  const heap = new MinHeap();
  heap.push(start, 0);
  let popped = 0;
  while (heap.size > 0) {
    const u = heap.pop();
    popped++;
    if (u === goal) return [dist[u], popped];
    const du = dist[u];
    const edges = adj[u];
    for (let i = 0; i < edges.length; i++) {
      const e = edges[i];
      const nd = du + e.w;
      if (nd < dist[e.to]) {
        dist[e.to] = nd;
        let h = 0;
        if (useHeuristic) {
          const ex = e.to % W, ey = (e.to / W) | 0;
          h = (Math.abs(ex - gx) + Math.abs(ey - gy)) * 8;
        }
        heap.push(e.to, nd + h);
      }
    }
  }
  return [-1, popped];
}

// Run 20 Dijkstra vs A* queries and verify exact distance parity
let totalDist = 0, dijkPopped = 0, astarPopped = 0, mismatches = 0;
for (let q = 0; q < 20; q++) {
  let s = rng() % V, t = rng() % V;
  while (blocked[s]) s = (s + 1) % V;
  while (blocked[t]) t = (t + 1) % V;
  const [d1, p1] = shortestPath(s, t, false);
  const [d2, p2] = shortestPath(s, t, true);
  if (d1 !== d2) mismatches++;
  if (d1 > 0) totalDist += d1;
  dijkPopped += p1;
  astarPopped += p2;
}

// Tarjan's Strongly Connected Components on a random directed graph (2500 nodes)
const NV = 2500;
const dg = Array.from({ length: NV }, () => []);
for (let i = 0; i < NV; i++) {
  const deg = 1 + (rng() % 5);
  for (let j = 0; j < deg; j++) dg[i].push(rng() % NV);
}

const index = new Int32Array(NV).fill(-1);
const low = new Int32Array(NV);
const onStack = new Uint8Array(NV);
const st = [];
let curIdx = 0, sccCount = 0, largestScc = 0;

function strongConnect(start) {
  // Iterative Tarjan to avoid stack limits on arbitrary graphs
  const callNode = [start];
  const callEdge = [0];
  index[start] = low[start] = curIdx++;
  st.push(start);
  onStack[start] = 1;

  while (callNode.length > 0) {
    const v = callNode[callNode.length - 1];
    const ei = callEdge[callEdge.length - 1];
    const edges = dg[v];
    if (ei < edges.length) {
      callEdge[callEdge.length - 1] = ei + 1;
      const w = edges[ei];
      if (index[w] === -1) {
        index[w] = low[w] = curIdx++;
        st.push(w);
        onStack[w] = 1;
        callNode.push(w);
        callEdge.push(0);
      } else if (onStack[w]) {
        if (index[w] < low[v]) low[v] = index[w];
      }
    } else {
      callNode.pop();
      callEdge.pop();
      if (low[v] === index[v]) {
        let sz = 0;
        while (true) {
          const w = st.pop();
          onStack[w] = 0;
          sz++;
          if (w === v) break;
        }
        sccCount++;
        if (sz > largestScc) largestScc = sz;
      }
      if (callNode.length > 0) {
        const p = callNode[callNode.length - 1];
        if (low[v] < low[p]) low[p] = low[v];
      }
    }
  }
}

for (let i = 0; i < NV; i++) {
  if (index[i] === -1) strongConnect(i);
}

const __t1 = performance.now();
console.log(
  "CHECK dist=" + totalDist + " mismatch=" + mismatches +
  " dijkPop=" + dijkPopped + " astarPop=" + astarPopped +
  " scc=" + sccCount + " maxScc=" + largestScc
);
console.log("BENCH_TIME_MS=" + (__t1 - __t0).toFixed(3));
