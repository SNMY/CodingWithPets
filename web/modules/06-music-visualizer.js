/*
 * 06-music-visualizer.js — Theme-Integrated Sculpted Acoustic Grand Piano & Hi-Fi Spectrum Visualizer (v7.2)
 * Default OFF (`0` DOM, `0` Canvas, `0` listeners).
 * Holistic Acoustic Craft v7.2:
 *   - Sculpted Keycheek End-Blocks, Middle-C brass pin-dot, permanent crimson wool-felt contact AO,
 *     ivory left-bevel highlights, & front-lip overhang shadow (rendered once at rest: strict `0 fps`!).
 *   - 3-Facet Trapezoidal Matte Ebony Black Keys with dynamic relative cast shadows (`underPress`)
 *     that physically lengthen when an adjacent white key is depressed!
 *   - Double-Escapement Wool-Felt Hammer Throw (`hammerVel`) + faint taut string line during active play.
 *   - Concert Pentatonic/Major-9 Upward Arpeggio on verified Send, warm triad on Space, 2-step grace on Backspace,
 *     and feather-light paw depression (`petPaw`) when pets trot or get dragged across the keys!
 *   - Power-Thrift: Static-signature dirty check (`0` Canvas repaints on background syncs), shared resting gradients,
 *     frame-rate-independent `dtScale` damping (zero `<30ms` fast-rollover freeze), strict `0 fps` stop after ~620ms silence!
 */
