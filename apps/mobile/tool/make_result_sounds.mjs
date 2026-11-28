// Renders PostDee's two result sounds to 16-bit mono 44.1 kHz WAV files:
// post_result_success.wav (one ting) and post_result_failure.wav (one low
// tone). These sounds are original, synthesized by this script, and were
// chosen by the owner on 2026-11-28. The output is byte-for-byte the files in
// android/app/src/main/res/raw.
// Usage: node tool/make_result_sounds.mjs <output-dir>
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

const SR = 44100;

// A marimba-like note: a strong fundamental and two fast-fading overtones.
const marimba = [
  { m: 1, a: 1, d: 0.2 },
  { m: 4, a: 0.18, d: 0.04 },
  { m: 10, a: 0.04, d: 0.015 },
];

const SOUNDS = {
  post_result_success: [{ t: 0, f0: 1046.5, dur: 0.55, attack: 0.003, gain: 1, partials: marimba }],
  post_result_failure: [{ t: 0, f0: 523.25, dur: 0.55, attack: 0.003, gain: 1, partials: marimba }],
};

function render(notes) {
  const total = Math.max(...notes.map((n) => n.t + n.dur)) + 0.03;
  const out = new Float32Array(Math.ceil(total * SR));
  for (const n of notes) {
    const start = Math.floor(n.t * SR);
    const len = Math.floor(n.dur * SR);
    for (const p of n.partials) {
      let phase = 0;
      for (let i = 0; i < len; i++) {
        const t = i / SR;
        phase += (2 * Math.PI * n.f0 * p.m) / SR;
        const attack = Math.min(1, t / n.attack);
        const release = Math.min(1, (n.dur - t) / 0.02);
        out[start + i] += n.gain * p.a * Math.sin(phase) * attack * release * Math.exp(-t / p.d);
      }
    }
  }
  let peak = 0;
  for (const v of out) peak = Math.max(peak, Math.abs(v));
  const k = 0.8 / peak;
  for (let i = 0; i < out.length; i++) out[i] *= k;
  return out;
}

function wav(samples) {
  const data = Buffer.alloc(samples.length * 2);
  for (let i = 0; i < samples.length; i++) {
    data.writeInt16LE(Math.round(Math.max(-1, Math.min(1, samples[i])) * 32767), i * 2);
  }
  const header = Buffer.alloc(44);
  header.write('RIFF', 0);
  header.writeUInt32LE(36 + data.length, 4);
  header.write('WAVEfmt ', 8);
  header.writeUInt32LE(16, 16);
  header.writeUInt16LE(1, 20);
  header.writeUInt16LE(1, 22);
  header.writeUInt32LE(SR, 24);
  header.writeUInt32LE(SR * 2, 28);
  header.writeUInt16LE(2, 32);
  header.writeUInt16LE(16, 34);
  header.write('data', 36);
  header.writeUInt32LE(data.length, 40);
  return Buffer.concat([header, data]);
}

const outDir = process.argv[2];
if (!outDir) {
  console.error('usage: node tool/make_result_sounds.mjs <output-dir>');
  process.exit(1);
}
mkdirSync(outDir, { recursive: true });
for (const [name, notes] of Object.entries(SOUNDS)) {
  const samples = render(notes);
  const file = join(outDir, `${name}.wav`);
  writeFileSync(file, wav(samples));
  console.log(`${name}.wav  ${(samples.length / SR).toFixed(2)} s  ${44 + samples.length * 2} bytes`);
}
