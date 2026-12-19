/*
 * 05-interaction.js — Host-Setting-Aware Dialog Interaction, 1:1 Spatial Keyboard Mapper & O(1) Stream Sensor (v7.2)
 * - Respects Antigravity's `sendMessageShortcut` (`"modEnter"` vs `"enter"`) AND verifies actual draft submission
 *   on the next frame (`preHasDraft && postCleared`) so newline `Enter` or slash-menu `Enter` ONLY taps a single
 *   right-hand piano key (`xRatio: 0.95`) and NEVER falsely sweeps the full keyboard!
 * - Filters non-typing shortcuts (`Cmd+C/V/A/Z`, `Escape`, `Opt+Shift+P/M`) so system hotkeys never strike random keys.
 * - O(1) incremental `MutationRecord` stream velocity sensor: 0 full-page `textContent` scans and 0 false bursts on tab switch!
 */
(function () {
  'use strict';
  const RT = window.__PrismPetRuntime;
  if (!RT) return;

  // Authentic GarageBand-style Chromatic QWERTY -> 5-Octave Grand Piano Map (C2=36 .. B6=95):
  // - Home Row (`A S D F G H J K L ; '`) -> Middle Concert Ivory White Keys (`C4=60 .. F5=77`, `b: 0`)
  // - Staggered Upper Row (`Q`, `W E`, `T Y U`, `O P`, `[ ] \`) -> Matte Ebony Black Keys (`A#3`, `C#4 D#4`, `F#4 G#4 A#4`, `C#5 D#5`, `F#5 G#5 A#5`, `b: 1`!)
  // - Lower Row (`Z X C V B N M , . /`) -> Warm Bass/Tenor White Keys (`G2=43 .. B3=59`, `b: 0`, leading seamlessly into `A = C4`!)
  // - Top Number Row (`1..0 - =`) -> Sparkling Upper-Treble Mixed White & Black Keys (`G5=79 .. G#6=92`)
  const KEY_SPATIAL_MAP = {
    Backquote: { x: 0.06, b: 1, m: 39 },
    Digit1: { x: 0.73, b: 0, m: 79 }, Digit2: { x: 0.74, b: 1, m: 80 },
    Digit3: { x: 0.76, b: 0, m: 81 }, Digit4: { x: 0.77, b: 1, m: 82 },
    Digit5: { x: 0.79, b: 0, m: 83 }, Digit6: { x: 0.81, b: 0, m: 84 },
    Digit7: { x: 0.83, b: 1, m: 85 }, Digit8: { x: 0.84, b: 0, m: 86 },
    Digit9: { x: 0.86, b: 1, m: 87 }, Digit0: { x: 0.87, b: 0, m: 88 },
    Minus: { x: 0.91, b: 1, m: 90 }, Equal: { x: 0.94, b: 1, m: 92 },
    Backspace: { x: 0.96, b: 0, m: 76, sp: 'backspace' },

    Tab: { x: 0.36, b: 0, m: 57 },
    KeyQ: { x: 0.37, b: 1, m: 58 },
    KeyW: { x: 0.43, b: 1, m: 61 }, KeyE: { x: 0.46, b: 1, m: 63 },
    KeyR: { x: 0.50, b: 0, m: 65 },
    KeyT: { x: 0.51, b: 1, m: 66 }, KeyY: { x: 0.54, b: 1, m: 68 }, KeyU: { x: 0.57, b: 1, m: 70 },
    KeyI: { x: 0.61, b: 0, m: 72 },
    KeyO: { x: 0.63, b: 1, m: 73 }, KeyP: { x: 0.66, b: 1, m: 75 },
    BracketLeft: { x: 0.71, b: 1, m: 78 }, BracketRight: { x: 0.74, b: 1, m: 80 }, Backslash: { x: 0.77, b: 1, m: 82 },

    CapsLock: { x: 0.39, b: 0, m: 59 },
    KeyA: { x: 0.41, b: 0, m: 60 }, KeyS: { x: 0.44, b: 0, m: 62 }, KeyD: { x: 0.47, b: 0, m: 64 },
    KeyF: { x: 0.50, b: 0, m: 65 }, KeyG: { x: 0.53, b: 0, m: 67 }, KeyH: { x: 0.56, b: 0, m: 69 },
    KeyJ: { x: 0.59, b: 0, m: 71 }, KeyK: { x: 0.61, b: 0, m: 72 }, KeyL: { x: 0.64, b: 0, m: 74 },
    Semicolon: { x: 0.67, b: 0, m: 76 }, Quote: { x: 0.70, b: 0, m: 77 },
    Enter: { x: 0.95, b: 0, m: 88, sp: 'enter' }, NumpadEnter: { x: 0.96, b: 0, m: 91, sp: 'enter' },

    KeyZ: { x: 0.13, b: 0, m: 43 }, KeyX: { x: 0.16, b: 0, m: 45 }, KeyC: { x: 0.19, b: 0, m: 47 },
    KeyV: { x: 0.21, b: 0, m: 48 }, KeyB: { x: 0.24, b: 0, m: 50 }, KeyN: { x: 0.27, b: 0, m: 52 },
    KeyM: { x: 0.30, b: 0, m: 53 }, Comma: { x: 0.33, b: 0, m: 55 }, Period: { x: 0.36, b: 0, m: 57 },
    Slash: { x: 0.39, b: 0, m: 59 },

    Space: { x: 0.50, b: 0, m: 60, sp: 'space' },
    ArrowLeft: { x: 0.84, b: 0, m: 86 }, ArrowUp: { x: 0.91, b: 1, m: 90 },
    ArrowDown: { x: 0.87, b: 0, m: 88 }, ArrowRight: { x: 0.93, b: 0, m: 91 }
  };

  function sharpenToBlackMidi(midi) {
    const pc = ((midi % 12) + 12) % 12;
    if (pc === 1 || pc === 3 || pc === 6 || pc === 8 || pc === 10) return midi;
    if (pc === 4 || pc === 11) return midi - 1;
    return midi + 1;
  }

  const PURE_MODIFIERS = {
    ShiftLeft: 1, ShiftRight: 1, ControlLeft: 1, ControlRight: 1,
    AltLeft: 1, AltRight: 1, MetaLeft: 1, MetaRight: 1, Escape: 1
  };

  let keyListener = null;
  let sendClickListener = null;
  let streamObserver = null;
  let lastKeyVisualAt = 0;
  let lastGazeDispatchAt = 0;
  let lastAwaitState = 'cleared';
  let lastVelocityProbeAt = 0;
  let accumStreamChars = 0;
  let lastStreamCid = '';
  let observedCharData = null;
  let mutCheckTimer = null;
  let sendVerifyTimer = null;
  let pendingKeys = 0;
  let pendingChars = 0;
  let statsFlushTimer = null;

  function flushTypingStats() {
    if (statsFlushTimer) {
      clearTimeout(statsFlushTimer);
      statsFlushTimer = null;
    }
    if (pendingKeys <= 0 && pendingChars <= 0) return;
    const k = pendingKeys;
    const c = pendingChars;
    pendingKeys = 0;
    pendingChars = 0;
    RT.emitToNative({ type: 'typingBatch', keys: k, chars: c });
  }

  function isEnterCode(code) {
    return code === 'Enter' || code === 'NumpadEnter';
  }

  function matchesHostSendShortcut(e, state) {
    const code = e.code || '';
    if (!isEnterCode(code)) return false;
    if (e.isComposing || e.keyCode === 229 || e.repeat || e.shiftKey || e.altKey) return false;
    const mode = (state && state.sendShortcut) || 'enter';
    const hasMod = Boolean(e.metaKey || e.ctrlKey);
    if (mode === 'modEnter') {
      return hasMod;
    }
    return !hasMod;
  }

  function findPrimaryComposerEditor(scopeEl) {
    const root = (scopeEl && scopeEl.querySelector) ? scopeEl : document;
    return root.querySelector('[data-testid="agent-input-box"] [contenteditable="true"], [data-lexical-editor="true"], .surface-composer-card textarea, .surface-composer-card [contenteditable="true"], [data-composer-card] textarea, .chat-input-v2-input-box-editable');
  }

  function composerHasDraftContent(card, editor) {
    if (editor) {
      // Privacy-safe emptiness check: inspects trimmed length > 0 ONLY, stores 0 text!
      if (((editor.textContent || editor.value || '').trim()).length > 0) {
        return true;
      }
    }
    if (card && card.querySelector) {
      if (card.querySelector('[data-testid="input-attachment"], [data-testid="attached-context-pill"]')) {
        return true;
      }
    }
    return false;
  }

  function hasOpenAutocompletePopup() {
    const menus = document.querySelectorAll('[data-testid="slash-command-menu"], [data-testid="fastpick"], [data-lexical-typeahead-menu], [role="listbox"]');
    for (let i = 0; i < menus.length; i++) {
      const m = menus[i];
      if (m.offsetParent !== null || (typeof m.getClientRects === 'function' && m.getClientRects().length > 0)) {
        return true;
      }
    }
    return false;
  }

  function scheduleVerifiedSendCelebration(card, editor) {
    if (sendVerifyTimer) {
      clearTimeout(sendVerifyTimer);
      sendVerifyTimer = null;
    }
    sendVerifyTimer = setTimeout(function () {
      sendVerifyTimer = null;
      const fallbackCard = (typeof RT.findRawComposerCard === 'function') ? RT.findRawComposerCard() : RT.findComposerCard();
      const liveCard = (card && card.isConnected !== false) ? card : fallbackCard;
      const liveEditor = (editor && editor.isConnected !== false) ? editor : findPrimaryComposerEditor(liveCard);
      const textCleared = !liveEditor || (((liveEditor.textContent || liveEditor.value || '').trim()).length === 0);
      if (!textCleared) return;

      flushTypingStats();
      const cur = RT.getState();
      if (cur && cur.statsEnabled !== false) {
        RT.emitToNative({ type: 'uiTurn' });
      }
      if (cur && ((cur.musicVisualizer && cur.musicVisualizer !== 'off' && !cur.isZenMuted) || hasActivePianoAudio(cur))) {
        RT.dispatchVisualizerPulse({ kind: 'send', intensity: 1.0 });
      }
      if (cur && !cur.isZenMuted && typeof RT.dispatchMilestoneNurture === 'function') {
        RT.dispatchMilestoneNurture();
      }
    }, 24);
  }

  function recordPrivacySafeKeyCount(e) {
    const code = e.code || '';
    if (!code || PURE_MODIFIERS[code]) return;
    const isModEnter = isEnterCode(code) && (e.metaKey || e.ctrlKey) && !e.altKey;
    if ((e.metaKey || e.ctrlKey || e.altKey) && !isModEnter) return;

    pendingKeys += 1;
    const isPrintable = code.indexOf('Key') === 0 || code.indexOf('Digit') === 0
      || code === 'Space' || code === 'Comma' || code === 'Period'
      || code === 'Slash' || code === 'Semicolon' || code === 'Quote'
      || code === 'Minus' || code === 'Equal' || code === 'BracketLeft' || code === 'BracketRight';
    if (isPrintable) {
      pendingChars += 1;
    }
    if (!statsFlushTimer) {
      statsFlushTimer = setTimeout(flushTypingStats, 3200);
    }
  }

  function mapKeyToSpatialPulse(e) {
    const code = e.code || '';
    if (!code || PURE_MODIFIERS[code]) return null;
    const isModEnter = isEnterCode(code) && (e.metaKey || e.ctrlKey) && !e.altKey && !e.shiftKey;
    // Ignore non-typing shortcuts (`Cmd+C/V/A/Z`, `Opt+Shift+P/M`, etc.) so hotkeys never press piano keys!
    if ((e.metaKey || e.ctrlKey || e.altKey) && !isModEnter) return null;

    const hit = KEY_SPATIAL_MAP[code];
    if (hit) {
      // `Enter` ALWAYS strikes only its single right-hand physical key (`xRatio: 0.95`) on Frame 0!
      // Full-keyboard arpeggio (`kind: 'send'`) fires ONLY after verified prompt submission.
      const special = (hit.sp === 'space') ? 'space' : (hit.sp === 'backspace' ? 'backspace' : null);
      const isBlack = Boolean(hit.b || (e.shiftKey && !hit.sp));
      const midi = (typeof hit.m === 'number')
        ? ((e.shiftKey && !hit.sp && !hit.b) ? sharpenToBlackMidi(hit.m) : hit.m)
        : undefined;
      return {
        kind: 'key',
        xRatio: hit.x,
        isBlack: isBlack,
        midi: midi,
        special: special,
        intensity: hit.sp === 'space' ? 0.98 : 0.95
      };
    }
    let h = 0;
    for (let i = 0; i < code.length; i++) h = (h * 31 + code.charCodeAt(i)) & 0xffff;
    return {
      kind: 'key',
      xRatio: 0.10 + ((h % 80) / 100),
      isBlack: Boolean(e.shiftKey),
      special: null,
      intensity: 0.90
    };
  }

  function checkAwaitingCards(state) {
    if (!state || !state.approvalAlert) return;
    const hasQuestion = Boolean(document.querySelector('[data-testid="ask-question-option"], [data-testid="ask-question-writein"], [data-testid="side-question-panel"]'));
    const hasPerm = !hasQuestion && Boolean(document.querySelector('[data-testid="interaction-takeover-card"]'));
    const next = hasQuestion ? 'question' : (hasPerm ? 'permission' : 'cleared');
    if (next !== lastAwaitState) {
      lastAwaitState = next;
      RT.emitToNative({ type: 'awaiting', kind: next });
      if (next === 'permission') {
        RT.dispatchHookMood('awaiting', '等你点权限确认啦 !');
      } else if (next === 'question') {
        RT.dispatchHookMood('awaiting', 'AI 有选择题请教你 ✦');
      } else {
        RT.dispatchHookMood('idle', '');
      }
    }
  }

  function isResponseStreamNode(node) {
    const el = (node && node.nodeType === 1) ? node : (node ? node.parentElement : null);
    if (!el || !el.closest) return false;
    return Boolean(el.closest('[data-testid="agent-response"], [data-testid="planner-response-text"]'));
  }

  function processIncrementalStreamRecords(records, state) {
    if (!state || !state.musicVisualizer || state.musicVisualizer === 'off' || state.isZenMuted) return;
    const curCid = (state.metrics && state.metrics.cid) || state.activeCascadeId || '';
    if (curCid && curCid !== lastStreamCid) {
      lastStreamCid = curCid;
      accumStreamChars = 0;
      lastVelocityProbeAt = performance.now();
      return;
    }

    let batchChars = 0;
    for (let i = 0; i < records.length; i++) {
      const r = records[i];
      if (!isResponseStreamNode(r.target)) continue;
      if (r.type === 'characterData') {
        batchChars += 8;
      } else if (r.addedNodes && r.addedNodes.length > 0 && r.addedNodes.length <= 12) {
        for (let j = 0; j < r.addedNodes.length; j++) {
          const an = r.addedNodes[j];
          const txt = an ? (an.nodeType === 3 ? (an.nodeValue || '') : (an.textContent || '')) : '';
          if (txt.length > 0 && txt.length <= 360) {
            batchChars += txt.length;
          }
        }
      }
      if (batchChars >= 260) break;
    }

    if (batchChars <= 0) return;
    accumStreamChars += Math.min(260, batchChars);

    const now = performance.now();
    if (now - lastVelocityProbeAt < 65) return;
    const dt = Math.max(16, Math.min(500, now - lastVelocityProbeAt));
    lastVelocityProbeAt = now;
    const charsPerSec = (accumStreamChars * 1000) / dt;
    accumStreamChars = 0;
    const intensity = Math.max(0.34, Math.min(1.0, charsPerSec / 260));
    RT.dispatchVisualizerPulse({ kind: 'token', intensity: intensity });
  }

  function syncStreamObserverConfig(state) {
    if (!document.body) return;
    const wantVisualizer = Boolean(state && state.musicVisualizer && state.musicVisualizer !== 'off' && !state.isZenMuted);
    const wantApproval = Boolean(state && state.approvalAlert);
    const wantStreamMO = wantVisualizer || wantApproval;

    if (!wantStreamMO) {
      if (streamObserver) {
        streamObserver.disconnect();
        streamObserver = null;
      }
      observedCharData = null;
      if (mutCheckTimer) {
        clearTimeout(mutCheckTimer);
        mutCheckTimer = null;
      }
      return;
    }

    const wantCharData = wantVisualizer;
    if (streamObserver && observedCharData === wantCharData) return;
    if (streamObserver) {
      streamObserver.disconnect();
    } else {
      streamObserver = new MutationObserver(function (records) {
        if (records && records.length && typeof RT.hasHostMutation === 'function' && !RT.hasHostMutation(records)) {
          return;
        }
        const cur = RT.getState();
        if (!cur) return;
        if (cur.musicVisualizer && cur.musicVisualizer !== 'off' && !cur.isZenMuted) {
          processIncrementalStreamRecords(records, cur);
        }
        if (cur.approvalAlert && !mutCheckTimer) {
          mutCheckTimer = setTimeout(function () {
            mutCheckTimer = null;
            checkAwaitingCards(RT.getState());
          }, 180);
        }
      });
    }
    observedCharData = wantCharData;
    streamObserver.observe(document.body, { childList: true, characterData: wantCharData, subtree: true });
  }

  function hasActivePianoAudio(s) {
    return Boolean(s && ((s.pianoSoundMode && s.pianoSoundMode !== 'off') || s.pianoSound) && !s.isZenMuted);
  }

  function syncKeyListenerConfig(state) {
    const wantKeys = Boolean(state && (
      state.dialogInteraction
      || state.statsEnabled !== false
      || ((state.musicVisualizer && state.musicVisualizer !== 'off' && !state.isZenMuted) || hasActivePianoAudio(state))
    ));

    if (!wantKeys) {
      if (keyListener) {
        flushTypingStats();
        document.removeEventListener('keydown', keyListener, { capture: true });
        keyListener = null;
      }
      if (sendClickListener) {
        document.removeEventListener('click', sendClickListener, { capture: true });
        sendClickListener = null;
      }
      return;
    }

    if (!keyListener) {
      keyListener = function (e) {
        const cur = RT.getState();
        if (!cur) return;
        const t = e.target;
        if (!t || !t.closest) return;
        if (t.tagName === 'INPUT' && t.type === 'password') return;
        if (t.closest('#pp-settings-popover')) return;
        const inMainComposer = t.closest('.surface-composer-card, [data-testid="agent-input-box"], [data-composer-card], .chat-input-v2-editor-part, .chat-input-v2-container');
        const inQuestionWritein = !inMainComposer && t.closest('[data-testid="ask-question-writein"]');
        if (!inMainComposer && !inQuestionWritein) {
          return;
        }

        const now = performance.now();
        const spatialPulse = mapKeyToSpatialPulse(e);
        const hasTypingAudioOrVis = Boolean((cur.musicVisualizer && cur.musicVisualizer !== 'off' && !cur.isZenMuted) || hasActivePianoAudio(cur));
        if (hasTypingAudioOrVis && spatialPulse) {
          const minGap = e.repeat ? 55 : 0;
          if (minGap === 0 || now - lastKeyVisualAt >= minGap) {
            lastKeyVisualAt = now;
            RT.dispatchVisualizerPulse(spatialPulse);
          }
        }
        if (cur.dialogInteraction !== false && spatialPulse && now - lastGazeDispatchAt >= 1000) {
          lastGazeDispatchAt = now;
          if (typeof RT.dispatchTypingColumn === 'function') {
            RT.dispatchTypingColumn(spatialPulse.xRatio);
          }
        }
        if (cur.statsEnabled !== false && !e.repeat) {
          recordPrivacySafeKeyCount(e);
        }

        // Only verify & celebrate a Send when the keystroke matches the user's Antigravity `sendShortcut` setting,
        // occurs inside the main composer with non-empty draft, and has no open autocomplete popup!
        if (inMainComposer && matchesHostSendShortcut(e, cur) && !hasOpenAutocompletePopup()) {
          const editor = findPrimaryComposerEditor(inMainComposer);
          if (composerHasDraftContent(inMainComposer, editor)) {
            scheduleVerifiedSendCelebration(inMainComposer, editor);
          }
        }
      };
      document.addEventListener('keydown', keyListener, { passive: true, capture: true });
    }

    if (!sendClickListener) {
      sendClickListener = function (e) {
        const cur = RT.getState();
        if (!cur) return;
        const t = (e.target && e.target.nodeType === 1) ? e.target : (e.target ? e.target.parentElement : null);
        if (!t || !t.closest) return;
        if (t.closest('#pp-footer-hud-pill, #pp-playhead-stage, #pp-settings-popover')) return;
        const card = t.closest('.surface-composer-card, [data-composer-card], .chat-input-v2-editor-part, .chat-input-v2-container');
        if (!card) return;
        const btn = t.closest('button[type="submit"], button[data-testid*="send" i], button[aria-label*="send" i], button[aria-label*="发送"], .chat-input-v2-send-button');
        if (!btn || btn.disabled || (btn.classList && btn.classList.contains('disabled')) || (btn.getAttribute && btn.getAttribute('aria-disabled') === 'true')) return;
        const editor = findPrimaryComposerEditor(card);
        if (composerHasDraftContent(card, editor)) {
          scheduleVerifiedSendCelebration(card, editor);
        }
      };
      document.addEventListener('click', sendClickListener, { passive: true, capture: true });
    }
  }

  function mountObservers(state) {
    lastStreamCid = (state && state.metrics && state.metrics.cid) || (state && state.activeCascadeId) || '';
    syncKeyListenerConfig(state);
    syncStreamObserverConfig(state);
    checkAwaitingCards(state);
  }

  RT.register({
    id: 'interaction',
    shouldEnable: function (s) {
      return Boolean(s && (
        s.dialogInteraction
        || s.statsEnabled !== false
        || s.approvalAlert
        || (s.musicVisualizer && s.musicVisualizer !== 'off' && !s.isZenMuted)
        || hasActivePianoAudio(s)
      ));
    },
    mount: mountObservers,
    update: function (s) {
      const incomingCid = (s && s.metrics && s.metrics.cid) || (s && s.activeCascadeId) || '';
      if (incomingCid && incomingCid !== lastStreamCid) {
        lastStreamCid = incomingCid;
        accumStreamChars = 0;
      }
      syncKeyListenerConfig(s);
      syncStreamObserverConfig(s);
      checkAwaitingCards(s);
    },
    dispose: function () {
      flushTypingStats();
      if (sendVerifyTimer) {
        clearTimeout(sendVerifyTimer);
        sendVerifyTimer = null;
      }
      if (keyListener) {
        document.removeEventListener('keydown', keyListener, { capture: true });
        keyListener = null;
      }
      if (sendClickListener) {
        document.removeEventListener('click', sendClickListener, { capture: true });
        sendClickListener = null;
      }
      if (streamObserver) {
        streamObserver.disconnect();
        streamObserver = null;
      }
      observedCharData = null;
      if (mutCheckTimer) {
        clearTimeout(mutCheckTimer);
        mutCheckTimer = null;
      }
      accumStreamChars = 0;
      lastAwaitState = 'cleared';
    }
  });
})();