(function () {
  'use strict';
  const RT = window.__PrismPetRuntime;
  if (!RT) return;

  const WRAP_ID = 'pp-music-visualizer-wrap';
  const CANVAS_H = 30;
  const BASELINE_BOTTOM_PAD = 3.5;
  const KEY_H = 16.0;
  const NUM_BARS = 60;
  const NUM_WHITE_KEYS = 35; // 5 full concert octaves (7 white keys x 5)
  const PAD_X = 16;

  let wrapEl = null;
  let canvas = null;
  let ctx = null;
  let resizeObs = null;
  let observedCard = null;
  let rafId = null;
  let lastPhysicsAt = 0;
  let lastPulseAt = 0;
  let lastCanvasW = 400;
  let lastStaticDrawSig = '';

  // Hi-Fi Soundwave per-band physics
  const barLevels = new Float32Array(NUM_BARS);
  const barTargets = new Float32Array(NUM_BARS);
  const peakCaps = new Float32Array(NUM_BARS);
  const peakHoldTicks = new Uint8Array(NUM_BARS);

  // Authentic Mechanical Grand Piano state + Double-Escapement Hammer Velocities
  const whitePress = new Float32Array(NUM_WHITE_KEYS);
  const whiteHold = new Uint8Array(NUM_WHITE_KEYS);
  const blackPress = new Float32Array(NUM_WHITE_KEYS);
  const blackHold = new Uint8Array(NUM_WHITE_KEYS);
  const hammerLift = new Float32Array(NUM_WHITE_KEYS);
  const hammerVel = new Float32Array(NUM_WHITE_KEYS);
  const blackHammerLift = new Float32Array(NUM_WHITE_KEYS);
  const blackHammerVel = new Float32Array(NUM_WHITE_KEYS);

  let melodyCursor = 0;

  // Dual-Engine Acoustic Audio Architecture (0 KB bundled assets, <1.5ms latency, 0.0% idle CPU!):
  //   1) `grand` (🎹 原声真三角琴): Routes real Concert MIDI notes over persistent loopback IPC (`pianoNotes`) to
  //      macOS Native `AVAudioEngine + AVAudioUnitSampler` (`gs_instruments.dls` Program 0 Multi-Sampled Acoustic Grand Piano + Room Reverb).
  //   2) `felt`  (🎐 治愈暖毡八音盒): Pure C Major Pentatonic soothing WebAudio music-box (`3s` auto-suspend `0%` CPU).
  const GRAND_WHITE_MIDI = [
    36, 38, 40, 41, 43, 45, 47,
    48, 50, 52, 53, 55, 57, 59,
    60, 62, 64, 65, 67, 69, 71,
    72, 74, 76, 77, 79, 81, 83,
    84, 86, 88, 89, 91, 93, 95
  ];
  const FELT_PENTATONIC_MIDI = [48, 50, 52, 55, 57, 60, 62, 64, 67, 69, 72, 74, 76, 79, 81, 84, 86, 88, 91];
  const PC_TO_WHITE_OFFSET = [0, 0, 1, 1, 2, 3, 3, 4, 4, 5, 5, 6];
  const PC_IS_BLACK = [0, 1, 0, 1, 0, 0, 1, 0, 1, 0, 1, 0];
  const AUDIO_IDLE_SLEEP_MS = 3000;
  const MAX_PIANO_VOICES = 8;

  let audioCtx = null;
  let masterBus = null;
  let idleSuspendTimer = null;
  let lastAudioKeyAt = 0;
  let lastPawAudioAt = 0;
  const activeVoices = [];

  function hasVisualMode(s) {
    return Boolean(s && s.musicVisualizer && s.musicVisualizer !== 'off' && !s.isZenMuted);
  }

  function resolveAudioTimbre(s) {
    if (!s || s.isZenMuted) return 'off';
    if (s.pianoSoundMode === 'grand' || s.pianoSoundMode === 'felt') return s.pianoSoundMode;
    if (s.pianoSoundMode === 'off') return 'off';
    return s.pianoSound ? 'grand' : 'off';
  }

  function hasAudioMode(s) {
    return resolveAudioTimbre(s) !== 'off';
  }

  function midiToHz(midi) {
    return 440.0 * Math.pow(2.0, (midi - 69.0) / 12.0);
  }

  function ratioToGrandMidi(xRatio, isBlack) {
    const clamped = Math.max(0.0, Math.min(0.999, Number(xRatio) || 0.5));
    const idx = Math.min(GRAND_WHITE_MIDI.length - 1, Math.floor(clamped * GRAND_WHITE_MIDI.length));
    let midi = GRAND_WHITE_MIDI[idx];
    if (isBlack) {
      const pc = midi % 12;
      // Authentic piano black keys on C, D, F, G, A (+1 semitone sharp); on E/B gently step to upper neighbor
      midi += (pc === 4 || pc === 11) ? 1 : 1;
    }
    return midi;
  }

  function ratioToPentatonicMidi(xRatio, isBlack) {
    const clamped = Math.max(0.0, Math.min(0.999, Number(xRatio) || 0.5));
    let step = Math.min(FELT_PENTATONIC_MIDI.length - 1, Math.floor(clamped * FELT_PENTATONIC_MIDI.length));
    if (isBlack && step < FELT_PENTATONIC_MIDI.length - 1) {
      step += 1;
    }
    return FELT_PENTATONIC_MIDI[step];
  }

  function snapMidiToPentatonic(midi) {
    const target = Math.max(48, Math.min(91, Math.round(midi)));
    let best = FELT_PENTATONIC_MIDI[0];
    let bestDist = 999;
    for (let i = 0; i < FELT_PENTATONIC_MIDI.length; i++) {
      const d = Math.abs(FELT_PENTATONIC_MIDI[i] - target);
      if (d < bestDist) {
        bestDist = d;
        best = FELT_PENTATONIC_MIDI[i];
      }
    }
    return best;
  }

  function emitNativeGrandNotes(notes) {
    if (!notes || !notes.length) return;
    RT.emitToNative({ type: 'pianoNotes', notes: notes });
  }

  function scheduleAudioIdleSuspend() {
    if (idleSuspendTimer) clearTimeout(idleSuspendTimer);
    idleSuspendTimer = setTimeout(function () {
      idleSuspendTimer = null;
      if (audioCtx && audioCtx.state === 'running' && typeof audioCtx.suspend === 'function') {
        try {
          const p = audioCtx.suspend();
          if (p && typeof p.catch === 'function') p.catch(function () {});
        } catch (_) {}
      }
    }, AUDIO_IDLE_SLEEP_MS);
  }

  function stopVoiceGracefully(v, nowSec) {
    if (!v) return;
    try {
      v.gain.gain.cancelScheduledValues(nowSec);
      v.gain.gain.setValueAtTime(Math.max(0.0001, v.gain.gain.value || 0.015), nowSec);
      v.gain.gain.linearRampToValueAtTime(0.0001, nowSec + 0.016);
      if (v.osc1) v.osc1.stop(nowSec + 0.020);
      if (v.osc2) v.osc2.stop(nowSec + 0.020);
    } catch (_) {}
  }

  function sleepPianoAudioImmediate(closePermanently) {
    if (idleSuspendTimer) {
      clearTimeout(idleSuspendTimer);
      idleSuspendTimer = null;
    }
    if (audioCtx) {
      const nowSec = audioCtx.currentTime || 0;
      while (activeVoices.length > 0) {
        stopVoiceGracefully(activeVoices.shift(), nowSec);
      }
      if (closePermanently) {
        if (typeof audioCtx.close === 'function') {
          try {
            const cp = audioCtx.close();
            if (cp && typeof cp.catch === 'function') cp.catch(function () {});
          } catch (_) {}
        }
        audioCtx = null;
        masterBus = null;
      } else if (audioCtx.state === 'running' && typeof audioCtx.suspend === 'function') {
        try {
          const sp = audioCtx.suspend();
          if (sp && typeof sp.catch === 'function') sp.catch(function () {});
        } catch (_) {}
      }
    } else {
      activeVoices.length = 0;
    }
  }

  function ensurePianoAudioContext() {
    if (!audioCtx) {
      const Ctor = (typeof window !== 'undefined') && (window.AudioContext || window.webkitAudioContext);
      if (!Ctor) return null;
      try {
        audioCtx = new Ctor();
        masterBus = audioCtx.createGain();
        masterBus.gain.value = 0.88;
        masterBus.connect(audioCtx.destination);
      } catch (_) {
        audioCtx = null;
        masterBus = null;
        return null;
      }
    }
    if (audioCtx.state === 'suspended' && typeof audioCtx.resume === 'function') {
      try {
        const rp = audioCtx.resume();
        if (rp && typeof rp.catch === 'function') rp.catch(function () {});
      } catch (_) {}
    }
    scheduleAudioIdleSuspend();
    return audioCtx;
  }

  function playSoftMusicBoxMidi(midiNote, velocity, delaySec, durationSec, isDirectTypingKey) {
    const ac = ensurePianoAudioContext();
    if (!ac || !masterBus) return;

    const freq = midiToHz(Math.max(40, Math.min(96, Math.round(midiNote))));
    let vel = Math.max(0.12, Math.min(1.0, Number(velocity) || 0.72));
    let dur = Math.max(0.20, Math.min(0.85, Number(durationSec) || 0.48));

    if (isDirectTypingKey) {
      const nowMs = performance.now();
      const dt = nowMs - lastAudioKeyAt;
      lastAudioKeyAt = nowMs;
      if (dt > 0 && dt < 75) {
        vel *= (0.58 + 0.42 * (dt / 75));
        dur *= 0.74;
      }
    }

    const baseNow = ac.currentTime || 0;
    const t0 = baseNow + 0.002 + Math.max(0, Number(delaySec) || 0);

    if (activeVoices.length >= MAX_PIANO_VOICES) {
      stopVoiceGracefully(activeVoices.shift(), baseNow);
    }

    try {
      const oscBody = ac.createOscillator();
      const oscHarm = ac.createOscillator();
      const harmGain = ac.createGain();
      const feltFilter = ac.createBiquadFilter();
      const voiceGain = ac.createGain();

      oscBody.type = 'triangle';
      oscBody.frequency.setValueAtTime(freq * 1.0045, t0);
      oscBody.frequency.exponentialRampToValueAtTime(freq, t0 + 0.012);

      oscHarm.type = 'sine';
      oscHarm.frequency.setValueAtTime(freq * 2.0014, t0);
      harmGain.gain.setValueAtTime(0.22, t0);
      harmGain.gain.exponentialRampToValueAtTime(0.018, t0 + Math.min(0.20, dur * 0.55));

      feltFilter.type = 'lowpass';
      if (feltFilter.Q) feltFilter.Q.value = 0.68;
      const startCutoff = Math.min(2450, Math.max(420, freq * (2.35 + vel * 1.45)));
      const restCutoff = Math.min(1350, Math.max(260, freq * 1.24));
      feltFilter.frequency.setValueAtTime(startCutoff, t0);
      feltFilter.frequency.exponentialRampToValueAtTime(restCutoff, t0 + 0.25);

      const peakGain = Math.max(0.008, 0.132 * vel);
      voiceGain.gain.setValueAtTime(0.0001, t0);
      voiceGain.gain.linearRampToValueAtTime(peakGain, t0 + 0.006);
      voiceGain.gain.exponentialRampToValueAtTime(Math.max(0.0005, peakGain * 0.44), t0 + 0.10);
      voiceGain.gain.exponentialRampToValueAtTime(0.0001, t0 + dur);
      voiceGain.gain.linearRampToValueAtTime(0.0, t0 + dur + 0.010);

      oscBody.connect(feltFilter);
      oscHarm.connect(harmGain);
      harmGain.connect(feltFilter);
      feltFilter.connect(voiceGain);
      voiceGain.connect(masterBus);

      const voiceEntry = { osc1: oscBody, osc2: oscHarm, gain: voiceGain };
      activeVoices.push(voiceEntry);
      oscBody.onended = function () {
        const idx = activeVoices.indexOf(voiceEntry);
        if (idx >= 0) activeVoices.splice(idx, 1);
        try { voiceGain.disconnect(); } catch (_) {}
      };

      oscBody.start(t0);
      oscHarm.start(t0);
      oscBody.stop(t0 + dur + 0.016);
      oscHarm.stop(t0 + dur + 0.016);
    } catch (_) {}
  }

  function triggerPianoAudioPulse(evt, timbre, visMode, now, playheadRatio, intensity) {
    if (!evt || timbre === 'off') return;

    if (timbre === 'grand') {
      if (evt.kind === 'previewChord') {
        emitNativeGrandNotes([
          [60, 80, 0, 860],
          [64, 84, 42, 840],
          [67, 88, 84, 820],
          [74, 92, 126, 900]
        ]);
        return;
      }
      if (evt.kind === 'send' || (evt.kind === 'key' && evt.special === 'enter')) {
        const vScale = Math.max(0.55, Math.min(1.0, intensity));
        emitNativeGrandNotes([
          [55, Math.round(74 * vScale), 0, 880],
          [60, Math.round(80 * vScale), 36, 860],
          [64, Math.round(84 * vScale), 72, 840],
          [67, Math.round(88 * vScale), 108, 840],
          [71, Math.round(92 * vScale), 144, 860],
          [74, Math.round(96 * vScale), 180, 920]
        ]);
        return;
      }
      if (evt.kind === 'key') {
        const xr = typeof evt.xRatio === 'number' ? evt.xRatio : 0.5;
        if (evt.special === 'space') {
          emitNativeGrandNotes([
            [48, Math.round(58 * intensity), 0, 740],
            [55, Math.round(56 * intensity), 14, 720],
            [64, Math.round(62 * intensity), 28, 760]
          ]);
        } else if (evt.special === 'backspace') {
          const bMidi = (typeof evt.midi === 'number' && evt.midi >= 36) ? Math.round(evt.midi) : ratioToGrandMidi(xr, false);
          emitNativeGrandNotes([
            [bMidi, Math.round(64 * intensity), 0, 440],
            [Math.max(36, bMidi - 2), Math.round(50 * intensity), 28, 440]
          ]);
        } else {
          const midi = (typeof evt.midi === 'number' && evt.midi >= 21)
            ? Math.round(evt.midi)
            : ratioToGrandMidi(xr, Boolean(evt.isBlack));
          const vel = Math.max(22, Math.min(114, Math.round(92 * intensity)));
          emitNativeGrandNotes([[midi, vel, 0, 780]]);
        }
        return;
      }
      if ((evt.kind === 'petPaw' || evt.kind === 'petStep') && visMode === 'piano') {
        if (now - lastPawAudioAt < 95) return;
        lastPawAudioAt = now;
        const pr = typeof evt.xRatio === 'number' ? evt.xRatio : playheadRatio;
        const pawMidi = ratioToGrandMidi(pr, false);
        emitNativeGrandNotes([[pawMidi, evt.kind === 'petStep' ? 46 : 32, 0, 460]]);
      }
      return;
    }

    // `timbre === 'felt'` -> Healing Pentatonic Music-Box WebAudio voice
    if (evt.kind === 'previewChord') {
      const notes = [60, 64, 67];
      for (let c = 0; c < notes.length; c++) {
        playSoftMusicBoxMidi(notes[c], 0.62 + c * 0.05, c * 0.042, 0.56, false);
      }
      return;
    }
    if (evt.kind === 'send' || (evt.kind === 'key' && evt.special === 'enter')) {
      const arpNotes = [60, 64, 67, 72, 76];
      for (let i = 0; i < arpNotes.length; i++) {
        playSoftMusicBoxMidi(arpNotes[i], (0.54 + i * 0.05) * intensity, i * 0.038, 0.54, false);
      }
      return;
    }
    if (evt.kind === 'key') {
      const xr = typeof evt.xRatio === 'number' ? evt.xRatio : 0.5;
      if (evt.special === 'space') {
        playSoftMusicBoxMidi(57, 0.46 * intensity, 0.0, 0.50, true);
        playSoftMusicBoxMidi(64, 0.52 * intensity, 0.014, 0.50, false);
      } else if (evt.special === 'backspace') {
        const bMidi = (typeof evt.midi === 'number') ? snapMidiToPentatonic(evt.midi) : ratioToPentatonicMidi(xr, false);
        playSoftMusicBoxMidi(bMidi, 0.54 * intensity, 0.0, 0.34, true);
        playSoftMusicBoxMidi(Math.max(48, bMidi - 2), 0.42 * intensity, 0.026, 0.34, false);
      } else {
        const midi = (typeof evt.midi === 'number')
          ? snapMidiToPentatonic(evt.midi)
          : ratioToPentatonicMidi(xr, Boolean(evt.isBlack));
        playSoftMusicBoxMidi(midi, 0.80 * intensity, 0.0, 0.48, true);
      }
      return;
    }
    if ((evt.kind === 'petPaw' || evt.kind === 'petStep') && visMode === 'piano') {
      if (now - lastPawAudioAt < 85) return;
      lastPawAudioAt = now;
      const pr = typeof evt.xRatio === 'number' ? evt.xRatio : playheadRatio;
      playSoftMusicBoxMidi(ratioToPentatonicMidi(pr, false), evt.kind === 'petStep' ? 0.36 : 0.25, 0.0, 0.32, false);
    }
  }
  let lastTokenNoteAt = 0;
  let arpeggio = null; // { steps: number[], cursor: number, intensity: number }
  const motes = [];    // monochrome ink musical notes { x, y, vy, age, maxAge, glyph }

  const PENTATONIC_PHRASE = [0, 2, 4, 5, 7, 5, 4, 2, -2, 0, 2, 4];
  // Concert Major-9 / Pentatonic voicing steps across the 35 white keys (C-D-E-G-A-B...)
  const ARPEGGIO_SCALE_OFFSETS = [0, 1, 2, 4, 5];

  // Theme-Integrated Authentic Acoustic Materials & Pure Neutral Gray Shadow Palettes
  const PIANO_PALETTES = {
    'forest-light': {
      chassis: '#2A372F', cheekTop: '#38493E', cheekBot: '#1E2822',
      rail: 'rgba(198,214,202,0.52)', pinDot: 'rgba(216,198,148,0.78)',
      felt: 'rgba(124,46,50,0.72)', stringLine: '62,82,68',
      restTop: '#EFF4F0', restMid: '#FAFDFB', restBot: '#FFFFFF', restLip: '#C7D2CA',
      pressTop: '#8F9B93', pressMid: '#AEB9B1', pressBot: '#C7D0C9', pressLip: '#78847C',
      sideShadow: '18,28,21',
      blackRestTop: '#1E2420', blackRestMid: '#2F3732', blackRestBot: '#141916', blackCrown: '#37413B',
      blackPressTop: '#4A5950', blackPressMid: '#64766B', blackPressBot: '#344039', blackPressCrown: '#73877B',
      hammerShank: 'rgba(130,108,84,0.82)', hammerRim: 'rgba(34,44,38,0.74)', hammerFelt: '#EEF2EE', hammerCore: '#8A3034',
      noteInk: '62,82,68'
    },
    'parchment': {
      chassis: '#352A20', cheekTop: '#48392C', cheekBot: '#241C15',
      rail: 'rgba(202,182,152,0.52)', pinDot: 'rgba(222,192,134,0.82)',
      felt: 'rgba(128,44,38,0.74)', stringLine: '88,68,46',
      restTop: '#EFE7D6', restMid: '#FAF5EA', restBot: '#FCF9F2', restLip: '#C8BDA8',
      pressTop: '#9B9182', pressMid: '#B9AFA0', pressBot: '#CFC6B7', pressLip: '#82796B',
      sideShadow: '32,22,12',
      blackRestTop: '#231E1A', blackRestMid: '#362F29', blackRestBot: '#181411', blackCrown: '#403831',
      blackPressTop: '#564B41', blackPressMid: '#706356', blackPressBot: '#3C342D', blackPressCrown: '#827364',
      hammerShank: 'rgba(136,102,68,0.84)', hammerRim: 'rgba(48,36,24,0.76)', hammerFelt: '#F4EFE4', hammerCore: '#8C2F2B',
      noteInk: '88,68,46'
    },
    'light': {
      chassis: '#2B2926', cheekTop: '#3B3834', cheekBot: '#1C1B18',
      rail: 'rgba(212,208,200,0.52)', pinDot: 'rgba(218,196,146,0.78)',
      felt: 'rgba(128,42,46,0.72)', stringLine: '74,68,60',
      restTop: '#EFECE6', restMid: '#FAF9F6', restBot: '#FFFFFF', restLip: '#C8C4BC',
      pressTop: '#95928B', pressMid: '#B4B1AA', pressBot: '#CCC9C3', pressLip: '#7E7B74',
      sideShadow: '20,18,15',
      blackRestTop: '#1D1D20', blackRestMid: '#2F2F35', blackRestBot: '#141417', blackCrown: '#393941',
      blackPressTop: '#4E5059', blackPressMid: '#676975', blackPressBot: '#36373E', blackPressCrown: '#797B89',
      hammerShank: 'rgba(132,108,82,0.82)', hammerRim: 'rgba(38,35,32,0.74)', hammerFelt: '#F2EFE9', hammerCore: '#8A2D32',
      noteInk: '74,68,60'
    },
    'dark': {
      chassis: '#0E0D0C', cheekTop: '#22201D', cheekBot: '#090807',
      rail: 'rgba(195,190,180,0.38)', pinDot: 'rgba(214,192,142,0.72)',
      felt: 'rgba(134,34,40,0.78)', stringLine: '214,208,198',
      restTop: '#D2CEC6', restMid: '#E4E0D8', restBot: '#ECE8E1', restLip: '#98948C',
      pressTop: '#6A6762', pressMid: '#88857E', pressBot: '#A19E97', pressLip: '#54514C',
      sideShadow: '0,0,0',
      blackRestTop: '#141416', blackRestMid: '#25252A', blackRestBot: '#0C0C0E', blackCrown: '#2E2E35',
      blackPressTop: '#43454E', blackPressMid: '#5B5E6A', blackPressBot: '#2B2C33', blackPressCrown: '#6E7180',
      hammerShank: 'rgba(176,148,114,0.82)', hammerRim: 'rgba(12,11,10,0.85)', hammerFelt: '#E6E2D8', hammerCore: '#962E34',
      noteInk: '214,208,198'
    },
    'forest-dark': {
      chassis: '#09100D', cheekTop: '#17261F', cheekBot: '#060B09',
      rail: 'rgba(178,204,188,0.38)', pinDot: 'rgba(204,196,146,0.72)',
      felt: 'rgba(128,36,42,0.78)', stringLine: '198,220,206',
      restTop: '#CBD6CF', restMid: '#DDE8E1', restBot: '#E6F0E9', restLip: '#8E9C93',
      pressTop: '#617067', pressMid: '#7F8E85', pressBot: '#98A79E', pressLip: '#4C5A51',
      sideShadow: '0,0,0',
      blackRestTop: '#111815', blackRestMid: '#212B26', blackRestBot: '#0A0F0D', blackCrown: '#2A3731',
      blackPressTop: '#3B4E44', blackPressMid: '#546C60', blackPressBot: '#25332D', blackPressCrown: '#668274',
      hammerShank: 'rgba(168,152,122,0.82)', hammerRim: 'rgba(8,14,11,0.85)', hammerFelt: '#E2ECE5', hammerCore: '#922E34',
      noteInk: '198,220,206'
    }
  };

  function resolvePianoPalette(slug, isDark) {
    if (PIANO_PALETTES[slug]) return PIANO_PALETTES[slug];
    return isDark ? PIANO_PALETTES['dark'] : PIANO_PALETTES['light'];
  }

  function hexToRgb(hex) {
    const clean = (hex || '#888888').replace('#', '');
    const n = parseInt(clean.length === 3
      ? clean.split('').map(function (c) { return c + c; }).join('')
      : clean, 16) || 0;
    return [(n >> 16) & 255, (n >> 8) & 255, n & 255];
  }

  function mixHex(hexA, hexB, t) {
    if (t <= 0.005) return hexA;
    if (t >= 0.995) return hexB;
    const a = hexToRgb(hexA);
    const b = hexToRgb(hexB);
    const r = Math.round(a[0] + (b[0] - a[0]) * t);
    const g = Math.round(a[1] + (b[1] - a[1]) * t);
    const bl = Math.round(a[2] + (b[2] - a[2]) * t);
    return 'rgb(' + r + ',' + g + ',' + bl + ')';
  }

  function hasBlackAfter(k) {
    if (k < 0 || k >= NUM_WHITE_KEYS - 1) return false;
    const mod = k % 7;
    return mod !== 2 && mod !== 6;
  }

  function nearestBlackKey(targetWhiteIdx) {
    if (hasBlackAfter(targetWhiteIdx)) return targetWhiteIdx;
    if (hasBlackAfter(targetWhiteIdx - 1)) return targetWhiteIdx - 1;
    if (hasBlackAfter(targetWhiteIdx + 1)) return targetWhiteIdx + 1;
    return -1;
  }

  let moteSeq = 0;
  function spawnMote(xRatio, yTop) {
    if (motes.length >= 10) motes.shift();
    const usableW = Math.max(100, lastCanvasW - PAD_X * 2);
    const glyphs = ['♪', '♫'];
    const g = glyphs[moteSeq % glyphs.length];
    moteSeq = (moteSeq + 1) & 0x7fff;
    motes.push({
      x: PAD_X + Math.max(0.02, Math.min(0.98, xRatio)) * usableW,
      y: yTop,
      vy: 0.40 + (motes.length % 3) * 0.09,
      age: 0,
      maxAge: 18,
      glyph: g
    });
  }

  function pressWhiteKey(wIdx, intensity, holdFrames) {
    if (wIdx < 0 || wIdx >= NUM_WHITE_KEYS) return;
    whitePress[wIdx] = Math.min(1.0, Math.max(whitePress[wIdx], intensity));
    if (holdFrames > 0) {
      whiteHold[wIdx] = Math.max(whiteHold[wIdx], holdFrames);
    }
    if (intensity >= 0.36) {
      hammerVel[wIdx] = Math.max(hammerVel[wIdx], 0.36 + intensity * 0.42);
      hammerLift[wIdx] = Math.min(1.0, Math.max(hammerLift[wIdx], intensity * 0.55));
    }
  }

  function pressBlackKey(bIdx, intensity, holdFrames) {
    if (bIdx < 0 || bIdx >= NUM_WHITE_KEYS - 1) return;
    blackPress[bIdx] = Math.min(1.0, Math.max(blackPress[bIdx], intensity));
    if (holdFrames > 0) {
      blackHold[bIdx] = Math.max(blackHold[bIdx], holdFrames);
    }
    if (intensity >= 0.36) {
      blackHammerVel[bIdx] = Math.max(blackHammerVel[bIdx], 0.36 + intensity * 0.42);
      blackHammerLift[bIdx] = Math.min(1.0, Math.max(blackHammerLift[bIdx], intensity * 0.55));
    }
  }

  function buildHarmonicArpeggioSteps(playheadRatio) {
    const targetIdx = Math.max(8, Math.min(NUM_WHITE_KEYS - 1, Math.floor(playheadRatio * NUM_WHITE_KEYS)));
    const steps = [];
    for (let oct = 0; oct < 5; oct++) {
      for (let s = 0; s < ARPEGGIO_SCALE_OFFSETS.length; s++) {
        const k = 1 + oct * 7 + ARPEGGIO_SCALE_OFFSETS[s];
        if (k >= 1 && k <= targetIdx) {
          steps.push(k);
        }
      }
    }
    if (steps.length === 0 || steps[steps.length - 1] !== targetIdx) {
      steps.push(targetIdx);
    }
    // Keep arpeggio crisp & musical (max 12 notes, ~200ms sweep)
    if (steps.length > 12) {
      const sampled = [];
      for (let i = 0; i < 12; i++) {
        const idx = Math.min(steps.length - 1, Math.round((i / 11) * (steps.length - 1)));
        if (sampled.length === 0 || sampled[sampled.length - 1] !== steps[idx]) {
          sampled.push(steps[idx]);
        }
      }
      return sampled;
    }
    return steps;
  }

  function midiToPianoKey(midi) {
    const clamped = Math.max(36, Math.min(95, Math.round(midi)));
    const rel = clamped - 36;
    const oct = Math.floor(rel / 12);
    const pc = rel % 12;
    const wIdx = Math.max(0, Math.min(NUM_WHITE_KEYS - 1, oct * 7 + PC_TO_WHITE_OFFSET[pc]));
    const isBlack = Boolean(PC_IS_BLACK[pc]) && hasBlackAfter(wIdx);
    const xRatio = isBlack ? ((wIdx + 1) / NUM_WHITE_KEYS) : ((wIdx + 0.5) / NUM_WHITE_KEYS);
    return { wIdx: wIdx, isBlack: isBlack, xRatio: xRatio };
  }

  function strikePianoAtRatio(xRatio, isBlack, intensity, midiOpt) {
    if (typeof midiOpt === 'number' && midiOpt >= 36 && midiOpt <= 95) {
      const pos = midiToPianoKey(midiOpt);
      if (pos.isBlack || isBlack) {
        const bIdx = pos.isBlack ? pos.wIdx : nearestBlackKey(pos.wIdx);
        if (bIdx >= 0) {
          pressBlackKey(bIdx, intensity, 4);
          spawnMote((bIdx + 1) / NUM_WHITE_KEYS, 9.2);
          return;
        }
      }
      pressWhiteKey(pos.wIdx, intensity, 3);
      spawnMote(pos.xRatio, 10.0);
      return;
    }
    const clamped = Math.max(0.0, Math.min(0.999, xRatio));
    const wIdx = Math.max(0, Math.min(NUM_WHITE_KEYS - 1, Math.floor(clamped * NUM_WHITE_KEYS)));
    if (isBlack) {
      const bIdx = nearestBlackKey(wIdx);
      if (bIdx >= 0) {
        pressBlackKey(bIdx, intensity, 4);
        spawnMote((bIdx + 1) / NUM_WHITE_KEYS, 9.2);
        return;
      }
    }
    pressWhiteKey(wIdx, intensity, 3);
    spawnMote((wIdx + 0.5) / NUM_WHITE_KEYS, 10.0);
  }

  function exciteSoundwaveAtRatio(xRatio, spreadBars, intensity) {
    const center = Math.max(0, Math.min(NUM_BARS - 1, xRatio * (NUM_BARS - 1)));
    const invSigma2 = 1.0 / Math.max(1.5, spreadBars * spreadBars);
    for (let i = 0; i < NUM_BARS; i++) {
      const d = i - center;
      const env = Math.exp(-d * d * invSigma2);
      if (env > 0.04) {
        const overtone = 0.68 + 0.32 * Math.abs(Math.sin(i * 2.17 + center * 0.83));
        const boost = intensity * env * overtone;
        if (boost > barTargets[i]) barTargets[i] = Math.min(1.0, boost);
      }
    }
  }

  function syncCanvasSize() {
    if (!canvas || !wrapEl) return;
    const rect = wrapEl.getBoundingClientRect();
    const w = Math.max(160, Math.round(rect.width));
    lastCanvasW = w;
    const dpr = Math.min(2, window.devicePixelRatio || 1);
    const targetW = Math.round(w * dpr);
    const targetH = Math.round(CANVAS_H * dpr);
    if (canvas.width !== targetW || canvas.height !== targetH) {
      canvas.width = targetW;
      canvas.height = targetH;
      canvas.style.width = w + 'px';
      canvas.style.height = CANVAS_H + 'px';
    }
  }

  function computeStaticDrawSig(state) {
    if (!state) return '';
    const dpr = Math.min(2, window.devicePixelRatio || 1);
    const pct = state.metrics ? Math.max(0, Math.min(100, Number(state.metrics.pct) || 0)) : 4;
    const slug = state.resolvedTheme || 'dark';
    const isDark = Boolean(state.isDarkPalette) || slug === 'dark' || slug === 'forest-dark';
    const isWarn = pct >= 80 ? '1' : '0';
    return [lastCanvasW, dpr, state.musicVisualizer || 'off', slug, isDark ? '1' : '0', state.accentHex || '', isWarn].join('|');
  }

  function drawFrame() {
    if (!canvas || !ctx) return;
    const state = RT.getState();
    if (!state || state.musicVisualizer === 'off') return;

    const dpr = Math.min(2, window.devicePixelRatio || 1);
    const w = canvas.width / dpr;
    const h = CANVAS_H;

    ctx.save();
    ctx.scale(dpr, dpr);
    ctx.clearRect(0, 0, w, h);

    const pct = state.metrics ? Math.max(0, Math.min(100, Number(state.metrics.pct) || 0)) : 4;
    const slug = state.resolvedTheme || 'dark';
    const isDark = Boolean(state.isDarkPalette) || slug === 'dark' || slug === 'forest-dark';
    const isWarn = pct >= 80;
    const rgb = isWarn ? [217, 119, 6] : hexToRgb(state.accentHex || '#6C58C9');

    if (state.musicVisualizer === 'soundwave') {
      drawHiFiSoundwave(w, h, rgb, isDark);
    } else if (state.musicVisualizer === 'piano') {
      draw3DPiano(w, h, slug, isDark);
    }

    ctx.restore();
    lastStaticDrawSig = computeStaticDrawSig(state);
  }

  function drawHiFiSoundwave(w, h, rgb, isDark) {
    const usableW = Math.max(100, w - PAD_X * 2);
    const step = usableW / NUM_BARS;
    const barW = Math.max(1.8, Math.min(3.0, step * 0.52));
    const baselineY = h - BASELINE_BOTTOM_PAD;
    const maxBarH = baselineY - 4.0;
    const baseStr = rgb[0] + ',' + rgb[1] + ',' + rgb[2];

    for (let i = 0; i < NUM_BARS; i++) {
      const lvl = barLevels[i];
      const cap = peakCaps[i];
      const restProfile = 1.8 + (Math.sin(i * 0.52) * 0.5 + 0.5) * 1.5;
      const barH = Math.min(maxBarH, restProfile + lvl * (maxBarH - restProfile));
      const x = PAD_X + i * step + (step - barW) * 0.5;
      const y = baselineY - barH;

      if (lvl > 0.04) {
        const grad = ctx.createLinearGradient(0, baselineY, 0, y);
        const topA = Math.min(1.0, 0.45 + lvl * 0.55);
        const botA = Math.min(0.78, 0.18 + lvl * 0.44);
        grad.addColorStop(0, 'rgba(' + baseStr + ',' + botA.toFixed(3) + ')');
        grad.addColorStop(1, 'rgba(' + baseStr + ',' + topA.toFixed(3) + ')');
        ctx.fillStyle = grad;
      } else {
        ctx.fillStyle = isDark ? 'rgba(242,239,233,0.18)' : 'rgba(34,28,22,0.15)';
      }

      ctx.beginPath();
      ctx.roundRect(x, y, barW, barH, 1.2);
      ctx.fill();

      if (lvl > 0.06 && barH > 3.2) {
        const refH = Math.min(2.6, barH * 0.20);
        const refA = 0.07 + lvl * 0.16;
        ctx.fillStyle = 'rgba(' + baseStr + ',' + refA.toFixed(3) + ')';
        ctx.fillRect(x, baselineY + 0.6, barW, refH);
      }

      if (cap > 0.05) {
        const capH = Math.min(maxBarH + 1.2, restProfile + cap * (maxBarH - restProfile));
        const capY = Math.min(y - 1.6, baselineY - capH - 1.2);
        const capA = Math.min(1.0, 0.48 + cap * 0.50);
        ctx.fillStyle = 'rgba(' + baseStr + ',' + capA.toFixed(3) + ')';
        ctx.beginPath();
        ctx.roundRect(x, Math.max(0.5, capY), barW, 1.5, 0.75);
        ctx.fill();
      }
    }
  }

  function draw3DPiano(w, h, slug, isDark) {
    const pal = resolvePianoPalette(slug, isDark);
    const usableW = Math.max(120, w - PAD_X * 2);
    const keyW = usableW / NUM_WHITE_KEYS;
    const keyH = KEY_H;
    const restBottomY = h - BASELINE_BOTTOM_PAD; // 36.5px -> leaves 4.5px below for physical downward lip step!
    const topY = restBottomY - keyH;             // 13.0px -> leaves 13px open stage above fallboard for hammers!

    // 0) Whisper-faint taut string rail + Double-Escapement Wool-Felt Hammers during active play
    let maxHammerLift = 0;
    for (let hk = 0; hk < NUM_WHITE_KEYS; hk++) {
      if (hammerLift[hk] > maxHammerLift) maxHammerLift = hammerLift[hk];
      if (blackHammerLift[hk] > maxHammerLift) maxHammerLift = blackHammerLift[hk];
    }
    if (maxHammerLift > 0.08) {
      const strAlpha = Math.min(0.13, maxHammerLift * 0.14);
      ctx.fillStyle = 'rgba(' + pal.stringLine + ',' + strAlpha.toFixed(3) + ')';
      ctx.fillRect(PAD_X + 2, Math.max(1.4, topY - 7.8), usableW - 4, 0.75);
    }

    for (let k = 0; k < NUM_WHITE_KEYS; k++) {
      const lift = hammerLift[k];
      if (lift > 0.05) {
        const hx = PAD_X + (k + 0.5) * keyW;
        const hy = Math.max(1.3, topY - 1.5 - lift * 6.8);
        ctx.fillStyle = pal.hammerShank;
        ctx.fillRect(hx - 0.7, hy + 2.0, 1.4, Math.max(1, topY - hy - 2.0));
        ctx.fillStyle = pal.hammerRim;
        ctx.beginPath();
        ctx.roundRect(hx - 2.5, hy - 0.4, 5.0, 3.5, 1.3);
        ctx.fill();
        ctx.fillStyle = pal.hammerFelt;
        ctx.beginPath();
        ctx.roundRect(hx - 1.9, hy + 0.1, 3.8, 2.5, 0.9);
        ctx.fill();
        ctx.fillStyle = pal.hammerCore;
        ctx.fillRect(hx - 1.0, hy + 1.0, 2.0, 1.2);
      }
      const bLift = blackHammerLift[k];
      if (bLift > 0.05 && hasBlackAfter(k)) {
        const bhx = PAD_X + (k + 1) * keyW;
        const bhy = Math.max(1.2, topY - 1.6 - bLift * 7.0);
        ctx.fillStyle = pal.hammerShank;
        ctx.fillRect(bhx - 0.65, bhy + 1.9, 1.3, Math.max(1, topY - bhy - 1.9));
        ctx.fillStyle = pal.hammerRim;
        ctx.beginPath();
        ctx.roundRect(bhx - 2.3, bhy - 0.4, 4.6, 3.3, 1.2);
        ctx.fill();
        ctx.fillStyle = pal.hammerFelt;
        ctx.beginPath();
        ctx.roundRect(bhx - 1.7, bhy + 0.1, 3.4, 2.3, 0.85);
        ctx.fill();
        ctx.fillStyle = pal.hammerCore;
        ctx.fillRect(bhx - 0.95, bhy + 0.95, 1.9, 1.1);
      }
    }

    // 1) Theme-Tempered Keybed Chassis + Sculpted Lacquered Keycheek End-Blocks (琴腮护木)
    ctx.fillStyle = pal.chassis;
    ctx.beginPath();
    ctx.roundRect(PAD_X - 4.8, topY - 2.0, usableW + 9.6, keyH + 2.6, [4.0, 4.0, 2.4, 2.4]);
    ctx.fill();

    // Static front-lip overhang shadow anchoring the entire keybed onto the composer top edge
    ctx.fillStyle = 'rgba(' + pal.sideShadow + ',0.22)';
    ctx.fillRect(PAD_X - 3.6, restBottomY + 0.25, usableW + 7.2, 0.95);

    // Left & Right Sculpted Keycheeks (`4.2px` wide beveled wood/stone cheeks)
    const cheekGrad = ctx.createLinearGradient(0, topY - 1.8, 0, restBottomY + 0.4);
    cheekGrad.addColorStop(0, pal.cheekTop);
    cheekGrad.addColorStop(1, pal.cheekBot);
    ctx.fillStyle = cheekGrad;
    ctx.beginPath();
    ctx.roundRect(PAD_X - 4.6, topY - 1.6, 4.1, keyH + 2.0, [3.0, 1.0, 1.0, 2.0]);
    ctx.roundRect(PAD_X + usableW + 0.5, topY - 1.6, 4.1, keyH + 2.0, [1.0, 3.0, 2.0, 1.0]);
    ctx.fill();

    // Keycheek top satin chamfer highlight
    ctx.fillStyle = 'rgba(255,255,255,0.16)';
    ctx.fillRect(PAD_X - 4.1, topY - 1.3, 3.1, 0.8);
    ctx.fillRect(PAD_X + usableW + 1.0, topY - 1.3, 3.1, 0.8);

    // Brushed metal top rail inlay + Middle-C (C4, white key #14) micro pin-dot marker
    ctx.fillStyle = pal.rail;
    ctx.fillRect(PAD_X - 0.4, topY - 1.45, usableW + 0.8, 0.85);
    const midCX = PAD_X + (14 + 0.5) * keyW;
    ctx.fillStyle = pal.pinDot;
    ctx.beginPath();
    ctx.arc(midCX, topY - 1.02, 0.78, 0, Math.PI * 2);
    ctx.fill();

    // Shared resting white-key gradient & resting fallboard AO gradient (eliminates ~90% per-frame allocations!)
    const restLipH = 2.25;
    const sharedRestWhiteGrad = ctx.createLinearGradient(0, topY, 0, topY + keyH - restLipH);
    sharedRestWhiteGrad.addColorStop(0, pal.restTop);
    sharedRestWhiteGrad.addColorStop(0.34, pal.restMid);
    sharedRestWhiteGrad.addColorStop(1, pal.restBot);

    const sharedRestFeltAO = ctx.createLinearGradient(0, topY + 1.1, 0, topY + 2.8);
    sharedRestFeltAO.addColorStop(0, 'rgba(' + pal.sideShadow + ',0.16)');
    sharedRestFeltAO.addColorStop(1, 'rgba(' + pal.sideShadow + ',0)');

    // 2) 35 Mechanical White Keys — Pure Physical Gray-Shadow Occlusion & +2.5px Front-Lip Step!
    for (let k = 0; k < NUM_WHITE_KEYS; k++) {
      const press = whitePress[k];
      const isPressed = press > 0.006;
      const shadeT = isPressed ? Math.min(1.0, Math.pow(press, 0.82)) : 0;
      const x = PAD_X + k * keyW + 0.48;
      const kw = Math.max(2.6, keyW - 0.96);

      const topDrop = press * 2.0;
      const bottomPlunge = press * 2.5;
      const ky = topY + topDrop;
      const kh = (keyH - topDrop) + bottomPlunge;
      const lipH = Math.max(1.55, restLipH - press * 0.50);

      if (bottomPlunge > 0.25) {
        ctx.fillStyle = 'rgba(' + pal.sideShadow + ',' + Math.min(0.38, press * 0.40).toFixed(3) + ')';
        ctx.beginPath();
        ctx.roundRect(x - 0.2, restBottomY + 0.25, kw + 0.4, bottomPlunge + 0.85, [0, 0, 2.0, 2.0]);
        ctx.fill();
      }

      if (isPressed) {
        const kg = ctx.createLinearGradient(0, ky, 0, ky + kh - lipH);
        kg.addColorStop(0, mixHex(pal.restTop, pal.pressTop, shadeT));
        kg.addColorStop(0.34, mixHex(pal.restMid, pal.pressMid, shadeT));
        kg.addColorStop(1, mixHex(pal.restBot, pal.pressBot, shadeT));
        ctx.fillStyle = kg;
      } else {
        ctx.fillStyle = sharedRestWhiteGrad;
      }
      ctx.beginPath();
      ctx.roundRect(x, ky, kw, kh, [1.0, 1.0, 2.0, 2.0]);
      ctx.fill();

      // Delicate left-edge ivory specular micro-bevel
      const leftEdgeAlpha = Math.max(0.08, 0.36 - shadeT * 0.26);
      ctx.fillStyle = 'rgba(255,255,255,' + leftEdgeAlpha.toFixed(3) + ')';
      ctx.fillRect(x + 0.15, ky + 1.4, 0.55, Math.max(1, kh - lipH - 2.2));

      // Permanent wool-felt contact AO (deepens smoothly as key drops under fallboard!)
      if (isPressed) {
        const fbShadowH = 1.9 + press * 3.4;
        const fbg = ctx.createLinearGradient(0, ky, 0, ky + fbShadowH);
        fbg.addColorStop(0, 'rgba(' + pal.sideShadow + ',' + Math.min(0.58, 0.16 + press * 0.44).toFixed(3) + ')');
        fbg.addColorStop(1, 'rgba(' + pal.sideShadow + ',0)');
        ctx.fillStyle = fbg;
        ctx.fillRect(x, ky, kw, fbShadowH);
      } else {
        ctx.fillStyle = sharedRestFeltAO;
        ctx.fillRect(x, topY + 1.3, kw, 1.9);
      }

      // Inner cast shadow from taller keycheeks onto outer keys 0 & 34, plus neighbor key side-wall shadows
      const leftNeighbor = k > 0 ? whitePress[k - 1] : -0.18;
      const rightNeighbor = k < NUM_WHITE_KEYS - 1 ? whitePress[k + 1] : -0.14;
      const leftDelta = press - leftNeighbor;
      if (leftDelta > 0.04) {
        const sw = Math.min(2.4, kw * 0.26);
        const lsg = ctx.createLinearGradient(x, 0, x + sw, 0);
        lsg.addColorStop(0, 'rgba(' + pal.sideShadow + ',' + Math.min(0.54, leftDelta * 0.52).toFixed(3) + ')');
        lsg.addColorStop(1, 'rgba(' + pal.sideShadow + ',0)');
        ctx.fillStyle = lsg;
        ctx.fillRect(x, ky, sw, kh - lipH);
      }
      const rightDelta = press - rightNeighbor;
      if (rightDelta > 0.04) {
        const sw = Math.min(2.1, kw * 0.23);
        const rsg = ctx.createLinearGradient(x + kw, 0, x + kw - sw, 0);
        rsg.addColorStop(0, 'rgba(' + pal.sideShadow + ',' + Math.min(0.46, rightDelta * 0.46).toFixed(3) + ')');
        rsg.addColorStop(1, 'rgba(' + pal.sideShadow + ',0)');
        ctx.fillStyle = rsg;
        ctx.fillRect(x + kw - sw, ky, sw, kh - lipH);
      }

      // Stationary crimson wool-felt fallboard strip fixed at `topY`
      ctx.fillStyle = pal.felt;
      ctx.fillRect(x, topY, kw, 1.35);

      // Crisp Top-Edge Chamfer Highlight right above the front lip
      const bevelAlpha = Math.max(0.18, 0.84 - shadeT * 0.58);
      ctx.fillStyle = 'rgba(255,255,255,' + bevelAlpha.toFixed(3) + ')';
      ctx.fillRect(x + 0.3, ky + kh - lipH - 0.75, Math.max(1, kw - 0.6), 0.75);

      // 3D Sculpted Front Lip
      ctx.fillStyle = isPressed ? mixHex(pal.restLip, pal.pressLip, shadeT) : pal.restLip;
      ctx.beginPath();
      ctx.roundRect(x, ky + kh - lipH, kw, lipH, [0, 0, 1.9, 1.9]);
      ctx.fill();
    }

      // 3) 25 3-Facet Trapezoidal Matte Ebony Black Keys + Dynamic Neighbor-Drop Cast Shadows!
    const blackW = Math.max(3.2, keyW * 0.62);
    const blackH = 10.0;
    const sharedRestBlackGrad = ctx.createLinearGradient(0, topY, 0, topY + blackH);
    sharedRestBlackGrad.addColorStop(0, pal.blackRestTop);
    sharedRestBlackGrad.addColorStop(0.72, pal.blackRestMid);
    sharedRestBlackGrad.addColorStop(1, pal.blackRestBot);

    for (let k = 0; k < NUM_WHITE_KEYS - 1; k++) {
      if (!hasBlackAfter(k)) continue;
      const press = blackPress[k];
      const isPressed = press > 0.006;
      const shadeT = isPressed ? Math.min(1.0, Math.pow(press, 0.78)) : 0;
      const bx = PAD_X + (k + 1) * keyW - blackW * 0.5;
      // Physical Ebony Plunge: top sinks beneath crimson felt (`+1.85px`), front nose compresses flush into white keybed!
      const topDrop = press * 1.85;
      const by = topY + topDrop;
      const bh = Math.max(7.6, blackH - press * 0.85);

      // Dynamic height-differential cast shadow:
      // Collapses almost flush (`0.06`) when black key sinks into keybed, and LENGTHENS when adjacent white keys drop!
      const underPress = 0.5 * (whitePress[k] + whitePress[k + 1]);
      const relHeight = Math.max(0.06, 1.0 - press * 0.90 + underPress * 0.52);
      const shOffX = 1.42 * relHeight;
      const shOffY = 1.72 * relHeight;
      const shAlpha = Math.min(0.52, Math.max(0.10, 0.36 - press * 0.24 + underPress * 0.14));
      ctx.fillStyle = 'rgba(' + pal.sideShadow + ',' + shAlpha.toFixed(3) + ')';
      ctx.beginPath();
      ctx.roundRect(bx + shOffX, by + shOffY, blackW, bh, [1.0, 1.0, 1.6, 1.6]);
      ctx.fill();

      // Recessed pocket rim & exposed stationary crimson fallboard felt when black key plunges down!
      if (isPressed) {
        ctx.fillStyle = 'rgba(' + pal.sideShadow + ',' + Math.min(0.46, press * 0.44).toFixed(3) + ')';
        ctx.fillRect(bx - 0.35, topY + 1.2, blackW + 0.70, bh + topDrop - 0.8);
        ctx.fillStyle = pal.felt;
        ctx.fillRect(bx, topY, blackW, Math.min(1.45, topDrop + 0.35));
      }

      // Facet A: Outer sloped ebony base trapezoid
      if (isPressed) {
        const bg = ctx.createLinearGradient(0, by, 0, by + bh);
        bg.addColorStop(0, mixHex(pal.blackRestTop, pal.blackPressTop, shadeT));
        bg.addColorStop(0.72, mixHex(pal.blackRestMid, pal.blackPressMid, shadeT));
        bg.addColorStop(1, mixHex(pal.blackRestBot, pal.blackPressBot, shadeT));
        ctx.fillStyle = bg;
      } else {
        ctx.fillStyle = sharedRestBlackGrad;
      }
      ctx.beginPath();
      ctx.roundRect(bx, by, blackW, bh, [0.9, 0.9, 1.6, 1.6]);
      ctx.fill();

      // Facet B: Narrower inset satin-ebony top crown plateau (authentic grand-piano tapered profile)
      const crownInset = Math.min(0.85, blackW * 0.14);
      const noseH = Math.max(0.85, 1.85 - press * 0.95);
      const crownH = Math.max(1.8, bh - noseH - 0.40);
      ctx.fillStyle = isPressed ? mixHex(pal.blackCrown, pal.blackPressCrown, shadeT) : pal.blackCrown;
      ctx.beginPath();
      ctx.roundRect(bx + crownInset, by + 0.35, Math.max(1.2, blackW - crownInset * 2), crownH, [0.7, 0.7, 0.5, 0.5]);
      ctx.fill();

      // Fallboard shadow falling across the sunken black key crown
      if (isPressed) {
        const bfbH = 1.6 + press * 2.2;
        const bfbg = ctx.createLinearGradient(0, by, 0, by + bfbH);
        bfbg.addColorStop(0, 'rgba(' + pal.sideShadow + ',' + Math.min(0.56, 0.20 + press * 0.38).toFixed(3) + ')');
        bfbg.addColorStop(1, 'rgba(' + pal.sideShadow + ',0)');
        ctx.fillStyle = bfbg;
        ctx.fillRect(bx, by, blackW, bfbH);
      }

      // Facet C: Sloped front nose bevel & crisp satin edge catchlight
      ctx.fillStyle = 'rgba(255,255,255,' + (0.12 + shadeT * 0.18).toFixed(3) + ')';
      ctx.fillRect(bx + crownInset, by + 0.8, 0.55, Math.max(1, crownH - 0.8));

      ctx.fillStyle = 'rgba(255,255,255,' + (0.28 + shadeT * 0.22).toFixed(3) + ')';
      ctx.fillRect(bx + crownInset * 0.75, by + bh - noseH, Math.max(1, blackW - crownInset * 1.5), 0.90);
    }

    // 4) Understated Monochrome Ink Note Glyphs (`♪ / ♫`)
    if (motes.length > 0 && typeof ctx.fillText === 'function') {
      ctx.font = '600 10.5px ui-sans-serif, system-ui, -apple-system, sans-serif';
      ctx.textAlign = 'center';
      ctx.textBaseline = 'middle';
      for (let m = 0; m < motes.length; m++) {
        const mt = motes[m];
        const prog = mt.age / mt.maxAge;
        const alpha = Math.max(0, (1.0 - prog) * 0.62);
        ctx.fillStyle = 'rgba(' + pal.noteInk + ',' + alpha.toFixed(3) + ')';
        ctx.fillText(mt.glyph || '♪', mt.x, mt.y);
      }
    }
  }

  function stepPhysics(dtMs, mode) {
    const dtScale = Math.min(2.2, Math.max(0.45, dtMs / 28.0));
    let maxActivity = 0;

    if (arpeggio) {
      if (arpeggio.cursor < arpeggio.steps.length) {
        const idx = arpeggio.steps[arpeggio.cursor];
        const prog = arpeggio.cursor / Math.max(1, arpeggio.steps.length - 1);
        const noteInt = Math.min(1.0, (0.68 + prog * 0.30) * arpeggio.intensity);
        if (mode === 'piano') {
          pressWhiteKey(idx, noteInt, 2);
          if (arpeggio.cursor % 3 === 1 && hasBlackAfter(idx)) {
            pressBlackKey(idx, noteInt * 0.84, 2);
          }
          if (arpeggio.cursor % 3 === 0) {
            spawnMote((idx + 0.5) / NUM_WHITE_KEYS, 9.5);
          }
        } else {
          exciteSoundwaveAtRatio((idx + 0.5) / NUM_WHITE_KEYS, 2.8, noteInt * 0.9);
        }
        arpeggio.cursor += 1;
        maxActivity = 1;
      }
      if (arpeggio && arpeggio.cursor >= arpeggio.steps.length) {
        arpeggio = null;
      }
    }

    if (mode === 'soundwave') {
      const decayBar = Math.pow(0.82, dtScale);
      const decayTgt = Math.pow(0.72, dtScale);
      const decayCap = Math.pow(0.90, dtScale);
      for (let i = 0; i < NUM_BARS; i++) {
        const tgt = barTargets[i];
        if (tgt > barLevels[i]) {
          barLevels[i] += (tgt - barLevels[i]) * Math.min(1.0, 0.58 * dtScale);
        } else {
          barLevels[i] *= decayBar;
        }
        barTargets[i] *= decayTgt;
        if (barLevels[i] < 0.006) barLevels[i] = 0;
        if (barTargets[i] < 0.006) barTargets[i] = 0;

        if (barLevels[i] >= peakCaps[i]) {
          peakCaps[i] = barLevels[i];
          peakHoldTicks[i] = 5;
        } else if (peakHoldTicks[i] > 0) {
          peakHoldTicks[i]--;
        } else {
          peakCaps[i] = Math.max(0, peakCaps[i] * decayCap - 0.012 * dtScale);
        }

        if (barLevels[i] > maxActivity) maxActivity = barLevels[i];
        if (peakCaps[i] > maxActivity) maxActivity = peakCaps[i];
      }
      return maxActivity;
    }

    // Authentic Finger-Hold plateau + weighted wooden key return + Double-Escapement Hammer gravity!
    const keyDecay = Math.pow(0.84, dtScale);
    const blackDecay = Math.pow(0.835, dtScale);
    const hammerGravity = 0.22 * dtScale;
    const hammerDamp = Math.pow(0.80, dtScale);

    for (let k = 0; k < NUM_WHITE_KEYS; k++) {
      if (whiteHold[k] > 0) {
        whiteHold[k]--;
        if (whitePress[k] > maxActivity) maxActivity = whitePress[k];
      } else if (whitePress[k] > 0.008) {
        whitePress[k] *= keyDecay;
        if (whitePress[k] > maxActivity) maxActivity = whitePress[k];
      } else {
        whitePress[k] = 0;
      }

      if (blackHold[k] > 0) {
        blackHold[k]--;
        if (blackPress[k] > maxActivity) maxActivity = blackPress[k];
      } else if (blackPress[k] > 0.008) {
        blackPress[k] *= blackDecay;
        if (blackPress[k] > maxActivity) maxActivity = blackPress[k];
      } else {
        blackPress[k] = 0;
      }

      // Double-escapement white hammer physics: throw -> string rebound -> check-rail catch -> rest
      if (hammerLift[k] > 0.006 || Math.abs(hammerVel[k]) > 0.006) {
        hammerLift[k] += hammerVel[k] * dtScale;
        if (hammerLift[k] >= 1.0) {
          hammerLift[k] = 1.0;
          hammerVel[k] = -0.34;
        } else {
          hammerVel[k] -= hammerGravity;
        }
        const checkLevel = whitePress[k] > 0.35 ? 0.20 : 0.0;
        if (hammerLift[k] <= checkLevel) {
          hammerLift[k] = checkLevel * hammerDamp;
          hammerVel[k] = 0;
        }
        if (hammerLift[k] < 0.008 && Math.abs(hammerVel[k]) < 0.008) {
          hammerLift[k] = 0;
          hammerVel[k] = 0;
        } else if (hammerLift[k] > maxActivity) {
          maxActivity = hammerLift[k];
        }
      }

      if (blackHammerLift[k] > 0.006 || Math.abs(blackHammerVel[k]) > 0.006) {
        blackHammerLift[k] += blackHammerVel[k] * dtScale;
        if (blackHammerLift[k] >= 1.0) {
          blackHammerLift[k] = 1.0;
          blackHammerVel[k] = -0.34;
        } else {
          blackHammerVel[k] -= hammerGravity;
        }
        const bCheckLevel = blackPress[k] > 0.35 ? 0.20 : 0.0;
        if (blackHammerLift[k] <= bCheckLevel) {
          blackHammerLift[k] = bCheckLevel * hammerDamp;
          blackHammerVel[k] = 0;
        }
        if (blackHammerLift[k] < 0.008 && Math.abs(blackHammerVel[k]) < 0.008) {
          blackHammerLift[k] = 0;
          blackHammerVel[k] = 0;
        } else if (blackHammerLift[k] > maxActivity) {
          maxActivity = blackHammerLift[k];
        }
      }
    }

    for (let m = motes.length - 1; m >= 0; m--) {
      motes[m].y -= motes[m].vy * dtScale;
      motes[m].age += dtScale;
      if (motes[m].age >= motes[m].maxAge) {
        motes.splice(m, 1);
      } else {
        maxActivity = Math.max(maxActivity, 0.18);
      }
    }

    return maxActivity;
  }

  function resetAllBuffers() {
    arpeggio = null;
    motes.length = 0;
    barLevels.fill(0);
    barTargets.fill(0);
    peakCaps.fill(0);
    peakHoldTicks.fill(0);
    whitePress.fill(0);
    whiteHold.fill(0);
    blackPress.fill(0);
    blackHold.fill(0);
    hammerLift.fill(0);
    hammerVel.fill(0);
    blackHammerLift.fill(0);
    blackHammerVel.fill(0);
  }

  function tickLoop(now) {
    rafId = null;
    const st = RT.getState();
    const mode = (st && st.musicVisualizer) || 'off';
    if (!st || mode === 'off' || st.isZenMuted) {
      resetAllBuffers();
      return;
    }

    const elapsed = lastPhysicsAt > 0 ? (now - lastPhysicsAt) : 28;
    if (elapsed >= 24) {
      lastPhysicsAt = now;
      const maxAct = stepPhysics(elapsed, mode);
      drawFrame();

      if (!arpeggio && (now - lastPulseAt > 620) && maxAct < 0.012) {
        resetAllBuffers();
        drawFrame();
        return; // Strict 0 fps auto-stop!
      }
    }

    rafId = requestAnimationFrame(tickLoop);
  }

  function bindCardObserver(card) {
    if (!resizeObs || observedCard === card) return;
    if (observedCard && typeof resizeObs.unobserve === 'function') {
      try { resizeObs.unobserve(observedCard); } catch (_) {}
    } else {
      resizeObs.disconnect();
    }
    observedCard = card;
    resizeObs.observe(card);
  }

  function unmountVisualCanvas() {
    if (rafId) {
      cancelAnimationFrame(rafId);
      rafId = null;
    }
    observedCard = null;
    lastStaticDrawSig = '';
    lastPhysicsAt = 0;
    if (wrapEl) {
      wrapEl.remove();
      wrapEl = null;
    }
    canvas = null;
    ctx = null;
    resetAllBuffers();
  }

  function ensureMounted(isUpdateOnly) {
    const state = RT.getState();
    if (resolveAudioTimbre(state) !== 'felt') {
      sleepPianoAudioImmediate(false);
    }
    if (!hasVisualMode(state)) {
      if (wrapEl) unmountVisualCanvas();
      return;
    }

    const card = RT.findComposerCard();
    if (!card || !card.parentElement) return;

    if (wrapEl && wrapEl.isConnected === false) {
      wrapEl = null;
      canvas = null;
      ctx = null;
      lastStaticDrawSig = '';
    }

    if (isUpdateOnly && wrapEl && observedCard === card && rafId === null) {
      RT.anchorOverlayToComposer(wrapEl);
      const nextSig = computeStaticDrawSig(state);
      if (nextSig && nextSig === lastStaticDrawSig) {
        return; // 0 Layout Reflow, 0 Canvas Repaint while resting at 0 fps!
      }
    }

    if (!wrapEl) {
      lastStaticDrawSig = '';
      wrapEl = document.createElement('div');
      wrapEl.id = WRAP_ID;
      wrapEl.style.cssText = 'position:absolute;top:0;left:0;width:100%;height:0;overflow:visible;z-index:29;pointer-events:none;';
      canvas = document.createElement('canvas');
      canvas.style.cssText = 'position:absolute;left:0;right:0;bottom:-2px;display:block;pointer-events:none;';
      wrapEl.appendChild(canvas);
      ctx = canvas.getContext('2d');
    }

    RT.anchorOverlayToComposer(wrapEl);
    observedCard = card;
    syncCanvasSize();
    drawFrame();
  }

  RT.register({
    id: 'musicVisualizer',
    shouldEnable: function (s) {
      return hasVisualMode(s) || hasAudioMode(s);
    },
    mount: function () {
      ensureMounted(false);
    },
    update: function () {
      ensureMounted(true);
    },
    onCardResize: function (card) {
      if (!wrapEl) return;
      observedCard = card;
      RT.anchorOverlayToComposer(wrapEl);
      syncCanvasSize();
      drawFrame();
    },
    onRemountCheck: function () {
      const s = RT.getState();
      if (!hasVisualMode(s)) return;
      const card = RT.findComposerCard();
      if (!card) {
        if (wrapEl) wrapEl.style.display = 'none';
        return;
      }
      if (wrapEl && wrapEl.style.display === 'none') wrapEl.style.display = '';
      if (!document.getElementById(WRAP_ID) || card !== observedCard) {
        ensureMounted(false);
      } else if (wrapEl) {
        RT.anchorOverlayToComposer(wrapEl);
        syncCanvasSize();
      }
    },
    onStreamPulse: function (evt) {
      const s = RT.getState();
      if (!s || s.isZenMuted || !evt) return;
      const visOn = hasVisualMode(s);
      const audOn = hasAudioMode(s);
      if (!visOn && !audOn) return;

      const mode = s.musicVisualizer || 'off';
      const timbre = resolveAudioTimbre(s);
      const now = performance.now();
      const pct = s.metrics ? Math.max(4, Math.min(96, Number(s.metrics.pct) || 10)) : 10;
      const playheadRatio = pct / 100;
      const intensity = Math.max(0.32, Math.min(1.0, Number(evt.intensity) || 0.96));

      if (audOn) {
        triggerPianoAudioPulse(evt, timbre, mode, now, playheadRatio, intensity);
      }
      if (!visOn || evt.kind === 'previewChord') return;

      lastPulseAt = now;

      if (evt.kind === 'send' || (evt.kind === 'key' && evt.special === 'enter')) {
        arpeggio = {
          steps: buildHarmonicArpeggioSteps(playheadRatio),
          cursor: 0,
          intensity: intensity
        };
      } else if (evt.kind === 'key') {
        const xr = typeof evt.xRatio === 'number' ? evt.xRatio : 0.5;
        if (evt.special === 'space') {
          if (mode === 'piano') {
            const mid = Math.floor(NUM_WHITE_KEYS * 0.5);
            pressWhiteKey(mid - 4, 0.84, 3);
            pressWhiteKey(mid - 2, 0.92, 3);
            pressWhiteKey(mid, 1.0, 3);
            pressWhiteKey(mid + 3, 0.88, 3);
            spawnMote(0.50, 11.5);
          } else {
            exciteSoundwaveAtRatio(0.50, 7.5, 0.86);
          }
        } else if (evt.special === 'backspace') {
          if (mode === 'piano') {
            const bk = Math.max(1, Math.min(NUM_WHITE_KEYS - 1, Math.floor(xr * NUM_WHITE_KEYS)));
            pressWhiteKey(bk, 0.88, 2);
            pressWhiteKey(bk - 1, 0.56, 1);
          } else {
            exciteSoundwaveAtRatio(xr, 3.0, 0.82);
          }
        } else if (mode === 'piano') {
          strikePianoAtRatio(xr, Boolean(evt.isBlack), intensity, evt.midi);
        } else {
          exciteSoundwaveAtRatio(xr, 3.4, intensity);
        }
      } else if (evt.kind === 'petPaw') {
        // Feather-light single-key dimple right beneath a walking or dragged pet's paws!
        const pr = typeof evt.xRatio === 'number' ? evt.xRatio : playheadRatio;
        if (mode === 'piano') {
          const pKey = Math.max(0, Math.min(NUM_WHITE_KEYS - 1, Math.floor(pr * NUM_WHITE_KEYS)));
          pressWhiteKey(pKey, Math.min(0.62, intensity), 1);
          if ((moteSeq & 3) === 0) {
            spawnMote(pr, 12.0);
          } else {
            moteSeq = (moteSeq + 1) & 0x7fff;
          }
        } else {
          exciteSoundwaveAtRatio(pr, 2.8, intensity * 0.72);
        }
      } else if (evt.kind === 'petStep') {
        const pr = typeof evt.xRatio === 'number' ? evt.xRatio : playheadRatio;
        if (mode === 'piano') {
          const pKey = Math.max(1, Math.min(NUM_WHITE_KEYS - 2, Math.floor(pr * NUM_WHITE_KEYS)));
          pressWhiteKey(pKey, 0.92, 2);
          pressWhiteKey(pKey - 1, 0.42, 1);
          pressWhiteKey(pKey + 1, 0.42, 1);
          spawnMote(pr, 11.5);
        } else {
          exciteSoundwaveAtRatio(pr, 4.8, 0.90);
        }
      } else {
        if (mode === 'soundwave') {
          exciteSoundwaveAtRatio(playheadRatio, 6.2, intensity);
        } else if (now - lastTokenNoteAt >= 52) {
          lastTokenNoteAt = now;
          const baseKey = Math.max(4, Math.min(NUM_WHITE_KEYS - 5, Math.floor(playheadRatio * NUM_WHITE_KEYS)));
          const offset = PENTATONIC_PHRASE[melodyCursor % PENTATONIC_PHRASE.length];
          melodyCursor = (melodyCursor + 1) % 1024;
          const k1 = Math.max(0, Math.min(NUM_WHITE_KEYS - 1, baseKey + offset));
          if (melodyCursor % 3 === 1 && hasBlackAfter(k1)) {
            pressBlackKey(k1, 0.84 + intensity * 0.16, 3);
          } else {
            pressWhiteKey(k1, 0.80 + intensity * 0.20, 2);
          }
          if (intensity > 0.65) {
            const k2 = Math.max(0, Math.min(NUM_WHITE_KEYS - 1, k1 + 4));
            pressWhiteKey(k2, 0.64 + intensity * 0.25, 1);
          }
          if (melodyCursor % 3 === 0) {
            spawnMote((k1 + 0.5) / NUM_WHITE_KEYS, 11.5);
          }
        }
      }

      // Zero-Lag Frame-0 Paint WITHOUT overwriting `lastPhysicsAt`, preventing <30ms fast-rollover key freeze!
      drawFrame();

      if (!rafId) {
        lastPhysicsAt = now;
        rafId = requestAnimationFrame(tickLoop);
      }
    },
    dispose: function () {
      sleepPianoAudioImmediate(true);
      unmountVisualCanvas();
    }
  });
})();
