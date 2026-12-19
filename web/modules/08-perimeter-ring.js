/*
 * 08-perimeter-ring.js — Luminous Dual-Stop Gradient Perimeter Ring & Comet Jewel Endpoint (v6.1)
 * - Decouples conversation context progress (0% -> 100% of 512K) from pet positioning!
 * - Mounted just outside `.surface-composer-card` (`padPx = 2`, `z-index: 25`) so the card's
 *   opaque background & border NEVER obscure the ring!
 * - Features:
 *     1) Clear 360-degree recessed groove track + vibrant 2.7px 2-stop SVG gradient stroke
 *     2) Crisp `0 fps` glowing Comet Jewel Dot (`<circle>`) positioned analytically right at the
 *        exact leading tip of the progress bar so progress is unmistakable in 0.1s!
 *     3) Hovering Footer HUD (`setRingSpotlight(true)`) illuminates the ring & 80% threshold badge!
 * - Automatically unmounts when `squadFormation === 'classicPlayhead'` (zero duplicate progress bars!).
 */
(function () {
  'use strict';
  const RT = window.__PrismPetRuntime;
  if (!RT) return;

  const STYLE_ID = 'pp-perimeter-ring-style';
  const WRAP_ID = 'pp-perimeter-ring-wrap';
  // Clear outer halo (`OUTER_PAD = 2`, `z-index: 31`): sits 1px outside `.surface-composer-card`
  // and above `#pp-music-visualizer-wrap` (z-index: 29) so neither the card border nor the Grand Piano
  // chassis can ever occlude the 0%–43% top edge or Comet Jewel Dot!
  const OUTER_PAD = 2;

  let resizeObs = null;
  let observedCard = null;
  let stickyPct = null;
  let cometInitialized = false;
  let lastGeom = { x: 0.5, y: 0.5, w: 600, h: 96, r: 16 };

  function ensureStyle() {
    if (document.getElementById(STYLE_ID)) return;
    const st = document.createElement('style');
    st.id = STYLE_ID;
    st.textContent = [
      '#' + WRAP_ID + '{',
      '  position:absolute;pointer-events:none;z-index:31;overflow:visible;user-select:none;',
      '}',
      '#' + WRAP_ID + ' .pp-pr-svg{',
      '  display:block;width:100%;height:100%;overflow:visible;',
      '}',
      '#' + WRAP_ID + ' .pp-pr-track{',
      '  fill:none;stroke:var(--pp-ring-track,color-mix(in srgb,var(--foreground,#888) 14%,transparent));stroke-width:1.8;',
      '  transition:stroke .22s ease,stroke-width .22s ease;',
      '}',
      '#' + WRAP_ID + '[data-spotlight="1"] .pp-pr-track{',
      '  stroke:color-mix(in srgb,var(--foreground,#888) 26%,transparent);stroke-width:2.3;',
      '}',
      '#' + WRAP_ID + ' .pp-pr-tick80{',
      '  fill:none;stroke:var(--pp-tick80-color,rgba(196,120,36,0.68));stroke-width:2.6;stroke-linecap:round;',
      '  transition:stroke-width .2s ease,opacity .2s ease;',
      '}',
      '#' + WRAP_ID + '[data-spotlight="1"] .pp-pr-tick80{',
      '  stroke:var(--pp-tick80-color,#C47824);stroke-width:4.0;',
      '}',
      '#' + WRAP_ID + ' .pp-pr-prog{',
      '  fill:none;stroke:url(#pp-pr-grad);stroke-width:2.45;stroke-linecap:round;',
      '  filter:drop-shadow(0 0 2.5px var(--pp-ring-glow,rgba(59,122,87,0.28)));',
      '  transition:stroke-dashoffset .72s cubic-bezier(.22,1,.36,1),stroke-width .22s ease,filter .25s ease;',
      '}',
      '#' + WRAP_ID + '[data-warn="1"] .pp-pr-prog{',
      '  stroke-width:2.75;',
      '  filter:drop-shadow(0 0 5px rgba(217,119,6,0.44));',
      '}',
      '#' + WRAP_ID + '[data-spotlight="1"] .pp-pr-prog{',
      '  stroke-width:3.2;',
      '  filter:drop-shadow(0 0 7px var(--pp-ring-glow,rgba(124,58,237,0.56)));',
      '}',
      '#' + WRAP_ID + ' .pp-pr-comet-halo{',
      '  fill:var(--pp-comet-color,#8B5CF6);opacity:0;',
      '  transition:cx .72s cubic-bezier(.22,1,.36,1),cy .72s cubic-bezier(.22,1,.36,1),r .22s ease,opacity .22s ease;',
      '}',
      '#' + WRAP_ID + '[data-spotlight="1"] .pp-pr-comet-halo{opacity:0.46;}',
      '#' + WRAP_ID + ' .pp-pr-comet{',
      '  fill:var(--pp-comet-color,#8B5CF6);',
      '  transition:cx .72s cubic-bezier(.22,1,.36,1),cy .72s cubic-bezier(.22,1,.36,1),r .22s ease;',
      '}',
      '#' + WRAP_ID + ' .pp-pr-comet-core{',
      '  fill:#FFFFFF;',
      '  transition:cx .72s cubic-bezier(.22,1,.36,1),cy .72s cubic-bezier(.22,1,.36,1);',
      '}',
      '#' + WRAP_ID + ' .pp-pr-spotbadge{',
      '  position:absolute;right:14px;bottom:40px;padding:3px 9.5px;border-radius:999px;',
      '  font-size:10.5px;font-weight:600;font-variant-numeric:tabular-nums;white-space:nowrap;',
      '  background:var(--pp-s4,var(--popover,var(--card,#222)));color:var(--popover-foreground,var(--foreground,#FFF));',
      '  border:1px solid var(--pp-comet-color,#8B5CF6);box-shadow:var(--pp-shadow-float,0 4px 14px -3px rgba(0,0,0,0.30));',
      '  opacity:0;transform:translateY(3px);transition:opacity .18s ease,transform .18s ease;',
      '}',
      '#' + WRAP_ID + '[data-spotlight="1"] .pp-pr-spotbadge{opacity:1;transform:translateY(0);}'
    ].join('\n');
    document.head.appendChild(st);
  }

  /// Theme-Harmonized Artisan Palette: matches paper, moss forest, alabaster, & obsidian themes organically!
  function resolveGradientStops(state, rawPct) {
    const slug = (state && state.resolvedTheme) || 'dark';
    const tone = (state && state.accentTone) || 'iris';
    const warn = rawPct >= 80;

    if (slug === 'forest-light') {
      if (warn) {
        return {
          c1: '#B86E1E', c2: '#E09A3E', comet: '#C07320',
          glow: 'rgba(184,110,30,0.38)', track: 'rgba(22,72,44,0.19)', tick: 'rgba(184,110,30,0.84)'
        };
      }
      return {
        c1: '#1E7E4E', c2: '#38B277', comet: '#187948',
        glow: 'rgba(30,126,78,0.34)', track: 'rgba(22,72,44,0.19)', tick: 'rgba(184,110,30,0.74)'
      };
    }

    if (slug === 'forest-dark') {
      if (warn) {
        return {
          c1: '#D49434', c2: '#ECC06B', comet: '#E5AE4E',
          glow: 'rgba(229,174,78,0.38)', track: 'rgba(190,232,206,0.13)', tick: 'rgba(229,174,78,0.78)'
        };
      }
      return {
        c1: '#3D8B66', c2: '#74C69D', comet: '#64BE92',
        glow: 'rgba(82,196,140,0.34)', track: 'rgba(190,232,206,0.13)', tick: 'rgba(229,174,78,0.72)'
      };
    }

    if (slug === 'parchment') {
      if (warn) {
        return {
          c1: '#B34E30', c2: '#D16B4A', comet: '#BA5334',
          glow: 'rgba(179,78,48,0.32)', track: 'rgba(78,56,30,0.15)', tick: 'rgba(179,78,48,0.75)'
        };
      }
      return {
        c1: '#8A5E34', c2: '#C28E58', comet: '#98693C',
        glow: 'rgba(138,94,52,0.28)', track: 'rgba(78,56,30,0.15)', tick: 'rgba(179,78,48,0.68)'
      };
    }

    if (slug === 'light') {
      if (warn) {
        return {
          c1: '#C2741E', c2: '#DE9642', comet: '#C87922',
          glow: 'rgba(194,116,30,0.32)', track: 'rgba(42,32,20,0.12)', tick: 'rgba(194,116,30,0.75)'
        };
      }
      if (tone === 'emerald') return { c1: '#3D825D', c2: '#69A885', comet: '#3D825D', glow: 'rgba(61,130,93,0.28)', track: 'rgba(42,32,20,0.12)', tick: 'rgba(194,116,30,0.68)' };
      if (tone === 'amber')   return { c1: '#B8701E', c2: '#DA9644', comet: '#C07622', glow: 'rgba(184,112,30,0.28)', track: 'rgba(42,32,20,0.12)', tick: 'rgba(184,84,30,0.68)' };
      if (tone === 'cobalt')  return { c1: '#3969B8', c2: '#6894DC', comet: '#3F72C4', glow: 'rgba(57,105,184,0.28)', track: 'rgba(42,32,20,0.12)', tick: 'rgba(194,116,30,0.68)' };
      return { c1: '#6C58C9', c2: '#9683EC', comet: '#7560D4', glow: 'rgba(108,88,201,0.28)', track: 'rgba(42,32,20,0.12)', tick: 'rgba(194,116,30,0.68)' };
    }

    // `dark` (Warm Charcoal Obsidian)
    if (warn) {
      return {
        c1: '#D69532', c2: '#ECB962', comet: '#E3AA4B',
        glow: 'rgba(227,170,75,0.38)', track: 'rgba(245,238,225,0.12)', tick: 'rgba(227,170,75,0.78)'
      };
    }
    if (tone === 'emerald') return { c1: '#46A475', c2: '#75C99E', comet: '#5EBA8C', glow: 'rgba(70,164,117,0.34)', track: 'rgba(245,238,225,0.12)', tick: 'rgba(227,170,75,0.70)' };
    if (tone === 'amber')   return { c1: '#D49A3A', c2: '#EEC06B', comet: '#E3AD4E', glow: 'rgba(212,154,58,0.34)', track: 'rgba(245,238,225,0.12)', tick: 'rgba(227,130,65,0.70)' };
    if (tone === 'cobalt')  return { c1: '#5282D4', c2: '#82ACF2', comet: '#6B99E6', glow: 'rgba(82,130,212,0.34)', track: 'rgba(245,238,225,0.12)', tick: 'rgba(227,170,75,0.70)' };
    return { c1: '#8972E6', c2: '#B5A2F8', comet: '#9E88F0', glow: 'rgba(137,114,230,0.34)', track: 'rgba(245,238,225,0.12)', tick: 'rgba(227,170,75,0.70)' };
  }

  /// Analytic clockwise point on SVG `<rect x y width height rx ry>` starting at `(x + r, y)`.
  function pointOnRoundedRect(g, pct) {
    const x = g.x, y = g.y, w = g.w, h = g.h;
    const r = Math.max(0, Math.min(g.r, w / 2, h / 2));
    const topLen = Math.max(0, w - 2 * r);
    const sideLen = Math.max(0, h - 2 * r);
    const arcLen = 0.5 * Math.PI * r;
    const total = 2 * topLen + 2 * sideLen + 4 * arcLen;
    if (total <= 1) return { x: x, y: y };

    let d = Math.max(0, Math.min(1, pct / 100)) * total;

    // 1. Top straight edge: (x+r, y) -> (x+w-r, y)
    if (d <= topLen) return { x: x + r + d, y: y };
    d -= topLen;
    // 2. Top-Right corner arc: -PI/2 -> 0 around (x+w-r, y+r)
    if (d <= arcLen) {
      const a = -0.5 * Math.PI + (d / Math.max(0.001, arcLen)) * 0.5 * Math.PI;
      return { x: x + w - r + r * Math.cos(a), y: y + r + r * Math.sin(a) };
    }
    d -= arcLen;
    // 3. Right straight edge: (x+w, y+r) -> (x+w, y+h-r)
    if (d <= sideLen) return { x: x + w, y: y + r + d };
    d -= sideLen;
    // 4. Bottom-Right corner arc: 0 -> PI/2 around (x+w-r, y+h-r)
    if (d <= arcLen) {
      const a = (d / Math.max(0.001, arcLen)) * 0.5 * Math.PI;
      return { x: x + w - r + r * Math.cos(a), y: y + h - r + r * Math.sin(a) };
    }
    d -= arcLen;
    // 5. Bottom straight edge: (x+w-r, y+h) -> (x+r, y+h)
    if (d <= topLen) return { x: x + w - r - d, y: y + h };
    d -= topLen;
    // 6. Bottom-Left corner arc: PI/2 -> PI around (x+r, y+h-r)
    if (d <= arcLen) {
      const a = 0.5 * Math.PI + (d / Math.max(0.001, arcLen)) * 0.5 * Math.PI;
      return { x: x + r + r * Math.cos(a), y: y + h - r + r * Math.sin(a) };
    }
    d -= arcLen;
    // 7. Left straight edge: (x, y+h-r) -> (x, y+r)
    if (d <= sideLen) return { x: x, y: y + h - r - d };
    d -= sideLen;
    // 8. Top-Left corner arc: PI -> 3*PI/2 around (x+r, y+r)
    const a = Math.PI + Math.min(1, d / Math.max(0.001, arcLen)) * 0.5 * Math.PI;
    return { x: x + r + r * Math.cos(a), y: y + r + r * Math.sin(a) };
  }

  function syncCometPosition(wrap, visPct) {
    const halo = wrap.querySelector('.pp-pr-comet-halo');
    const dot = wrap.querySelector('.pp-pr-comet');
    const core = wrap.querySelector('.pp-pr-comet-core');
    if (!dot || !halo || !core) return;
    if (visPct <= 0.1) {
      halo.setAttribute('opacity', '0');
      dot.setAttribute('opacity', '0');
      core.setAttribute('opacity', '0');
      return;
    }
    const pt = pointOnRoundedRect(lastGeom, visPct);
    const cx = pt.x.toFixed(2);
    const cy = pt.y.toFixed(2);
    if (!cometInitialized) {
      cometInitialized = true;
      halo.style.transition = 'none';
      dot.style.transition = 'none';
      core.style.transition = 'none';
      if (typeof requestAnimationFrame === 'function') {
        requestAnimationFrame(function () {
          halo.style.transition = '';
          dot.style.transition = '';
          core.style.transition = '';
        });
      }
    }
    halo.removeAttribute('opacity');
    dot.setAttribute('opacity', '1');
    core.setAttribute('opacity', '1');
    halo.setAttribute('cx', cx); halo.setAttribute('cy', cy);
    dot.setAttribute('cx', cx); dot.setAttribute('cy', cy);
    core.setAttribute('cx', cx); core.setAttribute('cy', cy);
  }

  function syncGeometry(wrap, card) {
    if (!wrap || !card) return;
    RT.anchorOverlayToComposer(wrap, true, true, OUTER_PAD);
    const w = Math.max(40, (card.offsetWidth || 600) + OUTER_PAD * 2);
    const h = Math.max(36, (card.offsetHeight || 96) + OUTER_PAD * 2);
    let r = 16;
    if (typeof window.getComputedStyle === 'function') {
      const parsed = parseFloat(window.getComputedStyle(card).borderTopLeftRadius);
      if (!Number.isNaN(parsed) && parsed >= 0) r = parsed;
    }
    const inset = 1.0;
    const rw = Math.max(10, w - inset * 2);
    const rh = Math.max(10, h - inset * 2);
    const rr = Math.min(r + OUTER_PAD - inset, rh / 2);
    lastGeom = { x: inset, y: inset, w: rw, h: rh, r: rr };

    const rects = wrap.querySelectorAll('rect');
    for (let i = 0; i < rects.length; i++) {
      rects[i].setAttribute('x', String(inset));
      rects[i].setAttribute('y', String(inset));
      rects[i].setAttribute('width', String(rw));
      rects[i].setAttribute('height', String(rh));
      rects[i].setAttribute('rx', String(rr));
      rects[i].setAttribute('ry', String(rr));
    }
    if (stickyPct !== null) {
      syncCometPosition(wrap, stickyPct <= 0 ? 0 : Math.max(1.5, stickyPct));
    }
  }

  function bindResize(card) {
    if (observedCard === card && resizeObs) return;
    if (resizeObs) resizeObs.disconnect();
    observedCard = card;
    if (typeof ResizeObserver === 'function') {
      resizeObs = new ResizeObserver(function () {
        const wrap = document.getElementById(WRAP_ID);
        if (wrap && observedCard) syncGeometry(wrap, observedCard);
      });
      resizeObs.observe(card);
    }
  }

  function renderRing(state) {
    ensureStyle();
    const card = RT.findComposerCard();
    if (!card || !card.parentElement) return;

    let wrap = document.getElementById(WRAP_ID);
    if (!wrap) {
      wrap = document.createElement('div');
      wrap.id = WRAP_ID;
      wrap.innerHTML = [
        '<svg class="pp-pr-svg" xmlns="http://www.w3.org/2000/svg" aria-hidden="true">',
        '  <defs>',
        '    <linearGradient id="pp-pr-grad" x1="0%" y1="0%" x2="100%" y2="100%">',
        '      <stop class="pp-pr-stop1" offset="0%" stop-color="#8B5CF6" />',
        '      <stop class="pp-pr-stop2" offset="100%" stop-color="#EC4899" />',
        '    </linearGradient>',
        '  </defs>',
        '  <rect class="pp-pr-track" pathLength="100" />',
        '  <rect class="pp-pr-tick80" pathLength="100" stroke-dasharray="0.7 99.3" stroke-dashoffset="-79.65" />',
        '  <rect class="pp-pr-prog" pathLength="100" stroke-dasharray="100" stroke-dashoffset="100" />',
        '  <circle class="pp-pr-comet-halo" cx="18" cy="1.0" r="6.4" />',
        '  <circle class="pp-pr-comet" cx="18" cy="1.0" r="3.25" />',
        '  <circle class="pp-pr-comet-core" cx="18" cy="1.0" r="1.35" />',
        '</svg>',
        '<div class="pp-pr-spotbadge"></div>'
      ].join('');
    }

    const rawPct = (state.metrics && typeof state.metrics.pct === 'number')
      ? Math.max(0, Math.min(100, Number(state.metrics.pct)))
      : (stickyPct !== null ? stickyPct : 0);
    stickyPct = rawPct;

    syncGeometry(wrap, card);
    observedCard = card;

    const warn = rawPct >= 80;
    const stops = resolveGradientStops(state, rawPct);

    const s1 = wrap.querySelector('.pp-pr-stop1');
    const s2 = wrap.querySelector('.pp-pr-stop2');
    if (s1) s1.setAttribute('stop-color', stops.c1);
    if (s2) s2.setAttribute('stop-color', stops.c2);

    const eq = (!state.isZenMuted && state.equippedAccessory) ? state.equippedAccessory : 'none';
    let ringGlow = stops.glow;
    if (!warn) {
      if (eq === 'crown') ringGlow = 'rgba(245,158,11,0.62)';
      else if (eq === 'moon') ringGlow = 'rgba(251,191,36,0.52)';
      else if (eq === 'bloom') ringGlow = 'rgba(244,114,182,0.44)';
      else if (eq === 'note') ringGlow = 'rgba(139,92,246,0.40)';
    }
    wrap.style.setProperty('--pp-ring-glow', ringGlow);
    wrap.style.setProperty('--pp-comet-color', stops.comet);
    wrap.style.setProperty('--pp-ring-track', stops.track);
    wrap.style.setProperty('--pp-tick80-color', stops.tick);
    wrap.setAttribute('data-warn', warn ? '1' : '0');
    wrap.setAttribute('data-pct', String(Math.round(rawPct)));

    const visPct = rawPct <= 0 ? 0 : Math.max(1.5, rawPct);
    const offset = Math.max(0, Math.min(100, 100 - visPct));
    const prog = wrap.querySelector('.pp-pr-prog');
    if (prog) {
      prog.setAttribute('stroke-dashoffset', offset.toFixed(2));
    }
    syncCometPosition(wrap, visPct);

    const badge = wrap.querySelector('.pp-pr-spotbadge');
    if (badge) {
      const used = (state.metrics && state.metrics.usedLabel) ? state.metrics.usedLabel : '0';
      badge.textContent = '✦ 环形进度 ' + Math.round(rawPct) + '% (' + used + ' / 512K) · 橙点为 80% 警戒线';
    }
  }

  RT.register({
    id: 'perimeterRing',
    shouldEnable: function (s) {
      if (!s || s.showPerimeterRing === false) return false;
      if (s.squadFormation !== 'classicPlayhead') return true;
      // When Habitat C (`classicPlayhead`) is paired with Piano/Soundwave, `.pp-track` yields to the keyboard,
      // so keep the Perimeter Ring active so progress remains clearly visible without conflict!
      return Boolean(s.musicVisualizer && s.musicVisualizer !== 'off' && !s.isZenMuted);
    },
    mount: renderRing,
    update: renderRing,
    onCardResize: function (card) {
      const wrap = document.getElementById(WRAP_ID);
      if (wrap && card) {
        observedCard = card;
        syncGeometry(wrap, card);
      }
    },
    onSpotlightChange: function (active) {
      const wrap = document.getElementById(WRAP_ID);
      if (wrap) wrap.setAttribute('data-spotlight', active ? '1' : '0');
    },
    onRemountCheck: function (s) {
      const wrap = document.getElementById(WRAP_ID);
      const card = RT.findComposerCard();
      if (!card) {
        if (wrap) wrap.style.display = 'none';
        return;
      }
      if (wrap && wrap.style.display === 'none') wrap.style.display = '';
      if (!wrap || card !== observedCard) {
        renderRing(s);
      } else {
        syncGeometry(wrap, card);
      }
    },
    dispose: function () {
      observedCard = null;
      stickyPct = null;
      cometInitialized = false;
      const wrap = document.getElementById(WRAP_ID);
      if (wrap) wrap.remove();
      const st = document.getElementById(STYLE_ID);
      if (st) st.remove();
    }
  });
})();
