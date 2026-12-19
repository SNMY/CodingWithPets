/*
 * 01-runtime.js — PrismPet Modular In-Dialog Lifecycle Runtime (v5.1)
 * High cohesion, low coupling: every feature is an isolated module implementing
 * { id, shouldEnable(state), mount(state), update(state), dispose(), onRemountCheck?(state) }.
 * Turning off any feature immediately invokes dispose(), freeing 100% of its DOM, timers, and listeners.
 */
(function () {
  'use strict';

  if (window.__PrismPetRuntime && typeof window.__PrismPetRuntime.teardownAll === 'function') {
    window.__PrismPetRuntime.teardownAll();
  }

  const modules = [];
  const mounted = new Set();
  let currentState = null;
  let sharedMO = null;
  let moTimer = null;
  let sharedCardRO = null;
  let observedResizeCard = null;
  let resizeRafId = null;
  let settingsController = null;
  let lastReportedCascadeId = null;

  let ipcSeq = 0;
  let trackedScrollEl = null;
  let trackedPadEl = null;
  let trackedScrollMode = 'disjoint';
  let trackedScrollCard = null;
  let lastAppliedScrollExtraPx = -1;

  function emitToNative(payload) {
    ipcSeq = (ipcSeq + 1) & 0x7fffffff;
    const envelope = Object.assign({ _seq: ipcSeq }, payload);
    const raw = JSON.stringify(envelope);

    // Channel A: Per-session unique CDP binding (never fall back to legacy global `__prismPetBridge`,
    // which can linger as a dead binding from an exited process and blackhole outbound IPC!)
    let sentViaBinding = false;
    const bName = window.__prismPetBridgeName;
    if (bName && typeof window[bName] === 'function') {
      try { window[bName](raw); sentViaBinding = true; } catch (_) {}
    }

    // Channel B: Fallback to CDP Runtime.consoleAPICalled whenever current session binding is not yet attached
    if (!sentViaBinding && typeof console !== 'undefined' && typeof console.debug === 'function') {
      try { console.debug('__PRISMPET_IPC__', raw); } catch (_) {}
    }
  }

  function isPrismInternalNode(node) {
    let cur = (node && node.nodeType === 1) ? node : (node ? node.parentElement : null);
    while (cur) {
      const id = cur.id || '';
      if (id && (id.indexOf('pp-') === 0 || id.indexOf('prism-pet-') === 0)) {
        return true;
      }
      cur = cur.parentElement;
    }
    return false;
  }

  function isTransientOverlayNode(node) {
    const el = (node && node.nodeType === 1) ? node : (node ? node.parentElement : null);
    if (!el || !el.closest) return false;
    return Boolean(el.closest(
      '.agy-selection-pill, [data-testid*="selection-pill"], [data-radix-popper-content-wrapper], [role="tooltip"], .agy-toast'
    ));
  }

  function hasHostMutation(records) {
    if (!records || !records.length) return true;
    for (let i = 0; i < records.length; i++) {
      const r = records[i];
      if (!isPrismInternalNode(r.target) && !isTransientOverlayNode(r.target)) return true;
    }
    return false;
  }

  function hasActiveTextSelection() {
    try {
      if (typeof window.getSelection !== 'function') return false;
      const sel = window.getSelection();
      if (!sel || sel.isCollapsed) return false;
      return String(sel).trim().length > 0;
    } catch (_) {
      return false;
    }
  }

  function isVisibleElement(el) {
    if (!el || isPrismInternalNode(el)) return false;
    if (el.closest && el.closest('aside, .bg-sidebar, [aria-hidden="true"], [data-side-panel-body]')) return false;
    const cs = (typeof window.getComputedStyle === 'function') ? window.getComputedStyle(el) : null;
    if (cs && (cs.display === 'none' || cs.visibility === 'hidden' || cs.opacity === '0')) return false;
    if (typeof el.getBoundingClientRect === 'function') {
      const r = el.getBoundingClientRect();
      return r.width > 0 && r.height > 0;
    }
    return (el.offsetWidth || 0) > 0 && (el.offsetHeight || 0) > 0;
  }

  function isVisibleCardBox(el) {
    if (!isVisibleElement(el)) return false;
    if (typeof el.getBoundingClientRect === 'function') {
      const r = el.getBoundingClientRect();
      return r.width >= 160 && r.height >= 28;
    }
    return (el.offsetWidth || 0) >= 160 && (el.offsetHeight || 0) >= 28;
  }

  function findRawComposerCard() {
    const sel = '.surface-composer-card, [data-composer-card], .chat-input-v2-editor-part, .chat-input-v2-container';
    const all = (typeof document.querySelectorAll === 'function') ? document.querySelectorAll(sel) : [];
    for (let i = 0; i < all.length; i++) {
      if (isVisibleCardBox(all[i])) return all[i];
    }
    return document.querySelector ? document.querySelector(sel) : null;
  }

  function findActiveTakeoverCard(rawCard) {
    if (typeof document.querySelectorAll !== 'function') return null;
    const rawRect = (rawCard && typeof rawCard.getBoundingClientRect === 'function') ? rawCard.getBoundingClientRect() : null;
    const rawVisible = Boolean(rawCard && isVisibleCardBox(rawCard) && rawRect && rawRect.height >= 28);

    const candidates = [];
    const explicit = document.querySelectorAll(
      '[data-testid="interaction-takeover-card"], [data-testid="side-question-panel"], [data-testid="queued-messages-card"]'
    );
    for (let i = 0; i < explicit.length; i++) {
      if (isVisibleCardBox(explicit[i])) candidates.push(explicit[i]);
    }

    if (candidates.length === 0 && typeof document.querySelector === 'function') {
      const opt = document.querySelector('[data-testid="ask-question-option"]');
      if (opt && isVisibleCardBox(opt.parentElement || opt)) {
        let cur = opt.parentElement;
        let picked = null;
        while (cur && cur !== document.body && cur !== document.documentElement) {
          if (rawCard && typeof cur.contains === 'function' && cur.contains(rawCard)) break;
          const tid = cur.getAttribute ? (cur.getAttribute('data-testid') || '') : '';
          if (tid === 'conversation-view') break;
          const cs = (typeof window.getComputedStyle === 'function') ? window.getComputedStyle(cur) : null;
          const oy = cs ? cs.overflowY : '';
          if (oy === 'auto' || oy === 'scroll' || oy === 'overlay') break;
          const r = (typeof cur.getBoundingClientRect === 'function') ? cur.getBoundingClientRect() : null;
          if (r && r.height > ((typeof window !== 'undefined' && window.innerHeight) || 900) * 0.78) break;
          const hasCardSkin = Boolean(
            (cs && ((parseFloat(cs.borderTopWidth) || 0) >= 0.5 || (parseFloat(cs.borderTopLeftRadius) || 0) >= 6)) ||
            tid.indexOf('card') >= 0 ||
            tid.indexOf('panel') >= 0 ||
            (cur.classList && cur.classList.contains('agy-card'))
          );
          if (hasCardSkin && isVisibleCardBox(cur)) {
            picked = cur;
          }
          cur = cur.parentElement;
        }
        if (picked) candidates.push(picked);
      }
    }

    if (candidates.length === 0) return null;

    let best = null;
    let bestTop = Infinity;
    for (let j = 0; j < candidates.length; j++) {
      const c = candidates[j];
      const cr = (typeof c.getBoundingClientRect === 'function') ? c.getBoundingClientRect() : null;
      if (!cr) continue;
      if (rawVisible && rawRect) {
        const horizOverlap = Math.min(cr.right, rawRect.right) - Math.max(cr.left, rawRect.left);
        if (horizOverlap < rawRect.width * 0.45) continue;
        if (cr.top >= rawRect.bottom) continue;
        if (cr.bottom < rawRect.top - 96) continue;
      }
      if (cr.top < bestTop) {
        bestTop = cr.top;
        best = c;
      }
    }
    return best;
  }

  function findComposerOuterShell(rawCard) {
    if (!rawCard || typeof rawCard.getBoundingClientRect !== 'function') return null;
    const rawRect = rawCard.getBoundingClientRect();
    if (!rawRect || rawRect.width < 120 || rawRect.height < 28) return null;
    let cur = rawCard.parentElement;
    let best = null;
    for (let depth = 0; depth < 2 && cur && cur !== document.body && cur !== document.documentElement; depth++) {
      const pr = (typeof cur.getBoundingClientRect === 'function') ? cur.getBoundingClientRect() : null;
      if (!pr || pr.width <= 0 || pr.height <= 0) break;
      const topExtra = rawRect.top - pr.top;
      const botDiff = Math.abs(pr.bottom - rawRect.bottom);
      const widthDiff = pr.width - rawRect.width;
      // Match a tight outer shell card that wraps the composer + a compact header strip
      // (e.g., "This Computer / No Project" on the new-conversation screen, 18..68px tall above rawCard).
      if (widthDiff >= -2 && widthDiff <= 28 && topExtra >= 18 && topExtra <= 68 && botDiff <= 18) {
        const cs = (typeof window.getComputedStyle === 'function') ? window.getComputedStyle(cur) : null;
        const hasShellSkin = !cs || Boolean(
          (parseFloat(cs.borderTopLeftRadius) || 0) >= 8 ||
          (parseFloat(cs.borderTopWidth) || 0) >= 0.5 ||
          (cs.backgroundColor && cs.backgroundColor !== 'transparent' && cs.backgroundColor !== 'rgba(0, 0, 0, 0)')
        );
        if (hasShellSkin) best = cur;
      }
      cur = cur.parentElement;
    }
    return best;
  }

  function findComposerCard() {
    const raw = findRawComposerCard();
    return findActiveTakeoverCard(raw) || findComposerOuterShell(raw) || raw;
  }

  function findComposerBottomToolbar() {
    const card = findRawComposerCard();
    const cr = (card && typeof card.getBoundingClientRect === 'function') ? card.getBoundingClientRect() : null;
    const editor = (card && typeof card.querySelector === 'function')
      ? card.querySelector('textarea, [contenteditable="true"], [role="textbox"]')
      : null;
    const er = (editor && typeof editor.getBoundingClientRect === 'function') ? editor.getBoundingClientRect() : null;

    function isStrictlyBelowEditor(el) {
      if (!el || typeof el.getBoundingClientRect !== 'function') return true;
      const r = el.getBoundingClientRect();
      if (!r || r.height <= 0) return true;
      // Reject any header bar sitting above the editable input (e.g. "This Computer / No Project").
      if (er && er.height >= 12 && r.bottom <= er.top + 8) return false;
      if (cr && cr.height >= 50 && r.height < cr.height * 0.72 && r.top < cr.top + cr.height * 0.45) return false;
      return true;
    }

    const directs = (typeof document.querySelectorAll === 'function')
      ? document.querySelectorAll('[data-testid="input-box-bottom-toolbar"], .agy-composer-footer')
      : [];
    let bestDirect = null;
    let bestDirectBottom = -1;
    for (let i = 0; i < directs.length; i++) {
      const d = directs[i];
      if (!isVisibleCardBox(d)) continue;
      if (!isStrictlyBelowEditor(d)) continue;
      const dr = (typeof d.getBoundingClientRect === 'function') ? d.getBoundingClientRect() : null;
      const b = dr ? dr.bottom : 0;
      if (b >= bestDirectBottom) {
        bestDirectBottom = b;
        bestDirect = d;
      }
    }
    if (bestDirect) return bestDirect;

    if (!card) return null;
    const perm = card.querySelector('[data-testid="permissions-selector-trigger"]');
    if (perm && isVisibleElement(perm) && perm.parentElement && isStrictlyBelowEditor(perm)) {
      return perm.parentElement;
    }
    const btns = card.querySelectorAll('button[aria-haspopup="menu"], button[type="submit"], button[aria-label*="Send"]');
    let bestParent = null;
    let bestBottom = -1;
    for (let i = 0; i < btns.length; i++) {
      const btn = btns[i];
      if (!isVisibleElement(btn) || !btn.parentElement) continue;
      if (!isStrictlyBelowEditor(btn)) continue;
      const br = (typeof btn.getBoundingClientRect === 'function') ? btn.getBoundingClientRect() : null;
      const b = br ? br.bottom : 0;
      if (b >= bestBottom) {
        bestBottom = b;
        bestParent = btn.parentElement;
      }
    }
    return bestParent;
  }

  function computeStageClearancePx(state, card) {
    if (!state || !card) return 0;
    const visActive = Boolean(state.musicVisualizer && state.musicVisualizer !== 'off' && !state.isZenMuted);
    const visPx = !visActive ? 0 : (state.musicVisualizer === 'piano' ? 20 : 22);

    const petActive = Boolean(state.petVisible && state.carrierMode !== 'desktopOnly');
    let petPx = 0;
    if (petActive) {
      const seen = new Set([state.species || 'nyx']);
      const comps = Array.isArray(state.companions) ? state.companions : [];
      for (let i = 0; i < comps.length; i++) {
        if (comps[i]) seen.add(comps[i]);
      }
      const totalPets = Math.max(1, seen.size);
      const formation = state.squadFormation || 'topPlayground';
      const topN = (formation === 'aroundBox' && totalPets >= 3)
        ? Math.max(1, totalPets - Math.min(4, totalPets >= 6 ? 4 : 2))
        : Math.max(1, totalPets);

      const base = state.petScale === 2 ? 40 : (state.petScale === 4 ? 64 : 48);
      const crowdMult = totalPets <= 3 ? 1.0 : (totalPets <= 6 ? 0.90 : (totalPets <= 12 ? 0.78 : 0.66));
      const cardW = Math.max(320, card.offsetWidth || 600);
      const maxPerSlot = Math.floor((cardW * 0.84) / Math.max(1, topN)) - 3;
      const fittedMain = Math.max(24, Math.min(Math.round(base * crowdMult), Math.max(24, maxPerSlot)));

      const footY = (visActive && state.musicVisualizer === 'piano')
        ? -14
        : ((visActive && state.musicVisualizer === 'soundwave') ? -5 : (state.isPixelated ? 1 : 4));
      const headwearExtra = (!state.isZenMuted && state.equippedAccessory && state.equippedAccessory !== 'none') ? 8 : 0;
      petPx = Math.max(0, Math.round(fittedMain - footY + headwearExtra + 8));
    }
    return Math.max(visPx, petPx);
  }

  function findConversationScrollTarget(card) {
    const convAnc = card.closest ? card.closest('[data-testid="conversation-view"], [data-cascade-id]') : null;
    const scope = convAnc || document.body;
    if (!scope || typeof scope.querySelectorAll !== 'function') return null;
    const cardRect = (typeof card.getBoundingClientRect === 'function') ? card.getBoundingClientRect() : null;
    const minW = (cardRect && cardRect.width > 0) ? cardRect.width * 0.45 : 200;
    const rawList = scope.querySelectorAll('div, main, section');
    const candidates = [scope];
    for (let i = 0; i < rawList.length; i++) candidates.push(rawList[i]);

    let bestDisjoint = null;
    let bestDisjointArea = 0;
    let bestContaining = null;
    let bestContainingArea = Infinity;

    for (let i = 0; i < candidates.length; i++) {
      const el = candidates[i];
      if (!el || el === document.body || el === document.documentElement) continue;
      if (el === card || card.contains(el) || isPrismInternalNode(el)) continue;
      if (el.closest && el.closest('pre, .code-block, .md-table-host, [role="menu"], [role="listbox"], [role="dialog"]')) continue;

      const cs = (typeof window.getComputedStyle === 'function') ? window.getComputedStyle(el) : null;
      const oy = cs ? cs.overflowY : '';
      const isScrollStyle = (oy === 'auto' || oy === 'scroll' || oy === 'overlay');
      const isRadixViewport = (typeof el.hasAttribute === 'function' && el.hasAttribute('data-radix-scroll-area-viewport'));
      if (!isScrollStyle && !isRadixViewport) continue;

      const r = (typeof el.getBoundingClientRect === 'function') ? el.getBoundingClientRect() : null;
      if (!r || r.width < minW || r.height < 100) continue;
      if (cardRect && cardRect.width > 0) {
        if (r.top > cardRect.bottom) continue;
        const horizOverlap = Math.min(r.right, cardRect.right) - Math.max(r.left, cardRect.left);
        if (horizOverlap < minW) continue;
      }

      const area = r.width * r.height;
      if (typeof el.contains === 'function' && el.contains(card)) {
        if (area < bestContainingArea) {
          bestContainingArea = area;
          bestContaining = el;
        }
      } else if (area > bestDisjointArea) {
        bestDisjointArea = area;
        bestDisjoint = el;
      }
    }

    if (bestDisjoint) {
      return { scrollEl: bestDisjoint, padEl: bestDisjoint, mode: 'disjoint' };
    }
    if (bestContaining) {
      let branch = card;
      while (branch.parentElement && branch.parentElement !== bestContaining) {
        branch = branch.parentElement;
      }
      let msgBranch = branch.previousElementSibling;
      while (msgBranch && isPrismInternalNode(msgBranch)) {
        msgBranch = msgBranch.previousElementSibling;
      }
      return {
        scrollEl: bestContaining,
        padEl: msgBranch || bestContaining,
        mode: msgBranch ? 'stickySibling' : 'containing'
      };
    }
    return null;
  }

  function measureInnerBottomClearance(padEl, origPadPb) {
    let total = origPadPb;
    let cur = padEl.lastElementChild || (padEl.children && padEl.children[padEl.children.length - 1]) || null;
    let depth = 0;
    while (cur && depth < 6) {
      if (!isPrismInternalNode(cur)) {
        const cs = (typeof window.getComputedStyle === 'function') ? window.getComputedStyle(cur) : null;
        if (cs) {
          total += (parseFloat(cs.paddingBottom) || 0) + (parseFloat(cs.marginBottom) || 0);
        }
        const kids = cur.children ? cur.children.length : 0;
        if (kids === 0 && !(cur.textContent || '').trim() && (cur.offsetHeight || 0) > 0 && (cur.offsetHeight || 0) <= 320) {
          total += cur.offsetHeight;
          break;
        }
        cur = cur.lastElementChild || (cur.children && cur.children[kids - 1]) || null;
      } else {
        break;
      }
      depth++;
    }
    return total;
  }

  function restoreTrackedScrollPadding() {
    if (trackedPadEl) {
      const origInline = trackedPadEl.getAttribute('data-pp-orig-inline-pb');
      if (origInline !== null) {
        trackedPadEl.style.paddingBottom = origInline;
        trackedPadEl.removeAttribute('data-pp-orig-inline-pb');
      }
      trackedPadEl.removeAttribute('data-pp-base-pb');
      trackedPadEl = null;
    }
    if (trackedScrollEl) {
      const origSpb = trackedScrollEl.getAttribute('data-pp-orig-inline-spb');
      if (origSpb !== null) {
        trackedScrollEl.style.scrollPaddingBottom = origSpb;
        trackedScrollEl.removeAttribute('data-pp-orig-inline-spb');
      }
      trackedScrollEl = null;
    }
    trackedScrollCard = null;
    lastAppliedScrollExtraPx = -1;
  }

  function scrubLegacyComposerMargin() {
    const stage = document.getElementById ? document.getElementById('pp-playhead-stage') : null;
    if (stage && stage.style.opacity) {
      stage.style.opacity = '';
      stage.style.pointerEvents = '';
    }
    const vis = document.getElementById ? document.getElementById('pp-music-visualizer-wrap') : null;
    if (vis && vis.style.opacity) {
      vis.style.opacity = '';
    }
    if (typeof document.querySelectorAll !== 'function') return;
    const legacyMt = document.querySelectorAll('[data-pp-orig-inline-mt]');
    for (let i = 0; i < legacyMt.length; i++) {
      legacyMt[i].style.marginTop = legacyMt[i].getAttribute('data-pp-orig-inline-mt') || '';
      legacyMt[i].removeAttribute('data-pp-orig-inline-mt');
      legacyMt[i].removeAttribute('data-pp-base-mt');
    }
    const legacyPt = document.querySelectorAll('[data-pp-orig-inline-pt]');
    for (let j = 0; j < legacyPt.length; j++) {
      legacyPt[j].style.paddingTop = legacyPt[j].getAttribute('data-pp-orig-inline-pt') || '';
      legacyPt[j].removeAttribute('data-pp-orig-inline-pt');
    }
  }

  function clearStageClearance() {
    restoreTrackedScrollPadding();
    scrubLegacyComposerMargin();
    if (document.documentElement && document.documentElement.style && typeof document.documentElement.style.removeProperty === 'function') {
      document.documentElement.style.removeProperty('--pp-stage-clearance');
    }
  }

  function syncStageClearance(state) {
    scrubLegacyComposerMargin();
    const card = findComposerCard();
    if (!card || !card.parentElement) {
      clearStageClearance();
      return 0;
    }
    const clearancePx = computeStageClearancePx(state, card);
    if (document.documentElement && document.documentElement.style && typeof document.documentElement.style.setProperty === 'function') {
      document.documentElement.style.setProperty('--pp-stage-clearance', clearancePx + 'px');
    }
    if (clearancePx <= 0) {
      clearStageClearance();
      return 0;
    }

    let target = null;
    if (trackedScrollEl && trackedPadEl && trackedScrollCard === card
        && trackedScrollEl.isConnected !== false && trackedPadEl.isConnected !== false) {
      target = { scrollEl: trackedScrollEl, padEl: trackedPadEl, mode: trackedScrollMode };
    } else {
      target = findConversationScrollTarget(card);
    }
    if (!target || !target.scrollEl || !target.padEl) {
      if (trackedPadEl || trackedScrollEl) restoreTrackedScrollPadding();
      return clearancePx;
    }
    const scrollEl = target.scrollEl;
    const padEl = target.padEl;
    trackedScrollMode = target.mode || 'disjoint';
    trackedScrollCard = card;

    if ((trackedScrollEl && trackedScrollEl !== scrollEl) || (trackedPadEl && trackedPadEl !== padEl)) {
      restoreTrackedScrollPadding();
    }

    const scrollRect = (typeof scrollEl.getBoundingClientRect === 'function') ? scrollEl.getBoundingClientRect() : null;
    const cardRect = (typeof card.getBoundingClientRect === 'function') ? card.getBoundingClientRect() : null;
    if (!scrollRect || !cardRect || cardRect.height <= 0) {
      return clearancePx;
    }

    if (!trackedPadEl) {
      trackedPadEl = padEl;
      padEl.setAttribute('data-pp-orig-inline-pb', padEl.style.paddingBottom || '');
      const pcs = (typeof window.getComputedStyle === 'function') ? window.getComputedStyle(padEl) : null;
      const basePb = pcs ? (parseFloat(pcs.paddingBottom) || 0) : 0;
      padEl.setAttribute('data-pp-base-pb', String(basePb));

      trackedScrollEl = scrollEl;
      scrollEl.setAttribute('data-pp-orig-inline-spb', scrollEl.style.scrollPaddingBottom || '');
      lastAppliedScrollExtraPx = 0;
    }

    const rawCard = findRawComposerCard();
    const rawRect = (rawCard && rawCard !== card && typeof rawCard.getBoundingClientRect === 'function')
      ? rawCard.getBoundingClientRect()
      : null;
    const takeoverLiftPx = (rawRect && rawRect.height > 0 && rawRect.top > cardRect.top)
      ? Math.round(rawRect.top - cardRect.top)
      : 0;

    const basePb = parseFloat(padEl.getAttribute('data-pp-base-pb')) || 0;
    let extraPb = 0;
    if (target.mode === 'stickySibling') {
      extraPb = clearancePx + 6;
    } else {
      const stageTopY = cardRect.top - clearancePx;
      const nativeClearance = measureInnerBottomClearance(padEl, basePb);
      const totalNeededFromScrollBottom = Math.max(0, Math.ceil(scrollRect.bottom - stageTopY + 8));
      const maxAllowedExtra = clearancePx + takeoverLiftPx + 14;
      extraPb = Math.min(maxAllowedExtra, Math.max(0, totalNeededFromScrollBottom - Math.round(nativeClearance)));
    }

    const deltaPb = lastAppliedScrollExtraPx >= 0 ? Math.abs(extraPb - lastAppliedScrollExtraPx) : 999;
    const suppressJitter = lastAppliedScrollExtraPx >= 0 && (deltaPb <= 6 || hasActiveTextSelection());
    if (extraPb !== lastAppliedScrollExtraPx && !suppressJitter) {
      const prevExtra = Math.max(0, lastAppliedScrollExtraPx);
      const scs = (typeof window.getComputedStyle === 'function') ? window.getComputedStyle(scrollEl) : null;
      const isColReverse = Boolean(scs && scs.flexDirection === 'column-reverse');
      const distFromBottom = (typeof scrollEl.scrollHeight === 'number' && typeof scrollEl.clientHeight === 'number')
        ? (scrollEl.scrollHeight - (scrollEl.scrollTop || 0) - scrollEl.clientHeight)
        : 999;
      const wasPinnedAtBottom = !isColReverse && distFromBottom <= Math.max(36, prevExtra + 28);

      const finalPbPx = Math.round(basePb + extraPb) + 'px';
      padEl.style.paddingBottom = finalPbPx;
      scrollEl.style.scrollPaddingBottom = finalPbPx;
      lastAppliedScrollExtraPx = extraPb;

      if (wasPinnedAtBottom && extraPb > prevExtra && typeof scrollEl.scrollTop === 'number') {
        scrollEl.scrollTop += (extraPb - prevExtra);
      }
    }
    return clearancePx;
  }

  function findUnclippedOverlayHost(card) {
    let p = card.parentElement;
    let steps = 0;
    while (p && p !== document.body && p !== document.documentElement && steps < 5) {
      const cs = (typeof window.getComputedStyle === 'function') ? window.getComputedStyle(p) : null;
      if (!cs) break;
      const ox = cs.overflowX;
      const oy = cs.overflowY;
      const clips = (
        ox === 'hidden' || ox === 'clip' || ox === 'auto' || ox === 'scroll' ||
        oy === 'hidden' || oy === 'clip' || oy === 'auto' || oy === 'scroll'
      );
      if (!clips) return p;
      p = p.parentElement;
      steps++;
    }
    return card.parentElement;
  }

  function anchorOverlayToComposer(el, includeHeight, placeAfter, padPx) {
    const card = findComposerCard();
    if (!card || !card.parentElement || !el) return false;
    const parent = findUnclippedOverlayHost(card);
    if (!parent) return false;
    const pcs = (typeof window.getComputedStyle === 'function') ? window.getComputedStyle(parent) : null;
    if (pcs && pcs.position === 'static') {
      parent.style.position = 'relative';
    }

    let anchorChild = card;
    while (anchorChild.parentElement && anchorChild.parentElement !== parent) {
      anchorChild = anchorChild.parentElement;
    }

    if (placeAfter) {
      if (anchorChild.nextElementSibling !== el) {
        if (anchorChild.nextElementSibling) parent.insertBefore(el, anchorChild.nextElementSibling);
        else parent.appendChild(el);
      }
    } else if (el.parentElement !== parent) {
      parent.insertBefore(el, anchorChild);
    }

    let baseTop = card.offsetTop;
    let baseLeft = card.offsetLeft;
    let baseW = card.offsetWidth;
    let baseH = card.offsetHeight;
    if (parent !== card.parentElement && typeof card.getBoundingClientRect === 'function' && typeof parent.getBoundingClientRect === 'function') {
      const cr = card.getBoundingClientRect();
      const pr = parent.getBoundingClientRect();
      const bt = pcs ? (parseFloat(pcs.borderTopWidth) || 0) : 0;
      const bl = pcs ? (parseFloat(pcs.borderLeftWidth) || 0) : 0;
      baseTop = Math.round(cr.top - pr.top - bt + (parent.scrollTop || 0));
      baseLeft = Math.round(cr.left - pr.left - bl + (parent.scrollLeft || 0));
      if (cr.width > 0) baseW = Math.round(cr.width);
      if (cr.height > 0) baseH = Math.round(cr.height);
    }

    const p = Number(padPx) || 0;
    const nextTop = (baseTop - p) + 'px';
    const nextLeft = (baseLeft - p) + 'px';
    const nextWidth = (baseW + p * 2) + 'px';
    if (el.style.top !== nextTop) el.style.top = nextTop;
    if (el.style.left !== nextLeft) el.style.left = nextLeft;
    if (el.style.width !== nextWidth) el.style.width = nextWidth;
    if (includeHeight) {
      const nextHeight = (baseH + p * 2) + 'px';
      if (el.style.height !== nextHeight) el.style.height = nextHeight;
    }
    return true;
  }

  /// Single-source-of-truth cascade ID detection scoped strictly to the active visible composer (`rawCard`).
  /// NEVER scans bare `[data-cascade-id]` globally or falls back to invisible/sidebar elements (prevents new
  /// conversations from inheriting a previous/sidebar conversation's context %).
  function detectActiveCascadeId() {
    const rawCard = findRawComposerCard();
    if (!rawCard) return '';
    // 1) Direct ancestor carrying `data-cascade-id` (standard Antigravity conversation layout).
    if (typeof rawCard.closest === 'function') {
      const ancCidEl = rawCard.closest('[data-cascade-id]');
      if (ancCidEl && !isPrismInternalNode(ancCidEl)) {
        const cid = (ancCidEl.getAttribute('data-cascade-id') || '').trim();
        if (cid) return cid;
      }
      // 2) Inside a `conversation-view` container: check its own attribute or a visible descendant.
      const ancView = rawCard.closest('[data-testid="conversation-view"]');
      if (ancView && !isPrismInternalNode(ancView)) {
        const ownCid = (ancView.getAttribute('data-cascade-id') || '').trim();
        if (ownCid) return ownCid;
        if (typeof ancView.querySelectorAll === 'function') {
          const inner = ancView.querySelectorAll('[data-cascade-id]');
          for (let i = 0; i < inner.length; i++) {
            const el = inner[i];
            if (!isVisibleElement(el)) continue;
            const c = (el.getAttribute('data-cascade-id') || '').trim();
            if (c) return c;
          }
        }
        return '';
      }
    }
    // 3) Sibling/pane layout (up to 3 ancestor levels above `rawCard`): only match a VISIBLE
    //    `[data-testid="conversation-view"][data-cascade-id]` horizontally aligned with `rawCard`.
    const rawRect = (typeof rawCard.getBoundingClientRect === 'function') ? rawCard.getBoundingClientRect() : null;
    let cur = rawCard.parentElement;
    for (let depth = 0; depth < 3 && cur && cur !== document.body && cur !== document.documentElement; depth++) {
      if (typeof cur.querySelectorAll === 'function') {
        const views = cur.querySelectorAll('[data-testid="conversation-view"][data-cascade-id]');
        for (let j = 0; j < views.length; j++) {
          const v = views[j];
          if (!isVisibleCardBox(v)) continue;
          const vr = (typeof v.getBoundingClientRect === 'function') ? v.getBoundingClientRect() : null;
          if (rawRect && vr && rawRect.width > 0 && vr.width > 0) {
            const overlap = Math.min(vr.right, rawRect.right) - Math.max(vr.left, rawRect.left);
            if (overlap < rawRect.width * 0.5) continue;
          }
          const cid = (v.getAttribute('data-cascade-id') || '').trim();
          if (cid) return cid;
        }
      }
      cur = cur.parentElement;
    }
    return '';
  }

  function scrubMismatchedMetrics(state, domCid) {
    if (!state || !state.metrics) return;
    if (!findRawComposerCard()) return;
    const mCid = (state.metrics.cid || '').trim();
    if (!domCid) {
      if (mCid || Number(state.metrics.pct) > 0) state.metrics = null;
    } else if (mCid && mCid !== domCid) {
      state.metrics = null;
    }
  }

  function checkAndReportActiveCascade(skipResync) {
    const hasComposer = Boolean(findRawComposerCard());
    const cid = hasComposer ? detectActiveCascadeId() : '';
    if (hasComposer && cid !== lastReportedCascadeId) {
      lastReportedCascadeId = cid;
      emitToNative({ type: 'activeCascade', cid: cid });
      if (!skipResync && currentState) {
        currentState.activeCascadeId = cid;
        scrubMismatchedMetrics(currentState, cid);
        for (let i = 0; i < modules.length; i++) {
          const m = modules[i];
          if (mounted.has(m.id) && (m.id === 'footerHUD' || m.id === 'perimeterRing' || m.id === 'playheadPet')) {
            try { m.update(currentState); } catch (_) {}
          }
        }
      }
    }
    return cid;
  }

  function focusLexicalEditor(editor) {
    editor.focus();
    try {
      if (typeof window.getSelection === 'function' && typeof document.createRange === 'function') {
        const target = editor.querySelector('p') || editor;
        const range = document.createRange();
        range.selectNodeContents(target);
        range.collapse(false);
        const sel = window.getSelection();
        if (sel) {
          sel.removeAllRanges();
          sel.addRange(range);
        }
      }
    } catch (_) {}
  }

  function dispatchLexicalText(editor, text) {
    let ok = false;
    try {
      if (typeof document.execCommand === 'function') {
        ok = Boolean(document.execCommand('insertText', false, text));
      }
    } catch (_) {}
    if (!ok && typeof InputEvent === 'function') {
      try {
        const ev = new InputEvent('beforeinput', {
          bubbles: true,
          cancelable: true,
          inputType: 'insertText',
          data: text
        });
        editor.dispatchEvent(ev);
      } catch (_) {}
    }
  }

  function isVisibleOverlayNode(el) {
    if (!el) return false;
    if (el.id && el.id.indexOf('pp-') === 0) return false;
    if (el.closest && el.closest('[id^="pp-"], [aria-hidden="true"], [data-testid="model-selector-menu"], [data-testid="permissions-menu"], [data-testid="context-menu-popup"]')) {
      return false;
    }
    const rects = typeof el.getClientRects === 'function' ? el.getClientRects() : null;
    return el.offsetParent !== null || Boolean(rects && rects.length > 0);
  }

  function findCompactSlashMenuOption() {
    const menus = document.querySelectorAll(
      '[data-testid="slash-command-menu"], [data-testid*="slash"], [data-testid*="typeahead"], [data-testid="fastpick"], .agy-fastpick, [data-lexical-typeahead-menu], #typeahead-menu, [class*="typeahead"], [data-radix-popper-content-wrapper], [role="listbox"], [role="menu"]'
    );
    for (let m = 0; m < menus.length; m++) {
      const menu = menus[m];
      if (!isVisibleOverlayNode(menu)) continue;

      const items = menu.querySelectorAll('[role="option"], [role="menuitem"], .agy-overlay-item, button, li');
      for (let i = 0; i < items.length; i++) {
        const it = items[i];
        const txt = (it.textContent || '').trim();
        if (/^\/?compact(?:\b|\s|$)/i.test(txt)) {
          return it;
        }
      }
    }

    const standaloneOptions = document.querySelectorAll('[role="option"], [role="menuitem"], .agy-overlay-item');
    for (let j = 0; j < standaloneOptions.length; j++) {
      const opt = standaloneOptions[j];
      if (!isVisibleOverlayNode(opt)) continue;
      const txt = (opt.textContent || '').trim();
      if (/^\/?compact(?:\b|\s|$)/i.test(txt)) {
        return opt;
      }
    }
    return null;
  }

  function triggerElementSelect(el) {
    const opts = { bubbles: true, cancelable: true, view: window };
    try { if (typeof PointerEvent === 'function') el.dispatchEvent(new PointerEvent('pointerdown', opts)); } catch (_) {}
    try { el.dispatchEvent(new MouseEvent('mousedown', opts)); } catch (_) {}
    try { if (typeof PointerEvent === 'function') el.dispatchEvent(new PointerEvent('pointerup', opts)); } catch (_) {}
    try { el.dispatchEvent(new MouseEvent('mouseup', opts)); } catch (_) {}
    try { el.click(); } catch (_) {}
  }

  function insertCompactToComposer(onResolved) {
    const editor = document.querySelector('[data-testid="agent-input-box"] [contenteditable="true"], [data-lexical-editor="true"], [data-composer-card] textarea, .chat-input-v2-input-box-editable');
    const card = findRawComposerCard();
    const hasAttachments = Boolean(card && card.querySelector && card.querySelector('[data-testid="input-attachment"], [data-testid="attached-context-pill"]'));
    if (editor) {
      const existing = (editor.textContent || '').trim();
      // Never overwrite an unsent user draft prompt or attachments!
      if ((existing.length > 0 && existing !== '/compact' && existing !== '/') || hasAttachments) {
        if (typeof navigator !== 'undefined' && navigator.clipboard && navigator.clipboard.writeText) {
          navigator.clipboard.writeText('/compact').catch(function () {});
        }
        if (typeof onResolved === 'function') onResolved('draft_preserved_copied');
        return 'draft_preserved_copied';
      }

      focusLexicalEditor(editor);
      if (existing === '/compact' || existing === '/') {
        try {
          document.execCommand('selectAll', false, null);
          document.execCommand('delete', false, null);
        } catch (_) {}
      }

      // Stage 1: Wait 1 frame so Lexical's `selectionchange` registers a live RangeSelection, then type '/'
      setTimeout(function () {
        focusLexicalEditor(editor);
        dispatchLexicalText(editor, '/');

        // Stage 2: Type 'compact' on the next frame so LexicalTypeaheadMenuPlugin opens & filters to `/compact`
        setTimeout(function () {
          dispatchLexicalText(editor, 'compact');

          // Stage 3: Locate and click the official `/compact` item in the popup slash menu!
          let attempts = 0;
          function tryPickSlashItem() {
            attempts += 1;
            const opt = findCompactSlashMenuOption();
            if (opt) {
              triggerElementSelect(opt);
              setTimeout(function () {
                const afterTxt = (editor.textContent || '').trim();
                const hasPill = Boolean(editor.querySelector && editor.querySelector('[data-testid="entity-pill"], .inline-pill, [data-lexical-decorator="true"]'));
                const status = (afterTxt.length === 0 && !hasPill) ? 'executed' : 'pill_selected';
                if (typeof onResolved === 'function') onResolved(status);
              }, 36);
              return;
            }
            if (attempts < 3) {
              setTimeout(tryPickSlashItem, 45);
            } else if (typeof onResolved === 'function') {
              onResolved('menu_opened');
            }
          }
          setTimeout(tryPickSlashItem, 40);
        }, 24);
      }, 16);

      return 'triggered';
    }

    if (typeof navigator !== 'undefined' && navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText('/compact').catch(function () {});
    }
    if (typeof onResolved === 'function') onResolved('copied');
    return 'copied';
  }

  function onGlobalShortcut(e) {
    // Option + Shift + P opens/closes PrismPet Settings anywhere in Antigravity
    if (e.altKey && e.shiftKey && !e.metaKey && !e.ctrlKey && e.code === 'KeyP') {
      e.preventDefault();
      if (settingsController && typeof settingsController.toggle === 'function') {
        settingsController.toggle(document.getElementById('pp-footer-hud-pill'));
      }
      return;
    }
    // Option + Shift + M toggles Focus / Presentation Zen Mute
    if (e.altKey && e.shiftKey && !e.metaKey && !e.ctrlKey && !e.isComposing && e.code === 'KeyM') {
      e.preventDefault();
      if (currentState) {
        const nextMute = !Boolean(currentState.focusMute);
        const next = Object.assign({}, currentState, {
          focusMute: nextMute,
          isZenMuted: nextMute || Boolean(currentState.autoMirrorMute && currentState.isScreenMirrored)
        });
        runtime.sync(next);
      }
      emitToNative({ type: 'updateConfig', patch: { toggleFocusMute: true } });
    }
  }
  document.addEventListener('keydown', onGlobalShortcut, true);

  function hasMountedRemountConsumer() {
    for (let i = 0; i < modules.length; i++) {
      const m = modules[i];
      if (mounted.has(m.id) && typeof m.onRemountCheck === 'function') {
        return true;
      }
    }
    return false;
  }

  function ensureSharedCardResizeObserver() {
    const card = findComposerCard();
    if (!card || typeof ResizeObserver !== 'function') {
      if (sharedCardRO) {
        sharedCardRO.disconnect();
        sharedCardRO = null;
      }
      observedResizeCard = null;
      return;
    }
    if (sharedCardRO && observedResizeCard === card) return;
    if (sharedCardRO) sharedCardRO.disconnect();
    observedResizeCard = card;
    sharedCardRO = new ResizeObserver(function () {
      if (resizeRafId) return;
      const runAligned = function () {
        resizeRafId = null;
        if (!currentState) return;
        const liveCard = findComposerCard();
        if (!liveCard) return;
        if (liveCard !== observedResizeCard) {
          ensureSharedCardResizeObserver();
        }
        syncStageClearance(currentState);
        // Deterministic overlay alignment order in a single rAF: ring -> piano/wave -> pets!
        const order = ['perimeterRing', 'musicVisualizer', 'playheadPet'];
        for (let oi = 0; oi < order.length; oi++) {
          const targetId = order[oi];
          for (let i = 0; i < modules.length; i++) {
            const m = modules[i];
            if (m.id === targetId && mounted.has(m.id) && typeof m.onCardResize === 'function') {
              try { m.onCardResize(liveCard, currentState); } catch (_) {}
            }
          }
        }
      };
      if (typeof requestAnimationFrame === 'function') {
        resizeRafId = requestAnimationFrame(runAligned);
      } else {
        runAligned();
      }
    });
    sharedCardRO.observe(card);
  }

  function ensureSharedObserver() {
    ensureSharedCardResizeObserver();
    if (mounted.size === 0 || !hasMountedRemountConsumer()) {
      if (sharedMO) {
        sharedMO.disconnect();
        sharedMO = null;
      }
      if (moTimer) {
        clearTimeout(moTimer);
        moTimer = null;
      }
      return;
    }
    if (sharedMO || !document.body) return;
    sharedMO = new MutationObserver(function (records) {
      if (moTimer) return;
      if (!hasHostMutation(records)) return;
      moTimer = setTimeout(function () {
        moTimer = null;
        checkAndReportActiveCascade();
        if (!currentState) return;
        syncStageClearance(currentState);
        ensureSharedCardResizeObserver();
        for (let i = 0; i < modules.length; i++) {
          const m = modules[i];
          if (mounted.has(m.id) && typeof m.onRemountCheck === 'function') {
            try { m.onRemountCheck(currentState); } catch (_) {}
          }
        }
      }, 48);
    });
    sharedMO.observe(document.body, {
      childList: true,
      subtree: true,
      attributes: true,
      attributeFilter: ['hidden', 'data-state', 'aria-hidden']
    });
  }

  const runtime = {
    emitToNative: emitToNative,
    isPrismInternalNode: isPrismInternalNode,
    hasHostMutation: hasHostMutation,
    findComposerCard: findComposerCard,
    findRawComposerCard: findRawComposerCard,
    findComposerBottomToolbar: findComposerBottomToolbar,
    findUnclippedOverlayHost: findUnclippedOverlayHost,
    anchorOverlayToComposer: anchorOverlayToComposer,
    syncStageClearance: syncStageClearance,
    clearStageClearance: clearStageClearance,
    detectActiveCascadeId: detectActiveCascadeId,
    insertCompactToComposer: insertCompactToComposer,
    getState: function () { return currentState; },

    registerSettingsController: function (ctrl) {
      settingsController = ctrl;
    },

    toggleSettingsPopover: function (anchorEl) {
      if (settingsController && typeof settingsController.toggle === 'function') {
        settingsController.toggle(anchorEl);
      }
    },

    closeSettingsPopover: function () {
      if (settingsController && typeof settingsController.close === 'function') {
        settingsController.close();
      }
    },

    isSettingsPopoverOpen: function () {
      return Boolean(settingsController && typeof settingsController.isOpen === 'function' && settingsController.isOpen());
    },

    onCustomImportPreview: function (payload) {
      if (settingsController && typeof settingsController.onCustomImportPreview === 'function') {
        settingsController.onCustomImportPreview(payload);
      }
    },

    register: function (mod) {
      modules.push(mod);
    },

    sync: function (nextState) {
      if (!nextState || typeof nextState !== 'object') return 'noop';
      if (!nextState.squadSprites && currentState && currentState.squadSprites) {
        nextState.squadSprites = currentState.squadSprites;
      }
      if (!nextState.milestoneProps && currentState && currentState.milestoneProps) {
        nextState.milestoneProps = currentState.milestoneProps;
      }
      if (!nextState.statsSummary && currentState && currentState.statsSummary) {
        nextState.statsSummary = currentState.statsSummary;
      }
      if (nextState.css === undefined && currentState && currentState.css) {
        nextState.css = currentState.css;
      }
      // Detect active DOM cascade BEFORE rendering and strictly scrub mismatched/stale metrics (fail-closed!).
      const domCid = checkAndReportActiveCascade(true);
      currentState = Object.assign({}, currentState || {}, nextState);
      scrubMismatchedMetrics(currentState, domCid);

      for (let i = 0; i < modules.length; i++) {
        const m = modules[i];
        const want = Boolean(m.shouldEnable(currentState));
        const isOn = mounted.has(m.id);
        if (want && !isOn) {
          try {
            m.mount(currentState);
            mounted.add(m.id);
          } catch (_) {
            try { m.dispose(); } catch (__) {}
          }
        } else if (want && isOn) {
          try { m.update(currentState); } catch (_) {}
        } else if (!want && isOn) {
          try {
            m.dispose();
          } catch (_) {
          } finally {
            mounted.delete(m.id);
          }
        }
      }
      syncStageClearance(currentState);
      if (settingsController && typeof settingsController.refresh === 'function') {
        try { settingsController.refresh(currentState); } catch (_) {}
      }
      ensureSharedObserver();
      return 'ok';
    },

    dispatchTypingColumn: function (xRatio) {
      for (let i = 0; i < modules.length; i++) {
        const m = modules[i];
        if (mounted.has(m.id) && typeof m.onTypingColumn === 'function') {
          try { m.onTypingColumn(xRatio); } catch (_) {}
        }
      }
    },

    dispatchSquadParty: function () {
      for (let i = 0; i < modules.length; i++) {
        const m = modules[i];
        if (mounted.has(m.id) && typeof m.onSquadParty === 'function') {
          try { m.onSquadParty(); } catch (_) {}
        }
      }
    },

    dispatchMilestoneNurture: function () {
      for (let i = 0; i < modules.length; i++) {
        const m = modules[i];
        if (mounted.has(m.id) && typeof m.onMilestoneNurture === 'function') {
          try { m.onMilestoneNurture(); } catch (_) {}
        }
      }
    },

    setRingSpotlight: function (active) {
      for (let i = 0; i < modules.length; i++) {
        const m = modules[i];
        if (mounted.has(m.id) && typeof m.onSpotlightChange === 'function') {
          try { m.onSpotlightChange(Boolean(active)); } catch (_) {}
        }
      }
    },

    dispatchHookMood: function (mood, bubbleText) {
      for (let i = 0; i < modules.length; i++) {
        const m = modules[i];
        if (mounted.has(m.id) && typeof m.onMoodEvent === 'function') {
          try { m.onMoodEvent(mood, bubbleText); } catch (_) {}
        }
      }
    },

    dispatchVisualizerPulse: function (pulseOrIntensity) {
      const evt = (pulseOrIntensity && typeof pulseOrIntensity === 'object')
        ? pulseOrIntensity
        : { kind: 'token', intensity: Number(pulseOrIntensity) || 0.5 };
      for (let i = 0; i < modules.length; i++) {
        const m = modules[i];
        if (mounted.has(m.id) && typeof m.onStreamPulse === 'function') {
          try { m.onStreamPulse(evt); } catch (_) {}
        }
      }
    },

    teardownAll: function () {
      if (settingsController && typeof settingsController.close === 'function') {
        try { settingsController.close(); } catch (_) {}
      }
      document.removeEventListener('keydown', onGlobalShortcut, true);
      for (let i = modules.length - 1; i >= 0; i--) {
        const m = modules[i];
        if (mounted.has(m.id)) {
          try { m.dispose(); } catch (_) {}
          mounted.delete(m.id);
        }
      }
      clearStageClearance();
      if (sharedMO) {
        sharedMO.disconnect();
        sharedMO = null;
      }
      if (moTimer) {
        clearTimeout(moTimer);
        moTimer = null;
      }
      if (sharedCardRO) {
        sharedCardRO.disconnect();
        sharedCardRO = null;
      }
      observedResizeCard = null;
      if (resizeRafId && typeof cancelAnimationFrame === 'function') {
        cancelAnimationFrame(resizeRafId);
        resizeRafId = null;
      }
    }
  };

  window.__PRISMPET_RUNTIME_VER = '7.11.0';
  window.__PrismPetRuntime = runtime;
  window.__prismPetSync = function (state) { return runtime.sync(state); };
  window.__prismPetMood = function (mood, bubble) { runtime.dispatchHookMood(mood, bubble); return 'ok'; };
})();
