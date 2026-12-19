#!/usr/bin/env node
// Fabrique les sons des menus et du match dans audio/ (synthèse pure, aucun échantillon).
// usage : node outils/construire_sons_interface.mjs
import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';

const SR = 44100;
const TAU = Math.PI * 2;
const DIR_SFX = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'audio');
fs.mkdirSync(DIR_SFX, { recursive: true });

function creerRng(seed) {
  let s = seed >>> 0;
  return () => {
    s = (s + 0x6D2B79F5) >>> 0;
    let t = Math.imul(s ^ (s >>> 15), 1 | s);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function clamp(v, lo = -1, hi = 1) { return v < lo ? lo : v > hi ? hi : v; }
function lerp(a, b, t) { return a + (b - a) * t; }
function smoothstep(e0, e1, x) {
  const t = clamp((x - e0) / (e1 - e0), 0, 1);
  return t * t * (3 - 2 * t);
}
function midiHz(note) { return 440 * Math.pow(2, (note - 69) / 12); }
function saw(p) { return 2 * (p - Math.floor(p + 0.5)); }
function tri(p) { return 4 * Math.abs(p - Math.floor(p + 0.5)) - 1; }
function sqr(p, duty = 0.5) { return (p - Math.floor(p)) < duty ? 1 : -1; }
function softClip(x, drive = 1.0) { return Math.tanh(x * drive); }

class Biquad {
  constructor() { this.x1 = 0; this.x2 = 0; this.y1 = 0; this.y2 = 0; this.b0 = 1; this.b1 = 0; this.b2 = 0; this.a1 = 0; this.a2 = 0; }
  setLP(freq, q = 0.707) {
    const f = clamp(freq, 20, SR * 0.45);
    const w0 = TAU * f / SR;
    const c = Math.cos(w0), s = Math.sin(w0);
    const alpha = s / (2 * Math.max(0.1, q));
    const a0 = 1 + alpha;
    this.b0 = ((1 - c) * 0.5) / a0;
    this.b1 = (1 - c) / a0;
    this.b2 = ((1 - c) * 0.5) / a0;
    this.a1 = (-2 * c) / a0;
    this.a2 = (1 - alpha) / a0;
  }
  setHP(freq, q = 0.707) {
    const f = clamp(freq, 20, SR * 0.45);
    const w0 = TAU * f / SR;
    const c = Math.cos(w0), s = Math.sin(w0);
    const alpha = s / (2 * Math.max(0.1, q));
    const a0 = 1 + alpha;
    this.b0 = ((1 + c) * 0.5) / a0;
    this.b1 = -(1 + c) / a0;
    this.b2 = ((1 + c) * 0.5) / a0;
    this.a1 = (-2 * c) / a0;
    this.a2 = (1 - alpha) / a0;
  }
  setBP(freq, q = 1.0) {
    const f = clamp(freq, 20, SR * 0.45);
    const w0 = TAU * f / SR;
    const c = Math.cos(w0), s = Math.sin(w0);
    const alpha = s / (2 * Math.max(0.1, q));
    const a0 = 1 + alpha;
    this.b0 = alpha / a0;
    this.b1 = 0;
    this.b2 = -alpha / a0;
    this.a1 = (-2 * c) / a0;
    this.a2 = (1 - alpha) / a0;
  }
  process(x) {
    const y = this.b0 * x + this.b1 * this.x1 + this.b2 * this.x2 - this.a1 * this.y1 - this.a2 * this.y2;
    this.x2 = this.x1; this.x1 = x;
    this.y2 = this.y1; this.y1 = y;
    return y;
  }
}

function ecrireWavMono(chemin, samples) {
  const n = samples.length;
  const buf = Buffer.alloc(44 + n * 2);
  buf.write('RIFF', 0);
  buf.writeUInt32LE(36 + n * 2, 4);
  buf.write('WAVE', 8);
  buf.write('fmt ', 12);
  buf.writeUInt32LE(16, 16);
  buf.writeUInt16LE(1, 20); // PCM
  buf.writeUInt16LE(1, 22); // mono
  buf.writeUInt32LE(SR, 24);
  buf.writeUInt32LE(SR * 2, 28);
  buf.writeUInt16LE(2, 32);
  buf.writeUInt16LE(16, 34);
  buf.write('data', 36);
  buf.writeUInt32LE(n * 2, 40);
  for (let i = 0; i < n; i++) {
    const v = Math.round(clamp(samples[i], -1, 1) * 32767);
    buf.writeInt16LE(v, 44 + i * 2);
  }
  fs.writeFileSync(chemin, buf);
}

function sauverSfx(nom, samples, peakTarget = 0.85) {
  // Normalisation douce + anti-clic aux bords
  let peak = 0;
  for (let i = 0; i < samples.length; i++) {
    const a = Math.abs(samples[i]);
    if (a > peak) peak = a;
  }
  const gain = peak > 1e-5 ? Math.min(peakTarget / peak, 3.0) : 1.0;
  const fadeIn = Math.min(Math.floor(SR * 0.002), samples.length >> 2);
  const fadeOut = Math.min(Math.floor(SR * 0.008), samples.length >> 2);
  for (let i = 0; i < samples.length; i++) {
    let g = gain;
    if (i < fadeIn) g *= i / fadeIn;
    if (i >= samples.length - fadeOut) g *= (samples.length - i) / fadeOut;
    samples[i] = softClip(samples[i] * g, 1.05);
  }
  ecrireWavMono(path.join(DIR_SFX, `${nom}.wav`), samples);
}

function sfxBuffer(durSec) { return new Float32Array(Math.round(durSec * SR)); }

function synthNotes(notes, { wave = 'tri', durPad = 0.25, reverb = 0.15 } = {}) {
  let maxT = 0;
  for (const [t, , d] of notes) maxT = Math.max(maxT, t + d);
  const buf = sfxBuffer(maxT + durPad);
  for (const [t0, midi, d, vol = 0.5] of notes) {
    const f = midiHz(midi);
    const i0 = Math.round(t0 * SR);
    const len = Math.round((d + 0.18) * SR);
    let p = 0;
    for (let i = 0; i < len && i0 + i < buf.length; i++) {
      const t = i / SR;
      const env = smoothstep(0, 0.006, t) * Math.exp(-t * (4.2 / Math.max(0.05, d)));
      p += f / SR;
      let v = 0;
      if (wave === 'tri') v = tri(p) * 0.65 + Math.sin(TAU * p) * 0.35;
      else if (wave === 'bell') v = Math.sin(TAU * p + 1.5 * Math.exp(-t * 8) * Math.sin(TAU * p * 2.0)) * 0.75 + Math.sin(TAU * p * 3.0) * 0.18 * Math.exp(-t * 10);
      else if (wave === 'sine') v = Math.sin(TAU * p) + 0.2 * Math.sin(TAU * p * 2) * Math.exp(-t * 8);
      else if (wave === 'saw') v = (saw(p) * 0.5 + tri(p) * 0.5) * (0.4 + 0.6 * Math.exp(-t * 6));
      else if (wave === 'chip') v = sqr(p, 0.25) * 0.55 + tri(p * 0.5) * 0.45;
      buf[i0 + i] += v * env * vol;
    }
  }
  if (reverb > 0) {
    const d1 = Math.round(0.065 * SR), d2 = Math.round(0.115 * SR);
    for (let i = d2; i < buf.length; i++) {
      buf[i] += buf[i - d1] * reverb + buf[i - d2] * reverb * 0.55;
    }
  }
  return buf;
}

function save(nom, buf, peak = 0.82) {
  sauverSfx(nom, buf, peak);
  console.log(`${nom}.wav`);
}

save('ui_survol', synthNotes([[0, 76, 0.032, 0.45]], { wave: 'sine', durPad: 0.02, reverb: 0 }), 0.48);

save('ui_valider', synthNotes([[0, 74, 0.055, 0.45], [0.045, 81, 0.09, 0.55]], { wave: 'tri', durPad: 0.06, reverb: 0.08 }), 0.70);

save('ui_retour', synthNotes([[0, 72, 0.055, 0.45], [0.045, 67, 0.08, 0.45]], { wave: 'tri', durPad: 0.05, reverb: 0.05 }), 0.62);

save('decompte', synthNotes([[0, 82, 0.035, 0.55]], { wave: 'tri', durPad: 0.02, reverb: 0 }), 0.68);

save('coup_envoi', synthNotes([[0, 84, 0.05, 0.55], [0.065, 88, 0.09, 0.65]], { wave: 'chip', durPad: 0.04, reverb: 0.05 }), 0.80);

save('but_pour', (() => {
  const rng = creerRng(704);
  const b = sfxBuffer(0.95);
  const bp = new Biquad();
  let p1 = 0, p2 = 0;
  for (let i = 0; i < b.length; i++) {
    const t = i / SR;
    const k = Math.sin(Math.PI * t / 0.95);
    if (i % 16 === 0) bp.setBP(280 + 2600 * k, 1.2);
    p1 += (165 + 220 * k) / SR;
    p2 += (330 + 440 * k) / SR;
    b[i] = softClip(bp.process(rng() * 2 - 1) * 0.65 + (Math.sin(TAU * p1) + saw(p2) * 0.35) * 0.55, 1.3) * k;
  }
  return b;
})(), 0.88);

save('but_contre', (() => {
  const rng = creerRng(806);
  const b = sfxBuffer(0.52);
  const lp = new Biquad(); lp.setLP(620, 1.1);
  let p = 0;
  for (let i = 0; i < b.length; i++) {
    const t = i / SR;
    p += (115 * Math.exp(-t * 9) + 32) / SR;
    const boom = Math.sin(TAU * p) * Math.exp(-t * 5.2) * 0.95;
    const debris = lp.process(rng() * 2 - 1) * Math.exp(-t * 7.5) * 0.75;
    b[i] = softClip(boom + debris, 1.8);
  }
  return b;
})(), 0.92);

save('victoire', synthNotes([
  [0, 69, 0.10, 0.5], [0.10, 73, 0.10, 0.5], [0.20, 76, 0.10, 0.55],
  [0.32, 81, 0.18, 0.6], [0.48, 76, 0.11, 0.5], [0.60, 81, 0.58, 0.7],
  [0.60, 73, 0.58, 0.45], [0.60, 69, 0.58, 0.45]
], { wave: 'saw', durPad: 0.4, reverb: 0.24 }), 0.86);

save('defaite', synthNotes([
  [0, 64, 0.24, 0.5], [0.24, 62, 0.24, 0.48], [0.48, 60, 0.26, 0.46],
  [0.74, 57, 0.70, 0.52], [0.74, 45, 0.70, 0.45]
], { wave: 'tri', durPad: 0.4, reverb: 0.28 }), 0.80);

save('demolition', (() => {
  const rng = creerRng(612);
  const b = sfxBuffer(0.42);
  const bp = new Biquad(); bp.setBP(2200, 1.4);
  let p = 0, p2 = 0;
  for (let i = 0; i < b.length; i++) {
    const t = i / SR;
    p += (300 * Math.exp(-t * 18) + 52) / SR;
    p2 += (midiHz(88) + 400 * Math.exp(-t * 35)) / SR;
    const boom = Math.sin(TAU * p) * Math.exp(-t * 9) * 0.95;
    const crunch = bp.process(rng() * 2 - 1) * Math.exp(-t * 16) * 0.85;
    const sting = (saw(p2) * 0.4 + Math.sin(TAU * p2) * 0.6) * Math.exp(-t * 8) * 0.55;
    b[i] = softClip(boom + crunch + sting, 1.8);
  }
  return b;
})(), 0.92);
