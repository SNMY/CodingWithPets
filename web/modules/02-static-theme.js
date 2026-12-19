/*
 * 02-static-theme.js — Multi-Palette Pure Static CSS Theme Module
 * Palettes: Warm Charcoal (dark), Warm Alabaster (light), Vintage Parchment (parchment),
 *           Deep Forest Moss (forest-dark), Morning Matcha (forest-light).
 * - Synchronizes host `.dark` class & `color-scheme` so native Tailwind floating controls
 *   (such as reply Quote / Copy pills) NEVER suffer white-on-white contrast!
 * - Dirty-checks incoming theme state so background metric/quota syncs cause 0 DOM style recalc!
 * - Restores host's exact original `.dark` & inline `colorScheme` state on dispose().
 */
(function () {
  'use strict';
  const RT = window.__PrismPetRuntime;
  if (!RT) return;

  const STYLE_ID = 'prism-pet-lite-theme';
  let capturedHostDark = null;
  let capturedBodyDark = null;
  let capturedRootScheme = null;
  let capturedBodyScheme = null;
  let lastThemeSig = '';
  let lastAppliedCSS = '';

  function isDarkSlug(slug) {
    return slug === 'dark' || slug === 'forest-dark';
  }

  function applyTheme(state) {
    const root = document.documentElement;
    if (capturedHostDark === null) {
      capturedHostDark = root.classList.contains('dark');
      capturedRootScheme = root.style.colorScheme || '';
    }
    if (document.body && capturedBodyDark === null) {
      capturedBodyDark = document.body.classList.contains('dark');
      capturedBodyScheme = document.body.style.colorScheme || '';
    }

    let el = document.getElementById(STYLE_ID);
    const isFreshStyle = !el;
    if (!el) {
      el = document.createElement('style');
      el.id = STYLE_ID;
      document.head.appendChild(el);
    }
    if (state.css && (isFreshStyle || state.css !== lastAppliedCSS)) {
      el.textContent = state.css;
      lastAppliedCSS = state.css;
    }

    const slug = state.resolvedTheme || 'dark';
    const accent = state.accentTone || 'iris';
    const cards = state.deepThemeCards !== false ? '1' : '0';
    const sig = slug + '|' + accent + '|' + cards;
    if (!isFreshStyle && sig === lastThemeSig) {
      return;
    }
    lastThemeSig = sig;

    const dark = isDarkSlug(slug);
    root.setAttribute('data-prism-pet-theme', slug);
    root.setAttribute('data-prism-pet-scheme', dark ? 'dark' : 'light');
    root.setAttribute('data-prism-pet-accent', accent);
    root.setAttribute('data-prism-pet-cards', cards);

    // Coordinate native Tailwind `.dark` variant on html & body so floating Quote/Popover controls match scheme!
    root.classList.toggle('dark', dark);
    root.style.colorScheme = dark ? 'dark' : 'light';
    if (document.body) {
      document.body.classList.toggle('dark', dark);
      document.body.style.colorScheme = dark ? 'dark' : 'light';
    }
  }

  RT.register({
    id: 'staticTheme',
    shouldEnable: function (s) {
      return Boolean(s && (!s.hostKind || s.hostKind === 'antigravity') && s.resolvedTheme && s.resolvedTheme !== 'off');
    },
    mount: applyTheme,
    update: applyTheme,
    dispose: function () {
      const el = document.getElementById(STYLE_ID);
      if (el) el.remove();
      lastThemeSig = '';
      lastAppliedCSS = '';
      const root = document.documentElement;
      root.removeAttribute('data-prism-pet-theme');
      root.removeAttribute('data-prism-pet-scheme');
      root.removeAttribute('data-prism-pet-accent');
      root.removeAttribute('data-prism-pet-cards');
      root.style.colorScheme = capturedRootScheme !== null ? capturedRootScheme : '';
      capturedRootScheme = null;
      if (capturedHostDark !== null) {
        root.classList.toggle('dark', capturedHostDark);
        capturedHostDark = null;
      }
      if (document.body) {
        document.body.style.colorScheme = capturedBodyScheme !== null ? capturedBodyScheme : '';
        capturedBodyScheme = null;
        if (capturedBodyDark !== null) {
          document.body.classList.toggle('dark', capturedBodyDark);
          capturedBodyDark = null;
        }
      }
    }
  });
})();
