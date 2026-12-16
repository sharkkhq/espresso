// 04_compute_nbody_fft.js — Float64Array numerical kernels: 5-body orbital integrator + Radix-2 FFT
const __t0 = performance.now();

// --- Part 1: 5-Body Planetary System (symplectic leapfrog) ---
const PI = Math.PI;
const SOLAR_MASS = 4 * PI * PI;
const DAYS_PER_YEAR = 365.24;

function runNBody(steps) {
  const N = 5;
  const x = new Float64Array([0, 4.8414314424647209, 8.34336671824457987, 12.894369562139131, 15.3796971148509165]);
  const y = new Float64Array([0, -1.16032004402742839, 4.12479856412430479, -15.1111514016986312, -25.9193146099879641]);
  const z = new Float64Array([0, -0.103622044471123109, -0.403523417114321381, -0.223307578892655734, 0.179258772950371181]);
  const vx = new Float64Array([0, 1.66007664274403694e-3 * DAYS_PER_YEAR, -2.76742510726862411e-3 * DAYS_PER_YEAR, 2.96460137564761618e-3 * DAYS_PER_YEAR, 2.68067772490389322e-3 * DAYS_PER_YEAR]);
  const vy = new Float64Array([0, 7.69901118419740425e-3 * DAYS_PER_YEAR, 4.99852801234917238e-3 * DAYS_PER_YEAR, 2.37847173959480950e-3 * DAYS_PER_YEAR, 1.62824170038242295e-3 * DAYS_PER_YEAR]);
  const vz = new Float64Array([0, -6.90460016972063023e-5 * DAYS_PER_YEAR, 2.30417297573763929e-5 * DAYS_PER_YEAR, -2.96589568540237556e-5 * DAYS_PER_YEAR, -9.51592254519715870e-5 * DAYS_PER_YEAR]);
  const mass = new Float64Array([SOLAR_MASS, 9.54791938424326609e-4 * SOLAR_MASS, 2.85885980666130812e-4 * SOLAR_MASS, 4.36624404335156298e-5 * SOLAR_MASS, 5.15138902046611451e-5 * SOLAR_MASS]);

  let px = 0, py = 0, pz = 0;
  for (let i = 1; i < N; i++) {
    px += vx[i] * mass[i];
    py += vy[i] * mass[i];
    pz += vz[i] * mass[i];
  }
  vx[0] = -px / SOLAR_MASS;
  vy[0] = -py / SOLAR_MASS;
  vz[0] = -pz / SOLAR_MASS;

  function energy() {
    let e = 0;
    for (let i = 0; i < N; i++) {
      e += 0.5 * mass[i] * (vx[i] * vx[i] + vy[i] * vy[i] + vz[i] * vz[i]);
      for (let j = i + 1; j < N; j++) {
        const dx = x[i] - x[j], dy = y[i] - y[j], dz = z[i] - z[j];
        e -= (mass[i] * mass[j]) / Math.sqrt(dx * dx + dy * dy + dz * dz);
      }
    }
    return e;
  }

  const e0 = energy();
  const dt = 0.01;
  for (let s = 0; s < steps; s++) {
    for (let i = 0; i < N; i++) {
      const xi = x[i], yi = y[i], zi = z[i], mi = mass[i];
      for (let j = i + 1; j < N; j++) {
        const dx = xi - x[j], dy = yi - y[j], dz = zi - z[j];
        const d2 = dx * dx + dy * dy + dz * dz;
        const mag = dt / (d2 * Math.sqrt(d2));
        const mj = mass[j] * mag;
        const mim = mi * mag;
        vx[i] -= dx * mj; vy[i] -= dy * mj; vz[i] -= dz * mj;
        vx[j] += dx * mim; vy[j] += dy * mim; vz[j] += dz * mim;
      }
    }
    for (let i = 0; i < N; i++) {
      x[i] += dt * vx[i];
      y[i] += dt * vy[i];
      z[i] += dt * vz[i];
    }
  }
  return [e0, energy()];
}

// --- Part 2: Iterative Radix-2 Cooley-Tukey FFT + IFFT ---
function fft(re, im, invert) {
  const n = re.length;
  for (let i = 1, j = 0; i < n; i++) {
    let bit = n >> 1;
    for (; j & bit; bit >>= 1) j ^= bit;
    j ^= bit;
    if (i < j) {
      let t = re[i]; re[i] = re[j]; re[j] = t;
      t = im[i]; im[i] = im[j]; im[j] = t;
    }
  }
  for (let len = 2; len <= n; len <<= 1) {
    const ang = (2 * PI / len) * (invert ? -1 : 1);
    const wlenRe = Math.cos(ang), wlenIm = Math.sin(ang);
    const half = len >> 1;
    for (let i = 0; i < n; i += len) {
      let wRe = 1, wIm = 0;
      for (let j = 0; j < half; j++) {
        const uRe = re[i + j], uIm = im[i + j];
        const vr = re[i + j + half], vi = im[i + j + half];
        const vRe = vr * wRe - vi * wIm;
        const vIm = vr * wIm + vi * wRe;
        re[i + j] = uRe + vRe;
        im[i + j] = uIm + vIm;
        re[i + j + half] = uRe - vRe;
        im[i + j + half] = uIm - vIm;
        const nwRe = wRe * wlenRe - wIm * wlenIm;
        wIm = wRe * wlenIm + wIm * wlenRe;
        wRe = nwRe;
      }
    }
  }
  if (invert) {
    const inv = 1 / n;
    for (let i = 0; i < n; i++) { re[i] *= inv; im[i] *= inv; }
  }
}

const [e0, e1] = runNBody(28000);

const NFFT = 4096;
const origRe = new Float64Array(NFFT);
const re = new Float64Array(NFFT);
const im = new Float64Array(NFFT);
for (let i = 0; i < NFFT; i++) {
  origRe[i] = Math.sin(2 * PI * 7 * i / NFFT) + 0.5 * Math.cos(2 * PI * 29 * i / NFFT) + 0.25 * Math.sin(2 * PI * 113 * i / NFFT);
}
let maxErr = 0;
let peakMag = 0;
for (let rep = 0; rep < 6; rep++) {
  re.set(origRe);
  im.fill(0);
  fft(re, im, false);
  if (rep === 0) {
    for (let i = 0; i < NFFT; i++) {
      const m = Math.hypot(re[i], im[i]);
      if (m > peakMag) peakMag = m;
    }
  }
  fft(re, im, true);
  for (let i = 0; i < NFFT; i++) {
    const err = Math.abs(re[i] - origRe[i]) + Math.abs(im[i]);
    if (err > maxErr) maxErr = err;
  }
}

const __t1 = performance.now();
console.log("CHECK e0=" + e0.toFixed(9) + " e1=" + e1.toFixed(9) + " peak=" + peakMag.toFixed(4) + " fftOk=" + (maxErr < 1e-9));
console.log("BENCH_TIME_MS=" + (__t1 - __t0).toFixed(3));
