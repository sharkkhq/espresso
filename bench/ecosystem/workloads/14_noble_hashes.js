import { sha256, sha512 } from "@noble/hashes/sha2.js";
import { blake3 } from "@noble/hashes/blake3.js";
import { pbkdf2 } from "@noble/hashes/pbkdf2.js";
import { bytesToHex } from "@noble/hashes/utils.js";

import { hashStr, report } from "./_helper.js";

const msg = new Uint8Array(16384);
for (let i = 0; i < msg.length; i++) msg[i] = (i * 31 + 17) & 255;

const t0 = performance.now();
let h1, h2, h3;
for (let r = 0; r < 20; r++) {
  msg[0] = r;
  h1 = sha256(msg);
  h2 = sha512(msg);
  h3 = blake3(msg);
}
const key = pbkdf2(sha256, "espresso-passphrase", "salt-2026", { c: 1000, dkLen: 32 });
const out = `${bytesToHex(h1).slice(0,16)}:${bytesToHex(h2).slice(0,16)}:${bytesToHex(h3).slice(0,16)}:${bytesToHex(key).slice(0,16)}`;
report("noble_hashes", out, t0);
