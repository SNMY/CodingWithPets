/*
 * 03-footer-hud.js — Compact `ctx` & Official 5h/7d Gemini Quota Inline Composer HUD (v7.4)
 * Mounted INSIDE `[data-testid="input-box-bottom-toolbar"]` between Model picker (left) and Turbo/Send (right).
 * - Displays: `[Circular Ring] ctx 51% · 5h 98% 4h57m · 7d 54% 3d18h` (zero raw token fallback confusion!)
 * - Focus-Gated 1-Minute Countdown Ticker: Updates `4h57m` -> `4h56m` via pure local timestamp subtraction
 *   once every 60s ONLY while the window is visible & focused (`0` background timers when unfocused!).
 * - At >=80% context, exposes a crisp 1-click mini `压缩` pill right next to `ctx XX%`.
 * - Hovering illuminates the outer Perimeter Progress Ring (`RT.setRingSpotlight(true)`).
 */
(function () {
  'use strict';
  const RT = window.__PrismPetRuntime;
  if (!RT) return;

  const STYLE_ID = 'pp-footer-hud-style';
  const PILL_ID = 'pp-footer-hud-pill';
  let focusBound = false;
  let minuteTimer = null;
  let lastExpiredSyncKey = '';
  let lastTxtHTML = '';
  let lastExtraHTML = '';

  const CAT_ICON_SVG = '<svg class="pp-fh-cat" width="13" height="12" viewBox="0 0 16 14" fill="currentColor" aria-hidden="true"><path d="M2 1h2v1h1v1h6V2h1V1h2v4h1v5h-1v2h-2v1H4v-1H2v-2H1V5h1V1zm3 5v2h2V6H5zm4 0v2h2V6H9z"/></svg>';
  const MINI_RING_SVG = '<svg class="pp-fh-ring" width="14" height="14" viewBox="0 0 14 14" aria-hidden="true">'
    + '<circle class="pp-fh-ring-trk" cx="7" cy="7" r="5.1" />'
    + '<circle class="pp-fh-ring-prg" cx="7" cy="7" r="5.1" pathLength="100" stroke-dasharray="100" stroke-dashoffset="96" />'
    + '</svg>';
  const CHEVRON_SVG = '<svg class="pp-fh-chev" width="10" height="10" viewBox="0 0 12 12" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M3 4.5L6 7.5L9 4.5"/></svg>';

  function ensureStyle() {
    if (document.getElementById(STYLE_ID)) return;
    const st = document.createElement('style');
    st.id = STYLE_ID;
    st.textContent = [
      '#' + PILL_ID + '{',
      '  display:inline-flex;align-items:center;gap:5.5px;',
      '  margin-left:auto;margin-right:4px;padding:0 8px;height:26px;',
      '  border-radius:6px;border:none;background:transparent;',
      '  font-family:inherit;font-size:11.6px;font-weight:450;line-height:1;white-space:nowrap;',
      '  font-variant-numeric:tabular-nums;user-select:none;cursor:pointer;',
      '  flex-shrink:1;min-width:0;overflow:hidden;',
      '  color:var(--muted-foreground,#6E6A61);',
      '  transition:background-color .14s ease,color .14s ease;',
      '}',
      '#' + PILL_ID + ':hover,#' + PILL_ID + '[data-open="1"]{',
      '  background:color-mix(in srgb,var(--foreground,#888) 7%,transparent);',
      '  color:var(--foreground,#1C1814);',
      '}',
      '#' + PILL_ID + '[data-compact="1"]{padding:0 6px;gap:0;opacity:0.72;}',
      '#' + PILL_ID + '[data-compact="1"]:hover{opacity:1;}',
      '#' + PILL_ID + ' .pp-fh-cat{display:none;flex-shrink:0;}',
      '#' + PILL_ID + '[data-compact="1"] .pp-fh-cat{display:block;}',
      '#' + PILL_ID + '[data-compact="1"] .pp-fh-ring,',
      '#' + PILL_ID + '[data-show-miniring="0"] .pp-fh-ring,',
      '#' + PILL_ID + '[data-compact="1"] .pp-fh-txt,',
      '#' + PILL_ID + '[data-compact="1"] .pp-fh-extra,',
      '#' + PILL_ID + '[data-compact="1"] .pp-fh-chev{display:none;}',
      '#' + PILL_ID + ' .pp-fh-ring{flex-shrink:0;overflow:visible;}',
      '#' + PILL_ID + ' .pp-fh-ring-trk{fill:none;stroke:color-mix(in srgb,var(--foreground,#888) 16%,transparent);stroke-width:1.85;}',
      '#' + PILL_ID + ' .pp-fh-ring-prg{',
      '  fill:none;stroke:var(--pp-hud-ring,var(--pp-accent,#6D5BD0));stroke-width:2.05;stroke-linecap:round;',
      '  transform:rotate(-90deg);transform-origin:50% 50%;',
      '  transition:stroke-dashoffset .45s cubic-bezier(.22,1,.36,1),stroke .25s ease;',
      '}',
      '#' + PILL_ID + '[data-warn="1"] .pp-fh-ring-prg{stroke:var(--pp-hud-warn,#C87D28);}',
      '#' + PILL_ID + '[data-warn="1"] .pp-fh-pct{color:var(--pp-hud-warn,#C87D28);font-weight:600;}',
      '#' + PILL_ID + ' .pp-fh-qlow{color:var(--pp-hud-warn,#C87D28);font-weight:600;}',
      '#' + PILL_ID + ' .pp-fh-cd{opacity:0.76;font-size:11px;margin-left:3.5px;}',
      '#' + PILL_ID + ' .pp-fh-compact-chip{',
      '  display:inline-block;margin-left:4px;padding:1.5px 5px;border-radius:4px;',
      '  font-size:10px;font-weight:600;line-height:1.15;',
      '  background:color-mix(in srgb,var(--pp-hud-warn,#C87D28) 16%,transparent);',
      '  color:var(--pp-hud-warn,#C87D28);border:1px solid color-mix(in srgb,var(--pp-hud-warn,#C87D28) 38%,transparent);',
      '}',
      '#' + PILL_ID + ' .pp-fh-compact-chip:hover{background:color-mix(in srgb,var(--pp-hud-warn,#C87D28) 26%,transparent);}',
      '#' + PILL_ID + ' .pp-fh-txt{overflow:hidden;text-overflow:ellipsis;}',
      '#' + PILL_ID + ' .pp-fh-extra{opacity:0.88;}',
      '#' + PILL_ID + ' .pp-fh-mute{display:none;font-size:11px;margin-right:1px;}',
      '#' + PILL_ID + '[data-muted="1"] .pp-fh-mute{display:inline;}',
      '#' + PILL_ID + ' .pp-fh-chev{opacity:0.55;flex-shrink:0;margin-left:1px;}',
      '@media (max-width:680px){#' + PILL_ID + ' .pp-fh-cd{display:none;}}',
      '@media (max-width:510px){#' + PILL_ID + ' .pp-fh-extra{display:none;}}'
    ].join('\n');
    document.head.appendChild(st);
  }

  function resolveHarmonizedHudColors(state) {
    const slug = (state && state.resolvedTheme) || 'dark';
    if (slug === 'forest-light') return { ring: '#1E7E4E', warn: '#B86E1E' };
    if (slug === 'forest-dark')  return { ring: '#52B788', warn: '#E5AE4E' };
    if (slug === 'parchment')    return { ring: '#8A5E34', warn: '#B34E30' };
    const dark = (slug === 'dark');
    return {
      ring: (state && state.accentHex) || (dark ? '#9B87F5' : '#6C58C9'),
      warn: dark ? '#EAB85C' : '#C47620'
    };
  }

  function formatCompactCountdown(isoStr, fallbackLabel) {
    if (isoStr && typeof isoStr === 'string') {
      const targetMs = Date.parse(isoStr);
      if (!Number.isNaN(targetMs)) {
        const diffSec = Math.floor((targetMs - Date.now()) / 1000);
        if (diffSec <= 0) return '即将刷新';
        const days = Math.floor(diffSec / 86400);
        const hrs = Math.floor((diffSec % 86400) / 3600);
        const mins = Math.max(1, Math.floor((diffSec % 3600) / 60));
        if (days > 0) return hrs > 0 ? (days + 'd' + hrs + 'h') : (days + 'd');
        if (hrs > 0) return mins > 0 ? (hrs + 'h' + mins + 'm') : (hrs + 'h');
        return mins + 'm';
      }
    }
    if (fallbackLabel && typeof fallbackLabel === 'string') {
      return fallbackLabel
        .replace('后回满', '')
        .replace('天', 'd')
        .replace('小时', 'h')
        .replace('分钟', 'm')
        .replace('分', 'm');
    }
    return '';
  }

  function escapeHTML(s) {
    return String(s || '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
  }

  function stopMinuteTicker() {
    if (minuteTimer) {
      clearTimeout(minuteTimer);
      minuteTimer = null;
    }
  }

  function syncMinuteTicker(state) {
    const gq = state && state.geminiQuota;
    const hasResetISO = Boolean(gq && (gq.fiveHourResetISO || gq.weeklyResetISO));
    const isVisible = (document.visibilityState !== 'hidden') && (state && state.isHostFrontmost !== false);
    if (!hasResetISO || !isVisible || !document.getElementById(PILL_ID)) {
      stopMinuteTicker();
      return;
    }
    if (minuteTimer) return;
    minuteTimer = setTimeout(function () {
      minuteTimer = null;
      const cur = RT.getState();
      if (!cur || !document.getElementById(PILL_ID)) return;
      renderPill(cur);
      const curQ = cur.geminiQuota;
      if (curQ) {
        const exp5 = curQ.fiveHourResetISO && Date.parse(curQ.fiveHourResetISO) <= Date.now();
        const exp7 = curQ.weeklyResetISO && Date.parse(curQ.weeklyResetISO) <= Date.now();
        const expKey = (exp5 ? curQ.fiveHourResetISO : '') + '|' + (exp7 ? curQ.weeklyResetISO : '');
        if ((exp5 || exp7) && expKey !== lastExpiredSyncKey) {
          lastExpiredSyncKey = expKey;
          RT.emitToNative({ type: 'requestStats', force: false });
        }
      }
    }, 60000);
  }

  function onVisibilityOrFocusChange() {
    const s = RT.getState();
    if (!s || !document.getElementById(PILL_ID)) {
      stopMinuteTicker();
      return;
    }
    if (document.visibilityState === 'hidden') {
      stopMinuteTicker();
    } else {
      renderPill(s);
    }
  }

  function bindPassiveFocusRefresh() {
    if (focusBound) return;
    focusBound = true;
    window.addEventListener('focus', onVisibilityOrFocusChange);
    window.addEventListener('blur', stopMinuteTicker);
    document.addEventListener('visibilitychange', onVisibilityOrFocusChange);
  }

  function unbindPassiveFocusRefresh() {
    stopMinuteTicker();
    if (!focusBound) return;
    focusBound = false;
    window.removeEventListener('focus', onVisibilityOrFocusChange);
    window.removeEventListener('blur', stopMinuteTicker);
    document.removeEventListener('visibilitychange', onVisibilityOrFocusChange);
  }

  function renderPill(state) {
    ensureStyle();
    bindPassiveFocusRefresh();
    const toolbar = RT.findComposerBottomToolbar();
    if (!toolbar) return;

    let pill = document.getElementById(PILL_ID);
    const isFreshPill = !pill;
    if (isFreshPill) {
      // Reset module-level HTML caches whenever React detaches & destroys our pill node without calling dispose().
      lastTxtHTML = '';
      lastExtraHTML = '';
      pill = document.createElement('button');
      pill.type = 'button';
      pill.id = PILL_ID;
      pill.innerHTML = CAT_ICON_SVG
        + '<span class="pp-fh-mute" title="专注/投屏静默中">🔇</span>'
        + MINI_RING_SVG
        + '<span class="pp-fh-txt"></span>'
        + '<span class="pp-fh-extra"></span>'
        + CHEVRON_SVG;
      pill.addEventListener('mouseenter', function () {
        if (typeof RT.setRingSpotlight === 'function') RT.setRingSpotlight(true);
      });
      pill.addEventListener('mouseleave', function () {
        if (typeof RT.setRingSpotlight === 'function') RT.setRingSpotlight(false);
      });
      pill.addEventListener('click', function (e) {
        e.preventDefault();
        e.stopPropagation();
        const rawT = (e.target && e.target.nodeType === 1) ? e.target : null;
        if (rawT && rawT.getAttribute && rawT.getAttribute('data-act') === 'compact') {
          const res = RT.insertCompactToComposer(function (finalRes) {
            if (finalRes === 'executed') {
              rawT.textContent = '已压缩✓';
              RT.dispatchHookMood('happy', '已自动触发 /compact 上下文压缩 ✓');
            } else if (finalRes === 'pill_selected') {
              rawT.textContent = '已选中✓';
              RT.dispatchHookMood('happy', '已选中 /compact 指令，发送即可执行压缩 ✓');
            } else if (finalRes === 'menu_opened') {
              rawT.textContent = '请回车✓';
              RT.dispatchHookMood('happy', '已唤起 /compact 斜杠菜单，点选菜单项或按 Enter（勿按⌘Enter）执行 ✓');
            }
          });
          if (res === 'draft_preserved_copied') {
            rawT.textContent = '已复制✓';
            RT.dispatchHookMood('happy', '输入框已有草稿未覆盖，已复制 /compact ✓');
          } else if (res === 'copied') {
            rawT.textContent = '已复制✓';
            RT.dispatchHookMood('happy', '已复制 /compact 到剪贴板 ✓');
          } else {
            rawT.textContent = '唤起中…';
          }
          return;
        }
        RT.toggleSettingsPopover(pill);
      });
    }

    if (pill.parentElement !== toolbar) {
      let rightAnchor = toolbar.querySelector('[data-testid="permissions-selector-trigger"]');
      while (rightAnchor && rightAnchor.parentElement && rightAnchor.parentElement !== toolbar) {
        rightAnchor = rightAnchor.parentElement;
      }
      if (!rightAnchor) rightAnchor = toolbar.lastElementChild;
      if (rightAnchor && rightAnchor.parentElement === toolbar) {
        toolbar.insertBefore(pill, rightAnchor);
      } else {
        toolbar.appendChild(pill);
      }
    }

    const gq = state.geminiQuota || null;
    const hasOfficialQuota = Boolean(gq && typeof gq.fiveHourRemainingPct === 'number');

    const cols = resolveHarmonizedHudColors(state);
    pill.style.setProperty('--pp-hud-ring', cols.ring);
    pill.style.setProperty('--pp-hud-warn', cols.warn);
    pill.setAttribute('data-show-miniring', '1');
    pill.setAttribute('data-compact', state.showFooterHUD ? '0' : '1');
    pill.setAttribute('data-muted', state.isZenMuted ? '1' : '0');
    pill.setAttribute('data-open', RT.isSettingsPopoverOpen() ? '1' : '0');

    const m = state.metrics;
    const ringPrg = pill.querySelector('.pp-fh-ring-prg');
    const txtEl = pill.querySelector('.pp-fh-txt');
    const extraEl = pill.querySelector('.pp-fh-extra');

    const pct = m ? Math.max(0, Math.min(100, Number(m.pct) || 0)) : 0;
    const official5hPct = hasOfficialQuota ? gq.fiveHourRemainingPct : null;
    const official7dPct = (gq && typeof gq.weeklyRemainingPct === 'number') ? gq.weeklyRemainingPct : null;

    const warn = pct >= 80 || (official5hPct !== null && official5hPct <= 15);
    pill.setAttribute('data-warn', warn ? '1' : '0');

    if (ringPrg) {
      const visPct = pct <= 0 ? 4 : Math.max(5, pct);
      ringPrg.setAttribute('stroke-dashoffset', (100 - visPct).toFixed(1));
    }

    if (txtEl) {
      const compactChip = pct >= 80
        ? '<span class="pp-fh-compact-chip" data-act="compact" title="一键向输入框填入 /compact 释放上下文">压缩</span>'
        : '';
      const nextTxt = 'ctx <span class="pp-fh-pct">' + pct + '%</span>' + compactChip;
      if (isFreshPill || nextTxt !== lastTxtHTML || !txtEl.innerHTML) {
        txtEl.innerHTML = nextTxt;
        lastTxtHTML = nextTxt;
      }
    }

    if (extraEl) {
      const parts = [];
      if (official5hPct !== null) {
        const cd5 = formatCompactCountdown(gq.fiveHourResetISO, gq.fiveHourResetLabel);
        const cd5Span = cd5 ? ('<span class="pp-fh-cd">' + escapeHTML(cd5) + '</span>') : '';
        const q5Cls = official5hPct <= 20 ? ' class="pp-fh-qlow"' : '';
        parts.push('<span' + q5Cls + '>5h ' + official5hPct + '%</span>' + cd5Span);
      }

      if (official7dPct !== null) {
        const cd7 = formatCompactCountdown(gq.weeklyResetISO, gq.weeklyResetLabel);
        const cd7Span = cd7 ? ('<span class="pp-fh-cd">' + escapeHTML(cd7) + '</span>') : '';
        const q7Cls = official7dPct <= 20 ? ' class="pp-fh-qlow"' : '';
        parts.push('<span' + q7Cls + '>7d ' + official7dPct + '%</span>' + cd7Span);
      }

      const nextExtra = parts.length ? ('· ' + parts.join(' · ')) : '';
      if (isFreshPill || nextExtra !== lastExtraHTML || (nextExtra && !extraEl.innerHTML)) {
        extraEl.innerHTML = nextExtra;
        lastExtraHTML = nextExtra;
      }
    }

    const tooltipLines = [
      '点击打开 PrismPet 设置面板 (快捷键 ⌥⇧P)'
    ];
    if (m) {
      tooltipLines.push('当前会话上下文 (ctx)：' + m.usedLabel + ' / 512.0K (' + pct + '%) · KV 缓存命中 ' + m.cacheLabel);
    }
    if (hasOfficialQuota) {
      const cd5 = formatCompactCountdown(gq.fiveHourResetISO, gq.fiveHourResetLabel);
      tooltipLines.push('Gemini 5 小时余量：' + gq.fiveHourRemainingPct + '%' + (cd5 ? ('（距刷新 ' + cd5 + '）') : ''));
      if (official7dPct !== null) {
        const cd7 = formatCompactCountdown(gq.weeklyResetISO, gq.weeklyResetLabel);
        tooltipLines.push('Gemini 7 天周余量：' + official7dPct + '%' + (cd7 ? ('（距刷新 ' + cd7 + '）') : ''));
      }
    }
    pill.title = tooltipLines.join('\n');
    syncMinuteTicker(state);
  }

  RT.register({
    id: 'footerHUD',
    shouldEnable: function (s) {
      return Boolean(s && (!s.hostKind || s.hostKind === 'antigravity'));
    },
    mount: renderPill,
    update: renderPill,
    onRemountCheck: function (s) {
      const pill = document.getElementById(PILL_ID);
      const toolbar = RT.findComposerBottomToolbar();
      if (!pill || (toolbar && pill.parentElement !== toolbar)) renderPill(s);
    },
    dispose: function () {
      unbindPassiveFocusRefresh();
      lastTxtHTML = '';
      lastExtraHTML = '';
      if (typeof RT.setRingSpotlight === 'function') RT.setRingSpotlight(false);
      const pill = document.getElementById(PILL_ID);
      if (pill) pill.remove();
      const st = document.getElementById(STYLE_ID);
      if (st) st.remove();
    }
  });
})();
