// 03_compute_raytracer.js — 3D Ray Tracer (FP math, classes, reflections, shadows, anti-aliasing)
const __t0 = performance.now();

class Vec3 {
  constructor(x, y, z) {
    this.x = x;
    this.y = y;
    this.z = z;
  }
  add(v) { return new Vec3(this.x + v.x, this.y + v.y, this.z + v.z); }
  sub(v) { return new Vec3(this.x - v.x, this.y - v.y, this.z - v.z); }
  mul(s) { return new Vec3(this.x * s, this.y * s, this.z * s); }
  mulV(v) { return new Vec3(this.x * v.x, this.y * v.y, this.z * v.z); }
  dot(v) { return this.x * v.x + this.y * v.y + this.z * v.z; }
  len() { return Math.sqrt(this.x * this.x + this.y * this.y + this.z * this.z); }
  norm() {
    const l = this.len();
    return l > 0 ? this.mul(1 / l) : new Vec3(0, 0, 0);
  }
  reflect(n) { return this.sub(n.mul(2 * this.dot(n))); }
}

class Sphere {
  constructor(center, radius, color, refl, spec) {
    this.center = center;
    this.radius = radius;
    this.r2 = radius * radius;
    this.color = color;
    this.refl = refl;
    this.spec = spec;
  }
  intersect(ro, rd) {
    const oc = ro.sub(this.center);
    const b = oc.dot(rd);
    const c = oc.dot(oc) - this.r2;
    const disc = b * b - c;
    if (disc < 0) return -1;
    const s = Math.sqrt(disc);
    const t0 = -b - s;
    if (t0 > 1e-4) return t0;
    const t1 = -b + s;
    return t1 > 1e-4 ? t1 : -1;
  }
}

const spheres = [
  new Sphere(new Vec3(0, -1000.5, 0), 1000, new Vec3(0.75, 0.75, 0.72), 0.15, 16),
  new Sphere(new Vec3(0, 0.2, -3.5), 0.7, new Vec3(0.9, 0.25, 0.2), 0.35, 64),
  new Sphere(new Vec3(-1.35, 0.0, -3.0), 0.5, new Vec3(0.2, 0.8, 0.35), 0.45, 96),
  new Sphere(new Vec3(1.3, 0.1, -3.2), 0.6, new Vec3(0.2, 0.45, 0.95), 0.55, 128),
  new Sphere(new Vec3(0.3, -0.25, -2.1), 0.25, new Vec3(0.95, 0.85, 0.2), 0.25, 32),
];

const lights = [
  { pos: new Vec3(-4, 6, -1), color: new Vec3(1.0, 0.98, 0.92) },
  { pos: new Vec3(5, 4, -2), color: new Vec3(0.45, 0.55, 0.8) },
];

function findNearest(ro, rd) {
  let bestT = 1e30;
  let bestObj = null;
  for (let i = 0; i < spheres.length; i++) {
    const t = spheres[i].intersect(ro, rd);
    if (t > 0 && t < bestT) {
      bestT = t;
      bestObj = spheres[i];
    }
  }
  return bestObj ? { t: bestT, obj: bestObj } : null;
}

function trace(ro, rd, depth) {
  const hit = findNearest(ro, rd);
  if (!hit) {
    const g = 0.5 * (rd.y + 1.0);
    return new Vec3(1 - g, 1 - g, 1 - g).mul(1.0).add(new Vec3(0.45, 0.68, 1.0).mul(g));
  }
  const p = ro.add(rd.mul(hit.t));
  const n = p.sub(hit.obj.center).norm();
  let baseCol = hit.obj.color;
  if (hit.obj === spheres[0]) {
    const chk = ((Math.floor(p.x * 1.5) + Math.floor(p.z * 1.5)) & 1) === 0;
    baseCol = chk ? new Vec3(0.85, 0.85, 0.82) : new Vec3(0.25, 0.28, 0.32);
  }
  let col = baseCol.mul(0.08);
  const viewDir = rd.mul(-1);

  for (let i = 0; i < lights.length; i++) {
    const l = lights[i];
    const toL = l.pos.sub(p);
    const dist = toL.len();
    const lDir = toL.mul(1 / dist);
    const sh = findNearest(p.add(n.mul(1e-3)), lDir);
    if (sh && sh.t < dist) continue;
    const ndotl = Math.max(0, n.dot(lDir));
    col = col.add(baseCol.mulV(l.color).mul(ndotl * 0.85));
    const refl = lDir.mul(-1).reflect(n);
    const spec = Math.pow(Math.max(0, refl.dot(viewDir)), hit.obj.spec);
    col = col.add(l.color.mul(spec * 0.4));
  }

  if (depth < 3 && hit.obj.refl > 0) {
    const rDir = rd.reflect(n).norm();
    const rCol = trace(p.add(n.mul(1e-3)), rDir, depth + 1);
    col = col.mul(1 - hit.obj.refl).add(rCol.mul(hit.obj.refl));
  }
  return col;
}

const W = 96;
const H = 72;
const cam = new Vec3(0, 0.35, 0.8);
const fb = new Uint8Array(W * H * 3);
let idx = 0;

for (let y = 0; y < H; y++) {
  for (let x = 0; x < W; x++) {
    // 2x2 supersampling
    let r = 0, g = 0, b = 0;
    for (let sy = 0; sy < 2; sy++) {
      for (let sx = 0; sx < 2; sx++) {
        const u = ((x + (sx + 0.5) * 0.5) / W * 2 - 1) * (W / H);
        const v = 1 - (y + (sy + 0.5) * 0.5) / H * 2;
        const rd = new Vec3(u * 0.65, v * 0.65 - 0.08, -1).norm();
        const c = trace(cam, rd, 0);
        r += c.x; g += c.y; b += c.z;
      }
    }
    fb[idx++] = Math.min(255, Math.max(0, Math.floor(Math.sqrt(r * 0.25) * 255 + 0.5)));
    fb[idx++] = Math.min(255, Math.max(0, Math.floor(Math.sqrt(g * 0.25) * 255 + 0.5)));
    fb[idx++] = Math.min(255, Math.max(0, Math.floor(Math.sqrt(b * 0.25) * 255 + 0.5)));
  }
}

let hash = 2166136261 >>> 0;
let sum = 0;
for (let i = 0; i < fb.length; i++) {
  hash = Math.imul(hash ^ fb[i], 16777619) >>> 0;
  sum += fb[i];
}

const __t1 = performance.now();
console.log("CHECK pixels=" + (W * H) + " sum=" + sum + " fnv=" + hash);
console.log("BENCH_TIME_MS=" + (__t1 - __t0).toFixed(3));
