/*
 * 04-playhead-pet.js — Collision-Free Multi-Pet Living Theater, Physical Social Scenes & 3-Tier Crowns (v6.3)
 * - Zero Piano Overlap: Automatically lifts top-rim pets onto the top surface of the 20px 3D piano keys (`top: -17px`)
 *   when piano visualizer is active (`top: -5px` for soundwave), so pets truly step ON the keys!
 * - Zero Pet-on-Pet Overlap in Habitat C (`classicPlayhead`) & All Modes:
 *   Uses real sprite pixel width + adaptive crowd scaling + 1D collision-free relaxation solver.
 * - Conflict-Free Decoupled State Machine (v6.3):
 *   * `>=80%` context never forces companions or Main Pet into permanent sleep or click lockout!
 *   * Typing uses Priority-0 spatial gaze without interrupting open dialogue bubbles or social scenes.
 *   * Active Priority >= 2 social scenes & Squad Huddle lock choreography against background metric syncs.
 */
(function () {
  'use strict';
  const RT = window.__PrismPetRuntime;
  if (!RT) return;

  const STYLE_ID = 'pp-playhead-style';
  const STAGE_ID = 'pp-playhead-stage';
  const DIRECTOR_BUBBLE_ID = 'pp-director-bubble';

  let lastPct = null;
  let lastCascadeCid = '';
  let facingLeft = false;
  let cardResizeObs = null;
  let observedCard = null;

  // Dynamic squad state (indices 0 .. N-1)
  let actorPoses = [];
  let customXPctBySpecies = {};
  let tempPositionOverrides = {}; // actorIdx -> { xPct, flip, transiting }
  let lastSquadSignature = '';
  let lastFormationMode = '';
  let lastVisSignature = '';

  // Single-Owner Priority FSM: 3 = user click / dblclick huddle / drag, 2 = social scene, 1 = AI hook / playhead step, 0 = rest
  let fsmPriority = 0;
  let fsmTimers = [];

  // Unified Bubble Director timers & live speaker anchor tracking
  let directorTimer = null;
  let directorLine2Timer = null;
  let activeDirectorSpeakers = null;

  // Foreground-only Lazy Social Theater
  let socialTimer = null;
  let visListenerBound = false;
  let sceneCounter = 0;
  let hasPlayedInitialGreeting = false;

  // Active pointer drag & click/dblclick coordination
  let dragCtx = null;
  let activeDragCleanup = null;
  let suppressClickUntil = 0;
  let lastUserTypingAt = 0;
  let lastObservedCardW = 0;
  let lastObservedCardH = 0;
  let lastStageRenderSig = '';
  let nurtureTimer = null;
  let lastCelebratedTierIdx = -1;
  let lastCelebratedDayKey = '';

  // 3-Tier Resolution-Matched Head Crown SVGs (`pixel16` 8x6, `pixel32` 16x12, `hd` 64x46).
  // Side companion props (`clover`, `ribbon`, `note`, `bloom`, `crown`, `moon`) use illustrated PNGs in HD
  // and `buildPixelPropSVG()` in `pixel16`/`pixel32`.
  const ACCESSORY_ART_16 = {
    crown: '<path fill="#451A03" d="M0 1h2v1h1V0h2v2h1V1h2v5H0z"/><path fill="#FBBF24" d="M1 2h1v1h1V1h2v2h1V2h1v3H1z"/><rect x="3" y="3" width="2" height="1" fill="#EF4444"/>'
  };

  const ACCESSORY_ART_32 = {
    crown: '<path fill="#451A03" d="M1 3h2v2h2V3h2V1h2v2h2v2h2V3h2v7H1z"/><path fill="#FBBF24" d="M2 4h1v2h3V4h1V2h2v2h1v2h3V4h1v4H2z"/><path fill="#FEF08A" d="M2 4h1v1H2zm5-2h1v2H7zm6 2h1v1h-1z"/><path fill="#F59E0B" d="M2 8h12v1H2z"/><rect x="7" y="5" width="2" height="2" fill="#EF4444"/><rect x="3" y="6" width="1" height="1" fill="#38BDF8"/><rect x="12" y="6" width="1" height="1" fill="#38BDF8"/>'
  };

  // Active-pose HD crown anchors (20 species x 4 upright poses; `sleep` & `dragged` fade crown out cleanly!).
  // Tuple: `[x, y, s, d]` — `x/y`: crown center (%), `s`: relative head scale, `d`: native PNG facing (`1` right, `-1` left).
  const HEAD_ANCHOR_HD = {
    aquaturtle: { idle:[58,10,1.00,1], walk:[60,10,0.98,1], working:[52,23,0.85,1], reading:[58,10,1.00,1] },
    dragon:     { idle:[58,16,0.96,1], walk:[65,22,0.90,1], working:[51,20,0.88,1], reading:[57,16,0.96,1] },
    emberdino:  { idle:[44,9,0.96,-1], walk:[60,10,0.94,1], working:[50,24,0.88,-1], reading:[44,9,0.98,-1] },
    goat:       { idle:[50,8,1.02,1],  walk:[64,12,0.96,1], working:[46,10,0.96,1], reading:[50,9,1.02,1] },
    horse:      { idle:[60,8,0.94,1],  walk:[68,11,0.88,1], working:[46,15,0.90,1], reading:[56,8,0.94,1] },
    leafdino:   { idle:[69,22,0.96,1], walk:[71,23,0.96,1], working:[58,23,0.90,1], reading:[40,12,0.98,-1] },
    mochi:      { idle:[61,14,1.00,1], walk:[68,26,0.86,1], working:[50,18,0.92,1], reading:[42,13,0.98,-1] },
    monkey:     { idle:[58,9,1.00,1],  walk:[65,9,0.98,1],  working:[49,16,0.92,1], reading:[54,9,1.00,1] },
    nyx:        { idle:[40,15,0.98,-1],walk:[62,17,0.92,1], working:[52,18,0.90,-1],reading:[42,14,0.96,-1] },
    ox:         { idle:[54,11,1.00,1], walk:[60,15,0.94,1], working:[48,17,0.92,1], reading:[52,11,1.00,1] },
    panda:      { idle:[47,9,1.00,1],  walk:[54,10,0.96,1], working:[44,12,0.96,1], reading:[48,9,1.00,1] },
    pig:        { idle:[56,8,1.02,1],  walk:[62,14,0.96,1], working:[48,14,0.94,1], reading:[52,8,1.00,1] },
    rabbit:     { idle:[55,27,0.90,1], walk:[62,26,0.88,1], working:[45,27,0.86,1], reading:[49,27,0.90,1] },
    rat:        { idle:[54,12,0.98,1], walk:[62,25,0.88,1], working:[44,16,0.92,1], reading:[50,12,0.98,1] },
    redpanda:   { idle:[61,12,1.02,1], walk:[65,19,0.92,1], working:[48,22,0.88,-1],reading:[35,11,1.00,-1] },
    rooster:    { idle:[56,12,0.94,1], walk:[56,12,0.94,1], working:[44,13,0.90,1], reading:[52,12,0.94,1] },
    shiba:      { idle:[61,14,0.98,1], walk:[64,13,0.98,1], working:[47,17,0.92,1], reading:[56,13,0.98,1] },
    snake:      { idle:[52,10,0.92,1], walk:[72,20,0.88,1], working:[42,16,0.88,1], reading:[52,10,0.92,1] },
    tiger:      { idle:[60,9,1.00,1],  walk:[62,16,0.94,1], working:[46,16,0.92,1], reading:[54,9,1.00,1] },
    voltchu:    { idle:[57,25,0.92,1], walk:[64,29,0.90,1], working:[48,28,0.86,1], reading:[38,24,0.92,-1] }
  };
  const HEAD_ANCHOR_PIXEL = [50, 11, 1.0, 1];

  const ACCESSORY_ART_HD = {
    crown: '<defs>'
      + '<linearGradient id="ppHdCrownG" x1="0%" y1="0%" x2="0%" y2="100%"><stop offset="0%" stop-color="#FFFBEB"/><stop offset="38%" stop-color="#FCD34D"/><stop offset="85%" stop-color="#F59E0B"/><stop offset="100%" stop-color="#B45309"/></linearGradient>'
      + '<linearGradient id="ppHdRubyG" x1="0%" y1="0%" x2="100%" y2="100%"><stop offset="0%" stop-color="#FDA4AF"/><stop offset="45%" stop-color="#E11D48"/><stop offset="100%" stop-color="#881337"/></linearGradient>'
      + '</defs>'
      + '<path d="M9 36 L6 16 L19 25 L32 9 L45 25 L58 16 L55 36 Z" fill="url(#ppHdCrownG)" stroke="#451A03" stroke-width="3.1" stroke-linejoin="round"/>'
      + '<rect x="9" y="34" width="46" height="6.5" rx="3.2" fill="#D97706" stroke="#451A03" stroke-width="2.8"/>'
      + '<path d="M12 35.5 H52" stroke="#FEF3C7" stroke-width="1.6" stroke-linecap="round" opacity="0.85"/>'
      + '<circle cx="6" cy="14" r="3.6" fill="#FFFBEB" stroke="#451A03" stroke-width="2.4"/>'
      + '<circle cx="32" cy="7.5" r="4.3" fill="#FFFBEB" stroke="#451A03" stroke-width="2.5"/>'
      + '<circle cx="58" cy="14" r="3.6" fill="#FFFBEB" stroke="#451A03" stroke-width="2.4"/>'
      + '<polygon points="32,20 37,26 32,32 27,26" fill="url(#ppHdRubyG)" stroke="#451A03" stroke-width="2.2" stroke-linejoin="round"/>'
      + '<circle cx="30.8" cy="24.2" r="1.3" fill="#FFFFFF"/>'
      + '<circle cx="17.5" cy="29" r="2.7" fill="#38BDF8" stroke="#451A03" stroke-width="2"/>'
      + '<circle cx="46.5" cy="29" r="2.7" fill="#38BDF8" stroke="#451A03" stroke-width="2"/>'
  };

  // Storybook dual-theme milestone props (HD uses 128x128 illustrated PNGs from `assets/props/{plant,book}_{1..6}.png`;
  // `pixel16`/`pixel32` use crisp procedural pixel SVGs; Lv5 `crown` also equips the golden crown on the head).
  const MILESTONE_ORDER = ['clover', 'ribbon', 'note', 'bloom', 'crown'];
  const MILESTONE_PROP_RATIO = {
    botanical: { clover: 0.36, ribbon: 0.40, note: 0.43, bloom: 0.47, crown: 0.54, moon: 0.46 },
    bookstack: { clover: 0.40, ribbon: 0.42, note: 0.45, bloom: 0.48, crown: 0.54, moon: 0.54 }
  };

  function resolveMilestoneVisuals(eq, theme, isDark, isZenMuted) {
    if (isZenMuted || !eq || eq === 'none') return { aura: 'none', propGlow: 'none' };
    const isBook = (theme === 'bookstack');
    const a = isDark ? 0.34 : 0.42;
    const g = isDark ? 0.72 : 0.62;
    if (eq === 'ribbon') {
      return {
        aura: 'radial-gradient(circle,' + (isBook ? 'rgba(147,197,253,' : 'rgba(134,239,172,') + (a * 0.85) + '),transparent 70%)',
        propGlow: 'none'
      };
    }
    if (eq === 'note') {
      return {
        aura: 'radial-gradient(circle,' + (isBook ? 'rgba(196,181,253,' : 'rgba(251,182,206,') + a + '),transparent 70%)',
        propGlow: 'none'
      };
    }
    if (eq === 'bloom') {
      return {
        aura: 'radial-gradient(circle,rgba(253,186,116,' + a + '),transparent 70%)',
        propGlow: 'radial-gradient(circle,rgba(254,215,170,' + g + '),transparent 70%)'
      };
    }
    if (eq === 'crown') {
      return {
        aura: 'radial-gradient(circle,rgba(253,224,71,' + (a * 1.1) + '),transparent 70%)',
        propGlow: 'radial-gradient(circle,rgba(254,240,138,' + (g * 1.1) + '),transparent 70%)'
      };
    }
    if (eq === 'moon') {
      return {
        aura: 'radial-gradient(circle,rgba(251,191,36,' + (a * 1.1) + '),transparent 70%)',
        propGlow: 'radial-gradient(circle,rgba(254,240,138,' + (g * 1.2) + '),transparent 70%)'
      };
    }
    return { aura: 'none', propGlow: 'none' };
  }

  // Storybook miniature tilted watering can pouring 3 staggered water droplets (0% idle CPU, removed on finish).
  const WATERING_CAN_SVG = '<svg class="pp-can-svg" viewBox="0 0 44 38" width="32" height="28" aria-hidden="true">'
    + '<g class="pp-can-body">'
    + '<path d="M29 10 C35 8 39 12 38 18 C37 22 33 23 30 22" fill="none" stroke="#4A3728" stroke-width="2.4" stroke-linecap="round"/>'
    + '<path d="M18 11 C19 6 26 5 29 9" fill="none" stroke="#4A3728" stroke-width="2.2" stroke-linecap="round"/>'
    + '<path d="M18 17 L8 13 L7 16.5 L17 21 Z" fill="#89C9B8" stroke="#4A3728" stroke-width="2.0" stroke-linejoin="round"/>'
    + '<ellipse cx="7" cy="14.6" rx="2.2" ry="3.4" transform="rotate(-18 7 14.6)" fill="#F59E0B" stroke="#4A3728" stroke-width="1.6"/>'
    + '<rect x="16.5" y="10.5" width="14.5" height="13.5" rx="4.2" fill="#A7D8C9" stroke="#4A3728" stroke-width="2.1"/>'
    + '<path d="M18.5 13.5 H29" stroke="#E6F7F2" stroke-width="1.6" stroke-linecap="round" opacity="0.85"/>'
    + '<path d="M17.5 19.5 C21 21 26.5 21 30 19.5" fill="none" stroke="#6FB3A0" stroke-width="1.6" stroke-linecap="round"/>'
    + '</g>'
    + '<path class="pp-wdrop pp-wdrop-1" d="M6.5 19 C5 21.5 5.2 23.2 6.5 23.2 C7.8 23.2 8 21.5 6.5 19 Z" fill="#38BDF8" stroke="#0284C7" stroke-width="0.9"/>'
    + '<path class="pp-wdrop pp-wdrop-2" d="M4.2 20.5 C2.7 23 2.9 24.7 4.2 24.7 C5.5 24.7 5.7 23 4.2 20.5 Z" fill="#7DD3FC" stroke="#0284C7" stroke-width="0.9"/>'
    + '<path class="pp-wdrop pp-wdrop-3" d="M8.8 20.2 C7.3 22.7 7.5 24.4 8.8 24.4 C10.1 24.4 10.3 22.7 8.8 20.2 Z" fill="#38BDF8" stroke="#0284C7" stroke-width="0.9"/>'
    + '</svg>';

  // Storybook fluttering mini page + golden sparkles for the `bookstack` theme on each verified send.
  const BOOK_DROP_SVG = '<svg class="pp-bookfx-svg" viewBox="0 0 36 32" width="26" height="23" aria-hidden="true">'
    + '<g class="pp-page-drop">'
    + '<rect x="11" y="6" width="14" height="10" rx="2" fill="#FFFDF5" stroke="#4A3728" stroke-width="1.8" transform="rotate(-10 18 11)"/>'
    + '<path d="M14 9.5 H22 M14.5 12 H21" stroke="#B45309" stroke-width="1.2" stroke-linecap="round" opacity="0.7" transform="rotate(-10 18 11)"/>'
    + '</g>'
    + '<path class="pp-bspark pp-bspark-1" d="M7 14 L8 16.5 L10.5 17.5 L8 18.5 L7 21 L6 18.5 L3.5 17.5 L6 16.5 Z" fill="#FDE047"/>'
    + '<path class="pp-bspark pp-bspark-2" d="M29 10 L29.8 12 L31.8 12.8 L29.8 13.6 L29 15.6 L28.2 13.6 L26.2 12.8 L28.2 12 Z" fill="#FBBF24"/>'
    + '</svg>';

  const LAMP_SPARK_SVG = '<svg class="pp-bookfx-svg" viewBox="0 0 36 28" width="24" height="19" aria-hidden="true">'
    + '<path class="pp-bspark pp-bspark-1" d="M18 4 L19.4 7.6 L23 9 L19.4 10.4 L18 14 L16.6 10.4 L13 9 L16.6 7.6 Z" fill="#FEF08A"/>'
    + '<path class="pp-bspark pp-bspark-2" d="M9 12 L9.9 14.3 L12.2 15.2 L9.9 16.1 L9 18.4 L8.1 16.1 L5.8 15.2 L8.1 14.3 Z" fill="#FDE047"/>'
    + '<path class="pp-bspark pp-bspark-1" d="M27 11 L27.9 13.3 L30.2 14.2 L27.9 15.1 L27 17.4 L26.1 15.1 L23.8 14.2 L26.1 13.3 Z" fill="#FBBF24"/>'
    + '</svg>';

  function buildPixelPropSVG(accId, theme, tier, petPx) {
    const is16 = (tier === 'pixel16');
    const sz = Math.max(is16 ? 14 : 16, Math.round(petPx * (accId === 'crown' ? 0.44 : 0.38)));
    if (theme === 'bookstack') {
      const counts = { clover: 1, ribbon: 2, note: 3, bloom: 4, crown: 5, moon: 4 };
      const colors = ['#7FA982', '#D47B6A', '#5B7FA6', '#E8D8B8', '#D9A74A'];
      const n = counts[accId] || 1;
      let body = '';
      for (let i = 0; i < n; i++) {
        const y = 13 - i * 2;
        const x = (i % 2 === 0) ? 2 : 3;
        body += '<rect x="' + (x - 1) + '" y="' + (y - 1) + '" width="12" height="3" fill="#4A3728"/>';
        body += '<rect x="' + x + '" y="' + y + '" width="10" height="1" fill="' + colors[i] + '"/>';
      }
      if (accId === 'moon') {
        body += '<rect x="6" y="1" width="4" height="4" fill="#4A3728"/><rect x="7" y="2" width="2" height="2" fill="#FDE047"/>';
      }
      return '<svg viewBox="0 0 16 16" width="' + sz + '" height="' + sz + '" shape-rendering="crispEdges" aria-hidden="true">' + body + '</svg>';
    }
    const art = {
      clover: '<rect x="5" y="13" width="6" height="2" fill="#8C6239"/><rect x="7" y="9" width="2" height="4" fill="#15803D"/><rect x="4" y="7" width="3" height="2" fill="#4ADE80"/><rect x="9" y="7" width="3" height="2" fill="#4ADE80"/>',
      ribbon: '<rect x="5" y="13" width="6" height="2" fill="#8C6239"/><rect x="7" y="9" width="2" height="4" fill="#15803D"/><rect x="6" y="4" width="4" height="3" fill="#4ADE80"/><rect x="3" y="7" width="4" height="3" fill="#22C55E"/><rect x="9" y="7" width="4" height="3" fill="#22C55E"/>',
      note:   '<rect x="5" y="13" width="6" height="2" fill="#8C6239"/><rect x="7" y="8" width="2" height="5" fill="#15803D"/><rect x="4" y="10" width="3" height="2" fill="#4ADE80"/><rect x="9" y="10" width="3" height="2" fill="#4ADE80"/><rect x="6" y="3" width="4" height="5" fill="#F9A8D4"/><rect x="7" y="4" width="2" height="2" fill="#FCE7F3"/>',
      bloom:  '<rect x="3" y="11" width="10" height="3" fill="#22C55E"/><rect x="4" y="5" width="8" height="7" fill="#FBCFE8"/><rect x="6" y="7" width="4" height="3" fill="#FDE047"/>',
      crown:  '<rect x="2" y="10" width="12" height="4" fill="#22C55E"/><rect x="3" y="4" width="5" height="6" fill="#F9A8D4"/><rect x="8" y="3" width="5" height="6" fill="#FEF3C7"/><rect x="7" y="8" width="5" height="4" fill="#DDD6FE"/><rect x="5" y="6" width="1" height="1" fill="#FDE047"/><rect x="10" y="5" width="1" height="1" fill="#FDE047"/>',
      moon:   '<rect x="4" y="12" width="8" height="3" fill="#92400E"/><rect x="7" y="10" width="2" height="2" fill="#F59E0B"/><rect x="5" y="3" width="5" height="7" fill="#FDE047"/><rect x="7" y="5" width="3" height="3" fill="#FAF8F3"/>'
    };
    return '<svg viewBox="0 0 16 16" width="' + sz + '" height="' + sz + '" shape-rendering="crispEdges" aria-hidden="true">' + (art[accId] || art.clover) + '</svg>';
  }

  function resolveCrownPose(spId, tier, poseName) {
    const hidden = (poseName === 'sleep' || poseName === 'dragged');
    const spMap = (tier === 'hd' && HEAD_ANCHOR_HD[spId]) ? HEAD_ANCHOR_HD[spId] : null;
    const t = spMap ? (spMap[poseName] || spMap.idle) : HEAD_ANCHOR_PIXEL;
    return { hidden: hidden, x: t[0], y: t[1] + 2.6 * t[2], rot: (-6 * t[3]) + 'deg', wRatio: 0.35 * t[2] };
  }

  function buildCrownSVG(tier, petPx, spId, poseName) {
    const pose = resolveCrownPose(spId, tier, poseName);
    if (tier === 'pixel16') {
      const cellPx = Math.max(2, Math.round((petPx * 0.42) / 8));
      return '<svg viewBox="0 0 8 6" width="' + (8 * cellPx) + '" height="' + (6 * cellPx) + '" shape-rendering="crispEdges" aria-hidden="true">' + ACCESSORY_ART_16.crown + '</svg>';
    }
    if (tier === 'pixel32') {
      const cellPx = Math.max(1.2, (petPx * 0.44) / 16);
      return '<svg viewBox="0 0 16 12" width="' + Math.round(16 * cellPx) + '" height="' + Math.round(12 * cellPx) + '" shape-rendering="crispEdges" aria-hidden="true">' + ACCESSORY_ART_32.crown + '</svg>';
    }
    const w = Math.max(14, Math.round(petPx * pose.wRatio));
    return '<svg viewBox="0 0 64 46" width="' + w + '" height="' + Math.max(10, Math.round(w * 0.72)) + '" shape-rendering="geometricPrecision" aria-hidden="true">' + ACCESSORY_ART_HD.crown + '</svg>';
  }

  const SPECIES_SIGNATURE = {
    nyx:        { icon: '🐈‍⬛', anim: 'pp-anim-purr',      ptcls: ['♥', '✦'], comboMsg: '喵呜~ 蹭蹭你手心 ♥', socialAsk: '喵~ 跑过来跟你碰碰小爪子！', socialReply: '喵~ 贴贴充电成功 ♥', giftMsg: '叼来一颗亮晶晶猫薄荷球送你 ✦' },
    mochi:      { icon: '🐱',   anim: 'pp-anim-purr',      ptcls: ['♥', '♪'], comboMsg: '呼噜呼噜~ 三花招财好运来 ✦', socialAsk: '呼噜噜~ 过来陪你晒会儿太阳 ♪', socialReply: '三花给你比个心 ♪', giftMsg: '分你一块香脆小鱼干饼干 ♪' },
    redpanda:   { icon: '🐾',   anim: 'pp-anim-panda',     ptcls: ['♥', '✦'], comboMsg: '举高高威慑（其实超乖）✦', socialAsk: '嘤嘤！举起小爪爪跟你击个掌 ✦', socialReply: '嘤嘤~ 摇摇大花尾 ✦', giftMsg: '双手奉上一颗脆甜红苹果 🍎' },
    panda:      { icon: '🐼',   anim: 'pp-anim-panda',     ptcls: ['🎋', '♥'], comboMsg: '团子滚滚~ 抱紧小竹笋加油 🎋', socialAsk: '咔嚓~ 我带了鲜竹笋来找你野餐啦 🎋', socialReply: '分你一口嫩竹笋 ♪', giftMsg: '塞给你一截刚剥好的鲜竹笋 🎋' },
    voltchu:    { icon: '⚡',   anim: 'pp-anim-doublehop', ptcls: ['⚡', '✦'], comboMsg: '皮卡——丘！！十万伏特满电 ⚡', socialAsk: '皮卡皮卡！跑过来给你充个满格电 ⚡', socialReply: '皮卡~ 电力满格应援 ⚡', giftMsg: '滋滋~ 注入 100% 灵感十万伏特 ⚡' },
    emberdino:  { icon: '🔥',   anim: 'pp-anim-trot',      ptcls: ['🔥', '✦'], comboMsg: '嗷呜~ 尾焰全开灵感燃起来 🔥', socialAsk: '嗷~ 凑过来烤烤我的暖手小尾焰吧 🔥', socialReply: '尾焰摇摇暖呼呼 🔥', giftMsg: '呼~ 点亮一朵温暖小篝火陪你 🔥' },
    aquaturtle: { icon: '💧',   anim: 'pp-anim-jiggle',    ptcls: ['💧', '♪'], comboMsg: '杰尼杰尼！彩虹水泡泡护体 💧', socialAsk: '杰尼~ 跑过来给你吹个彩虹大水泡 💧', socialReply: '吐个小泡泡击掌 💧', giftMsg: '噗噜~ 吹出一串清凉彩虹泡泡 💧' },
    leafdino:   { icon: '🌱',   anim: 'pp-anim-panda',     ptcls: ['🌱', '♥'], comboMsg: '种子种子！花苞盛开元气满满 🌱', socialAsk: '种子~ 伸出小藤鞭和你碰碰手 🌱', socialReply: '藤鞭击掌元气拉满 🌱', giftMsg: '送你一片带着露珠的四叶草 🌱' },
    rat:        { icon: '🐭',   anim: 'pp-anim-doublehop', ptcls: ['♪', '✦'], comboMsg: '吱吱三连跳！灵感爆棚啦 ✦', socialAsk: '吱吱~ 溜过来跟你说个代码小妙招！', socialReply: '吱吱~ 算我一个 ♪', giftMsg: '分享一小块香浓芝士 🧀' },
    ox:         { icon: '🐮',   anim: 'pp-anim-trot',      ptcls: ['♥', '♪'], comboMsg: '哞~ 牛气冲天稳如泰山 ✦', socialAsk: '哞~ 走过来拍拍肩，这轮稳稳拿下！', socialReply: '哞~ 一起稳稳冲 ✦', giftMsg: '温和碰碰肩给你加满耐力 Buff ✦' },
    tiger:      { icon: '🐯',   anim: 'pp-anim-jiggle',    ptcls: ['✦', '♥'], comboMsg: '嗷呜！！小胖虎发威退散 Bug ✦', socialAsk: '嗷呜~ 巡逻路过你身边，击个虎爪！', socialReply: '嗷呜~ 替你护法啦 ✦', giftMsg: '拍拍胸脯借你虎虎生威 Buff ✦' },
    rabbit:     { icon: '🐰',   anim: 'pp-anim-doublehop', ptcls: ['♥', '♪'], comboMsg: '蹦蹦跳~ 丝滑过编译 ♪', socialAsk: '蹦蹦~ 跳到你旁边比比谁蹦得高！', socialReply: '竖起长耳朵听着呢 ♪', giftMsg: '递来一根脆甜小胡萝卜 🥕' },
    dragon:     { icon: '🐲',   anim: 'pp-anim-mystic',    ptcls: ['✦', '♪'], comboMsg: '紫气东来~ 小神龙腾云赐福 ✦', socialAsk: '吟~ 乘着祥云飞过来找你玩啦 ✦', socialReply: '吟~ 祥云护体 ✦', giftMsg: '吐出一朵软绵绵紫金祥云托住你 ✦' },
    snake:      { icon: '🐍',   anim: 'pp-anim-mystic',    ptcls: ['✦', '♥'], comboMsg: '灵蛇盘云~ 思如泉涌 ✦', socialAsk: '嘶嘶~ 游过来跟你切磋一下神仙思路 ✦', socialReply: '嘶嘶~ 灵思同频 ✦', giftMsg: '点亮一道灵思微光环绕你 ✦' },
    horse:      { icon: '🐴',   anim: 'pp-anim-trot',      ptcls: ['♪', '✦'], comboMsg: '咴咴~ 马力全开一骑绝尘 ♪', socialAsk: '咴咴~ 走！我带你沿着边框并肩小跑 ♪', socialReply: '踏踏小蹄子跟上啦 ♪', giftMsg: '踏出清脆马蹄节拍为你伴奏 ♪' },
    goat:       { icon: '🐑',   anim: 'pp-anim-trot',      ptcls: ['♥', '♪'], comboMsg: '咩咩~ 云朵软绵绵超舒畅 ♡', socialAsk: '咩咩~ 凑过来靠着我的软羊毛歇会儿 ♡', socialReply: '咩~ 贴贴不孤单 ♡', giftMsg: '团一朵蓬松小云朵给你靠靠 ♡' },
    monkey:     { icon: '🐵',   anim: 'pp-anim-doublehop', ptcls: ['✦', '♪'], comboMsg: '筋斗云翻起来秒定位 ✦', socialAsk: '吱吱！一个跟头翻到你面前击掌 ✦', socialReply: '吱~ 翻个跟头助兴 ✦', giftMsg: '抛来一颗水灵灵小仙桃 🍑' },
    rooster:    { icon: '🐥',   anim: 'pp-anim-doublehop', ptcls: ['♪', '♥'], comboMsg: '啾啾~ 元气拉满 100% ♪', socialAsk: '啾啾！小跑过来给你唱首元气歌 ♪', socialReply: '啾啾~ 精神百倍 ♪', giftMsg: '唱一首清脆元气小晨曲 ♪' },
    shiba:      { icon: '🐶',   anim: 'pp-anim-purr',      ptcls: ['♥', '♪'], comboMsg: '汪汪！柴柴疯狂摇尾巴陪你冲 ♥', socialAsk: '汪！摇着螺旋桨尾巴扑过来找你玩 ♥', socialReply: '汪~ 摇尾巴凑热闹 ♥', giftMsg: '叼来幸运小飞盘邀你一起玩 ♥' },
    pig:        { icon: '🐷',   anim: 'pp-anim-jiggle',    ptcls: ['♥', '♪'], comboMsg: '哼哼~ Q弹小福猪祝事事顺心 ♡', socialAsk: '哼哼~ 颠颠跑过来跟你贴贴沾福气 ♡', socialReply: '哼哼~ 福气加倍 ♡', giftMsg: '分你一颗甜甜草莓软糖 ♡' }
  };

  const ALL_ANIM_CLASSES = [
    'pp-anim-trot', 'pp-anim-purr', 'pp-anim-panda',
    'pp-anim-doublehop', 'pp-anim-mystic', 'pp-anim-jiggle',
    'pp-anim-drowsy', 'pp-anim-combo', 'pp-anim-highfive'
  ];

  function ensureStyle() {
    if (document.getElementById(STYLE_ID)) return;
    const st = document.createElement('style');
    st.id = STYLE_ID;
    st.textContent = [
      '#' + STAGE_ID + '{',
      '  position:absolute;top:0;left:0;width:100%;height:0;overflow:visible;z-index:32;pointer-events:none;user-select:none;',
      '}',
      '#' + STAGE_ID + ' .pp-track{',
      '  position:absolute;left:20px;right:20px;top:-1px;height:2.5px;border-radius:999px;',
      '  background:color-mix(in srgb,var(--foreground,#888) 15%,transparent);overflow:hidden;',
      '  display:none;opacity:0.95;',
      '}',
      '#' + STAGE_ID + '[data-formation="classicPlayhead"][data-has-visualizer="0"] .pp-track{display:block;}',
      '#' + STAGE_ID + ' .pp-track-fill{',
      '  height:100%;border-radius:999px;background:var(--pp-accent,#7C3AED);',
      '  transition:width .82s cubic-bezier(.22,1,.36,1),background-color .3s ease;',
      '}',
      '#' + STAGE_ID + '[data-vitality="stuffed"] .pp-track-fill{background:#F59E0B;}',
      '#' + STAGE_ID + ' .pp-track-tick80{',
      '  position:absolute;left:80%;top:0;bottom:0;width:2px;background:rgba(245,158,11,0.75);',
      '}',

      /* Actors: explicit width:max-content + max-width:none !important prevents right-edge squishing! */
      '#' + STAGE_ID + ' .pp-actors-pool{position:absolute;inset:0;overflow:visible;pointer-events:none;}',
      '#' + STAGE_ID + ' .pp-actor{',
      '  position:absolute;top:4px;left:50%;transform:translate(-50%,-100%);',
      '  width:max-content;flex-shrink:0;',
      '  transition:left .82s cubic-bezier(.22,1,.36,1),top .55s cubic-bezier(.22,1,.36,1),opacity .16s ease;',
      '  pointer-events:auto;cursor:grab;display:flex;flex-direction:column;align-items:center;',
      '}',
      '#' + STAGE_ID + ' .pp-actor::before{',
      '  content:"";position:absolute;left:50%;bottom:1px;transform:translateX(-50%);',
      '  width:58%;height:4.5px;border-radius:50%;pointer-events:none;z-index:0;',
      '  background:radial-gradient(ellipse at center,rgba(0,0,0,0.26) 0%,rgba(0,0,0,0.10) 56%,transparent 100%);',
      '  transition:transform .18s ease,opacity .18s ease;',
      '}',
      '#' + STAGE_ID + '[data-has-visualizer="1"] .pp-actor::before{',
      '  bottom:0.5px;width:62%;height:5px;',
      '  background:radial-gradient(ellipse at center,rgba(18,22,19,0.32) 0%,rgba(18,22,19,0.12) 58%,transparent 100%);',
      '}',
      '#' + STAGE_ID + ' .pp-actor:hover::before,#' + STAGE_ID + ' .pp-actor[data-transiting="1"]::before,#' + STAGE_ID + ' .pp-actor[data-dragging="1"]::before{',
      '  transform:translateX(-50%) scale(0.76);opacity:0.55;',
      '}',
      '#' + STAGE_ID + ' .pp-actor[data-edge="left"]::before,#' + STAGE_ID + ' .pp-actor[data-edge="right"]::before{display:none;}',
      '#' + STAGE_ID + ' .pp-actor[data-dragging="1"]{transition:none!important;cursor:grabbing;z-index:46;}',
      '#' + STAGE_ID + ' .pp-actor[data-snap="1"]{transition:none!important;}',
      '#' + STAGE_ID + ' .pp-actor[data-pending-sprite="1"]{opacity:0!important;pointer-events:none!important;}',
      '#' + STAGE_ID + ' .pp-actor[data-hidden="1"]{display:none;}',
      '#' + STAGE_ID + ' .pp-actor[data-edge="left"],#' + STAGE_ID + ' .pp-actor[data-edge="right"]{transform:translate(-50%,-50%);}',

      /* Bouncy walking cadence while a pet physically trots across the rim to visit a friend! */
      '@keyframes ppWalkBob{0%,100%{transform:translateY(0);}25%{transform:translateY(-6px) rotate(-3deg);}50%{transform:translateY(0);}75%{transform:translateY(-6px) rotate(3deg);}}',
      '#' + STAGE_ID + ' .pp-actor[data-transiting="1"] .pp-hop-wrap{animation:ppWalkBob .44s ease-in-out 2;}',

      '#' + STAGE_ID + ' .pp-facing-wrap{display:block;width:max-content;transform-origin:50% 100%;}',
      '#' + STAGE_ID + ' .pp-actor[data-flip="1"] .pp-facing-wrap{transform:scaleX(-1);}',
      /* Counter-flip floating particle glyphs (♪, ♫, !) while letting sandwich headwear mirror naturally with the pet sprite! */
      '#' + STAGE_ID + ' .pp-actor[data-flip="1"] .pp-fx-layer{transform:scaleX(-1);}',
      '#' + STAGE_ID + ' .pp-hop-wrap{transform-origin:50% 100%;position:relative;width:max-content;}',
      '#' + STAGE_ID + ' .pp-sprite{',
      '  position:relative;z-index:2;display:block;max-width:none!important;max-height:none!important;flex-shrink:0;',
      '  filter:drop-shadow(0 2px 4px rgba(0,0,0,0.20));',
      '  transition:transform .16s cubic-bezier(.34,1.5,.64,1),width .25s ease,height .25s ease;transform-origin:50% 100%;',
      '}',
      '#' + STAGE_ID + '[data-pixelated="1"] .pp-sprite{image-rendering:pixelated;image-rendering:crisp-edges;}',
      '#' + STAGE_ID + '[data-dark-outline="1"] .pp-sprite{filter:drop-shadow(0 0 1px rgba(255,255,255,0.68)) drop-shadow(0 0 2px rgba(255,255,255,0.34));}',
      '#' + STAGE_ID + ' .pp-actor:hover .pp-sprite{transform:scale(1.08,0.95) translateY(-1px);}',

      /* Escalating Milestone Aura, Side Illustrated Prop, Lv5 Head Crown & Real Watering-Can Pour Animation */
      '#' + STAGE_ID + ' .pp-pet-aura{',
      '  position:absolute;left:50%;bottom:2px;width:138%;height:106%;transform:translateX(-50%);',
      '  border-radius:50%;pointer-events:none;z-index:0;filter:blur(9px);transition:opacity .3s ease;',
      '}',
      '#' + STAGE_ID + ' .pp-accessory{',
      '  position:absolute;left:calc(100% + 2px);bottom:0;z-index:3;pointer-events:none;line-height:0;',
      '  transition:opacity .22s ease;filter:drop-shadow(0 1px 2px rgba(74,55,40,0.22));',
      '}',
      '#' + STAGE_ID + '[data-vis-mode="piano"] .pp-accessory{bottom:5px;}',
      '#' + STAGE_ID + ' .pp-accessory[data-prop-inward="1"]{left:auto;right:calc(100% + 2px);}',
      '#' + STAGE_ID + ' .pp-accessory[data-prop-crowded="1"],#' + STAGE_ID + ' .pp-actor[data-dragging="1"] .pp-accessory{opacity:0;}',
      '#' + STAGE_ID + ' .pp-accessory:empty{display:none;}',
      '#' + STAGE_ID + ' .pp-prop-glow{',
      '  position:absolute;inset:-8px;border-radius:50%;pointer-events:none;z-index:-1;filter:blur(6px);',
      '}',
      '#' + STAGE_ID + ' .pp-prop-body{display:block;transform-origin:50% 100%;}',
      '#' + STAGE_ID + ' .pp-prop-body img{display:block;object-fit:contain;object-position:bottom center;max-width:none!important;max-height:none!important;}',
      '#' + STAGE_ID + ' .pp-crown{',
      '  position:absolute;left:var(--ax,50%);top:var(--ay,10%);z-index:4;pointer-events:none;line-height:0;',
      '  transform-origin:50% 60%;transform:translate(-50%,-76%) rotate(var(--arot,0deg));',
      '  transition:opacity .22s ease;filter:drop-shadow(0 1px 1.6px rgba(0,0,0,0.32));',
      '}',
      '#' + STAGE_ID + ' .pp-crown[data-acc-hidden="1"]{opacity:0;}',
      '#' + STAGE_ID + ' .pp-crown:empty{display:none;}',
      '#' + STAGE_ID + ' .pp-nurture-fx{',
      '  position:absolute;left:50%;bottom:calc(100% - 2px);transform:translateX(-18%);pointer-events:none;z-index:6;overflow:visible;',
      '}',
      '@keyframes ppCanPour{',
      '  0%{opacity:0;transform:translate(8px,-4px) rotate(14deg) scale(0.82);}',
      '  16%{opacity:1;transform:translate(0,0) rotate(-4deg) scale(1);}',
      '  30%{opacity:1;transform:translate(-3px,2px) rotate(-34deg) scale(1);}',
      '  74%{opacity:1;transform:translate(-3px,2px) rotate(-34deg) scale(1);}',
      '  88%{opacity:0.7;transform:translate(2px,-2px) rotate(6deg) scale(0.95);}',
      '  100%{opacity:0;transform:translate(8px,-6px) rotate(14deg) scale(0.82);}',
      '}',
      '@keyframes ppWaterDrop{',
      '  0%{opacity:0;transform:translate(0,0) scale(0.6);}',
      '  20%{opacity:1;transform:translate(-2px,4px) scale(1);}',
      '  85%{opacity:0.95;transform:translate(-6px,18px) scale(0.92);}',
      '  100%{opacity:0;transform:translate(-7px,22px) scale(0.5);}',
      '}',
      '@keyframes ppPropBounce{',
      '  0%,100%{transform:scale(1,1);}',
      '  35%{transform:scale(1.10,0.88);}',
      '  68%{transform:scale(0.95,1.10);}',
      '}',
      '@keyframes ppPageDrop{',
      '  0%{opacity:0;transform:translate(4px,-12px) rotate(12deg);}',
      '  25%{opacity:1;transform:translate(0,-4px) rotate(-4deg);}',
      '  75%{opacity:1;transform:translate(-2px,5px) rotate(2deg);}',
      '  100%{opacity:0;transform:translate(0,9px) rotate(0deg);}',
      '}',
      '@keyframes ppBookSpark{0%,100%{opacity:0;transform:scale(0.4);}45%{opacity:1;transform:scale(1.15);}}',
      '#' + STAGE_ID + ' .pp-can-svg{transform-origin:14px 16px;animation:ppCanPour 1.28s cubic-bezier(.22,1,.36,1) forwards;}',
      '#' + STAGE_ID + ' .pp-wdrop{opacity:0;animation:ppWaterDrop .46s ease-in forwards;}',
      '#' + STAGE_ID + ' .pp-wdrop-1{animation-delay:.24s;}',
      '#' + STAGE_ID + ' .pp-wdrop-2{animation-delay:.38s;}',
      '#' + STAGE_ID + ' .pp-wdrop-3{animation-delay:.52s;}',
      '#' + STAGE_ID + ' .pp-prop-bounce{animation:ppPropBounce .52s cubic-bezier(.34,1.5,.64,1) .42s;}',
      '#' + STAGE_ID + ' .pp-page-drop{animation:ppPageDrop 1.05s cubic-bezier(.22,1,.36,1) forwards;}',
      '#' + STAGE_ID + ' .pp-bspark{opacity:0;transform-box:fill-box;transform-origin:center;animation:ppBookSpark .65s ease-in-out forwards;}',
      '#' + STAGE_ID + ' .pp-bspark-1{animation-delay:.18s;}',
      '#' + STAGE_ID + ' .pp-bspark-2{animation-delay:.38s;}',

      '@keyframes ppTrot{0%{transform:translateY(0) scale(1.10,0.90);}28%{transform:translateY(-11px) rotate(-8deg) scale(0.96,1.05);}56%{transform:translateY(-2px) rotate(4deg) scale(1.06,0.94);}78%{transform:translateY(-6px) rotate(-3deg);}100%{transform:translateY(0) rotate(0) scale(1,1);}}',
      '@keyframes ppPurr{0%{transform:scale(1,1);}22%{transform:scale(1.16,0.84) rotate(-5deg);}45%{transform:scale(1.12,0.88) rotate(6deg);}68%{transform:translateY(-7px) scale(0.96,1.05) rotate(-3deg);}100%{transform:translateY(0) scale(1,1) rotate(0);}}',
      '@keyframes ppPanda{0%{transform:scale(1,1);}20%{transform:scale(1.14,0.86) rotate(-10deg);}45%{transform:translateY(-9px) rotate(10deg) scale(0.97,1.04);}72%{transform:translateY(0) scale(1.10,0.90) rotate(-5deg);}100%{transform:scale(1,1) rotate(0);}}',
      '@keyframes ppDoubleHop{0%{transform:scale(1.14,0.86);}26%{transform:translateY(-13px) scale(0.94,1.07);}48%{transform:translateY(0) scale(1.12,0.88);}72%{transform:translateY(-8px) scale(0.96,1.04);}100%{transform:translateY(0) scale(1,1);}}',
      '@keyframes ppMystic{0%{transform:translateY(0);}30%{transform:translateY(-14px) translateX(-3px) rotate(-5deg) scale(1.04);}65%{transform:translateY(-10px) translateX(3px) rotate(5deg) scale(1.03);}100%{transform:translateY(0) translateX(0) rotate(0) scale(1);}}',
      '@keyframes ppJiggle{0%{transform:scale(1,1);}20%{transform:scale(1.18,0.83);}42%{transform:translateY(-9px) scale(0.92,1.09) rotate(-6deg);}64%{transform:translateY(0) scale(1.11,0.90) rotate(5deg);}82%{transform:scale(0.97,1.03);}100%{transform:scale(1,1) rotate(0);}}',
      '@keyframes ppDrowsy{0%{transform:scale(1,1);}35%{transform:scale(0.94,1.08) translateY(-3px) rotate(-4deg);}70%{transform:scale(1.06,0.94) rotate(2deg);}100%{transform:scale(1,1) rotate(0);}}',
      '@keyframes ppCombo{0%{transform:scale(1.16,0.84);}32%{transform:translateY(-17px) rotate(-12deg) scale(0.95,1.06);}64%{transform:translateY(-9px) rotate(12deg) scale(1.04,0.98);}84%{transform:translateY(0) scale(1.12,0.88);}100%{transform:translateY(0) scale(1,1) rotate(0);}}',
      '@keyframes ppHighFive{0%{transform:scale(1.12,0.88);}34%{transform:translateY(-15px) translateX(3px) rotate(-11deg) scale(0.96,1.06);}58%{transform:translateY(-12px) translateX(1px) rotate(6deg);}82%{transform:translateY(0) scale(1.10,0.90);}100%{transform:translateY(0) rotate(0) scale(1,1);}}',

      '#' + STAGE_ID + ' .pp-anim-trot{animation:ppTrot .64s cubic-bezier(.25,.9,.35,1);}',
      '#' + STAGE_ID + ' .pp-anim-purr{animation:ppPurr .66s ease-out;}',
      '#' + STAGE_ID + ' .pp-anim-panda{animation:ppPanda .68s cubic-bezier(.25,.9,.35,1);}',
      '#' + STAGE_ID + ' .pp-anim-doublehop{animation:ppDoubleHop .66s ease-out;}',
      '#' + STAGE_ID + ' .pp-anim-mystic{animation:ppMystic .74s ease-in-out;}',
      '#' + STAGE_ID + ' .pp-anim-jiggle{animation:ppJiggle .64s ease-out;}',
      '#' + STAGE_ID + ' .pp-anim-drowsy{animation:ppDrowsy .78s ease-in-out;}',
      '#' + STAGE_ID + ' .pp-anim-combo{animation:ppCombo .82s cubic-bezier(.22,1,.36,1);}',
      '#' + STAGE_ID + ' .pp-anim-highfive{animation:ppHighFive .72s cubic-bezier(.22,1,.36,1);}',

      '#' + STAGE_ID + ' .pp-fx-layer{position:absolute;inset:0;overflow:visible;pointer-events:none;}',
      '@keyframes ppPtclFloat{0%{opacity:0;transform:translate(0,4px) scale(0.65);}18%{opacity:1;transform:translate(var(--dx,0px),-6px) scale(1.08);}100%{opacity:0;transform:translate(calc(var(--dx,0px) * 1.45),-26px) scale(0.85);}}',
      '#' + STAGE_ID + ' .pp-ptcl{',
      '  position:absolute;left:50%;top:2px;font-size:12px;font-weight:700;line-height:1;pointer-events:none;',
      '  text-shadow:0 1px 2px rgba(0,0,0,0.28);animation:ppPtclFloat .76s cubic-bezier(.2,.8,.3,1) forwards;',
      '}',

      /* Unified Non-Overlapping Bubble Director (100% unified with Theme S4 Popover Tokens) */
      '#' + DIRECTOR_BUBBLE_ID + '{',
      '  position:absolute;left:50%;top:-58px;transform:translate(-50%,-100%);z-index:49;',
      '  max-width:min(368px,calc(100% - 16px));width:max-content;',
      '  padding:5.5px 11.5px;border-radius:var(--pp-r-md,10px);font-size:11.5px;font-weight:500;line-height:1.4;',
      '  color:var(--popover-foreground,var(--foreground,#1C1814));',
      '  background:var(--pp-s4,var(--popover,var(--card,#FFFFFF)));',
      '  border:1px solid var(--pp-b2,color-mix(in srgb,var(--foreground,#888) 15%,transparent));',
      '  box-shadow:var(--pp-hi,inset 0 1px 0 rgba(255,255,255,0.08)),var(--pp-shadow-float,0 8px 22px -6px rgba(0,0,0,0.28));pointer-events:auto;',
      '  opacity:0;visibility:hidden;transition:opacity .18s ease,visibility .18s ease,left .28s cubic-bezier(.22,1,.36,1),top .28s ease;',
      '}',
      '#' + DIRECTOR_BUBBLE_ID + '[data-open="1"]{opacity:1;visibility:visible;}',
      '#' + DIRECTOR_BUBBLE_ID + '[data-clickable="1"]{cursor:pointer;border-color:rgba(245,158,11,0.68);}',
      '#' + DIRECTOR_BUBBLE_ID + '[data-action="update"]{border-color:rgba(16,185,129,0.74);}',
      '#' + DIRECTOR_BUBBLE_ID + ' .pp-db-line{white-space:nowrap;overflow:hidden;text-overflow:ellipsis;max-width:344px;}',
      '#' + DIRECTOR_BUBBLE_ID + ' .pp-db-line2{margin-top:2px;padding-top:2px;border-top:1px dashed color-mix(in srgb,var(--foreground,#888) 12%,transparent);opacity:0.95;}',
      '#' + DIRECTOR_BUBBLE_ID + ' .pp-db-tag{display:inline-block;padding:0.5px 5px;margin-right:4px;border-radius:5px;font-size:10.5px;font-weight:650;background:color-mix(in srgb,var(--pp-accent,#7C3AED) 16%,transparent);color:var(--foreground);}',
      '#' + DIRECTOR_BUBBLE_ID + ' .pp-db-tag2{background:rgba(16,185,129,0.16);}'
    ].join('\n');
    document.head.appendChild(st);
  }

  function escapeHTML(s) {
    return String(s || '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
  }

  function getSquadList(state) {
    if (!state) return ['nyx'];
    const main = state.species || 'nyx';
    const out = [main];
    const comps = Array.isArray(state.companions) ? state.companions : [];
    for (let i = 0; i < comps.length; i++) {
      const sp = comps[i];
      if (sp && out.indexOf(sp) < 0) out.push(sp);
    }
    return out;
  }

  function topRimCountFor(state, total) {
    const formation = (state && state.squadFormation) || 'topPlayground';
    if (formation === 'aroundBox' && total >= 3) {
      const sideCount = Math.min(4, total >= 6 ? 4 : 2);
      return Math.max(1, total - sideCount);
    }
    return Math.max(1, total);
  }

  function computeAdaptivePetPixelSize(state, stageWidth, totalPets, isMain) {
    const base = state.petScale === 2 ? 40 : (state.petScale === 4 ? 64 : 48);
    let crowdMult = 1.0;
    if (totalPets <= 3) crowdMult = 1.0;
    else if (totalPets <= 6) crowdMult = 0.90;
    else if (totalPets <= 12) crowdMult = 0.78;
    else crowdMult = 0.66;

    const topN = topRimCountFor(state, totalPets);
    const cardW = Math.max(320, stageWidth || 600);
    // Guarantee all top-rim pets fit comfortably inside 84% of composer width without overlapping!
    const maxPerSlot = Math.floor((cardW * 0.84) / Math.max(1, topN)) - 3;
    const rawMain = Math.round(base * crowdMult);
    const fittedMain = Math.max(24, Math.min(rawMain, Math.max(24, maxPerSlot)));
    return isMain ? fittedMain : Math.max(22, Math.round(fittedMain * 0.90));
  }

  /// Resolves top-rim Y baseline so pets rest paws naturally on the compact 16px Grand Piano ivory front deck (`-14px`)
  /// while the piano docks seamlessly flush (`1.5px` micro-inlaid seam) above the Perimeter Progress Ring!
  function resolveTopRimFootY(state) {
    if (state && !state.isZenMuted) {
      if (state.musicVisualizer === 'piano') return -14;
      if (state.musicVisualizer === 'soundwave') return -5;
    }
    return (state && state.isPixelated) ? 1 : 4;
  }

  function restingPoseForState() {
    // Keep all in-dialog pets upright & alert (`0 fps` static sprite either way!)
    // so >=80% context NEVER puts Main Pet or Companions into permanent flat sleep!
    return 'idle';
  }

  function poseForMood(mood) {
    if (mood === 'walk') return 'walk';
    if (mood === 'sleep') return 'sleep';
    if (mood === 'working') return 'working';
    if (mood === 'reading') return 'reading';
    if (mood === 'dragged') return 'dragged';
    return 'idle';
  }

  function nicknameOf(state, spId) {
    if (!state) return spId;
    if (state.petNicknames && state.petNicknames[spId]) return state.petNicknames[spId];
    if (state.resolvedNicknames && state.resolvedNicknames[spId]) return state.resolvedNicknames[spId];
    return spId;
  }

  function clearFSMTimers() {
    for (let i = 0; i < fsmTimers.length; i++) clearTimeout(fsmTimers[i]);
    fsmTimers.length = 0;
  }

  function scheduleFSM(fn, delayMs) {
    const tid = setTimeout(fn, delayMs);
    fsmTimers.push(tid);
    return tid;
  }

  function resetAllPosesToRest(state) {
    const squad = getSquadList(state);
    const rest = restingPoseForState(state);
    actorPoses = [];
    for (let i = 0; i < squad.length; i++) actorPoses.push(rest);
  }

  function clearTransitingFlags() {
    const stage = document.getElementById(STAGE_ID);
    if (!stage) return;
    const all = stage.querySelectorAll('.pp-actor[data-transiting="1"]');
    for (let i = 0; i < all.length; i++) all[i].setAttribute('data-transiting', '0');
  }

  function enterSquadFSM(priority, applyNowFn, durationMs, onComplete) {
    if (priority < fsmPriority) return false;
    clearFSMTimers();
    clearTransitingFlags();
    tempPositionOverrides = {};
    fsmPriority = durationMs > 0 ? priority : 0;
    if (typeof applyNowFn === 'function') applyNowFn();
    if (durationMs > 0) {
      scheduleFSM(function () {
        fsmPriority = 0;
        clearTransitingFlags();
        tempPositionOverrides = {};
        const cur = RT.getState();
        resetAllPosesToRest(cur);
        const stage = document.getElementById(STAGE_ID);
        if (stage && cur) {
          layoutSquadPositions(stage, cur, lastPct !== null ? lastPct : 12);
          syncAllSprites(cur, stage);
        }
        if (typeof onComplete === 'function') onComplete();
      }, durationMs);
    } else if (typeof onComplete === 'function') {
      onComplete();
    }
    return true;
  }

  function getActorEl(actorIdx) {
    const stage = document.getElementById(STAGE_ID);
    if (!stage) return null;
    return stage.querySelector('.pp-actor[data-idx="' + actorIdx + '"]');
  }

  function triggerActorAnim(actorIdx, animClass) {
    const actor = getActorEl(actorIdx);
    if (!actor) return;
    const wrap = actor.querySelector('.pp-hop-wrap');
    if (!wrap) return;
    for (let i = 0; i < ALL_ANIM_CLASSES.length; i++) {
      wrap.classList.remove(ALL_ANIM_CLASSES[i]);
    }
    void wrap.offsetWidth;
    wrap.classList.add(animClass);
  }

  function spawnActorParticles(actorIdx, symbols, isStuffed) {
    const st = RT.getState();
    if (!st || st.isZenMuted || !st.showBubbles) return;
    const actor = getActorEl(actorIdx);
    if (!actor) return;
    const layer = actor.querySelector('.pp-fx-layer');
    if (!layer) return;

    const offsets = [-13, 12, -5, 16];
    const colors = isStuffed
      ? ['#7AA8F8', '#96BCFF']
      : ['#F472B6', st.accentHex || '#A58AF8', '#FBBF24', '#52C48C'];

    for (let i = 0; i < symbols.length; i++) {
      const sp = document.createElement('span');
      sp.className = 'pp-ptcl';
      sp.textContent = symbols[i];
      sp.style.color = colors[i % colors.length];
      sp.style.setProperty('--dx', offsets[i % offsets.length] + 'px');
      sp.style.animationDelay = (i * 60) + 'ms';
      layer.appendChild(sp);
      setTimeout(function () {
        if (sp.parentElement) sp.remove();
      }, 820 + i * 60);
    }
  }

  function emitFootstepAt(xRatio, intensity, delayMs, pulseKind) {
    const tid = setTimeout(function () {
      const s = RT.getState();
      if (!s || s.isZenMuted || s.musicVisualizer === 'off') return;
      RT.dispatchVisualizerPulse({
        kind: pulseKind || 'petStep',
        xRatio: Math.max(0.03, Math.min(0.97, xRatio)),
        intensity: intensity
      });
    }, delayMs);
    fsmTimers.push(tid);
  }

  function emitTransitPawTrail(fromXPct, toXPct, durationMs) {
    const s = RT.getState();
    if (!s || s.isZenMuted || s.musicVisualizer === 'off') return;
    const dist = Math.abs(toXPct - fromXPct);
    if (dist < 6) return;
    const steps = Math.min(3, Math.max(2, Math.round(dist / 14)));
    for (let k = 1; k <= steps; k++) {
      const t = k / (steps + 1);
      const xPct = fromXPct + (toXPct - fromXPct) * t;
      emitFootstepAt(xPct / 100, 0.46, Math.round(durationMs * t), 'petPaw');
    }
  }

  // MARK: - Unified Non-Overlapping Bubble Director

  function computeDirectorAnchor(stage, state, idxA, idxB) {
    const stageW = Math.max(300, parseFloat(stage.style.width) || 600);
    const elA = getActorEl(idxA);
    const elB = (typeof idxB === 'number' && idxB >= 0) ? getActorEl(idxB) : null;
    const xPctA = elA ? (parseFloat(elA.getAttribute('data-xpct')) || 50) : 50;
    const xPctB = elB ? (parseFloat(elB.getAttribute('data-xpct')) || xPctA) : xPctA;
    const midPct = (xPctA + xPctB) / 2;

    const petPx = elA ? (parseFloat(elA.getAttribute('data-sz')) || 48) : 48;
    const footY = resolveTopRimFootY(state);
    const edgeA = elA ? (elA.getAttribute('data-edge') || 'top') : 'top';
    let topPx = footY - petPx - 14; // clears crown headwear too!
    if (edgeA !== 'top' && !elB) {
      const yPct = parseFloat(elA.getAttribute('data-ypct')) || 40;
      const stageH = Math.max(80, parseFloat(stage.style.height) || 96);
      topPx = Math.round((yPct / 100) * stageH - petPx * 0.72);
    }

    return { rawX: (midPct / 100) * stageW, stageW: stageW, topPx: topPx };
  }

  function positionDirectorBubble(stage, db, anchor) {
    const bw = Math.min(360, Math.max(120, db.offsetWidth || 210));
    const half = bw / 2;
    const clampedX = Math.max(half + 8, Math.min(anchor.stageW - half - 8, anchor.rawX));
    db.style.left = Math.round(clampedX) + 'px';
    db.style.top = anchor.topPx + 'px';
  }

  function showDirectorBubble(opts) {
    const stage = document.getElementById(STAGE_ID);
    const db = document.getElementById(DIRECTOR_BUBBLE_ID);
    if (!stage || !db) return;
    const st = RT.getState();
    if (st && st.isZenMuted && !opts.forceInMute) {
      db.setAttribute('data-open', '0');
      return;
    }
    const clickAction = opts.clickAction || (opts.clickableCompact ? 'compact' : '');
    if (st && !st.showBubbles && !clickAction) return;

    if (directorTimer) clearTimeout(directorTimer);
    if (directorLine2Timer) clearTimeout(directorLine2Timer);

    if (!opts.line1) {
      activeDirectorSpeakers = null;
      db.setAttribute('data-open', '0');
      db.setAttribute('data-clickable', '0');
      db.setAttribute('data-action', '');
      return;
    }

    activeDirectorSpeakers = { idxA: opts.idxA || 0, idxB: opts.idxB };

    const tag1 = opts.tag1 ? ('<span class="pp-db-tag">' + escapeHTML(opts.tag1) + '</span>') : '';
    let html = '<div class="pp-db-line">' + tag1 + escapeHTML(opts.line1) + '</div>';
    if (opts.line2 && !opts.line2Delay) {
      const tag2 = opts.tag2 ? ('<span class="pp-db-tag pp-db-tag2">' + escapeHTML(opts.tag2) + '</span>') : '';
      html += '<div class="pp-db-line pp-db-line2">↳ ' + tag2 + escapeHTML(opts.line2) + '</div>';
    }
    db.innerHTML = html;
    db.setAttribute('data-clickable', clickAction ? '1' : '0');
    db.setAttribute('data-action', clickAction);
    const anchor = computeDirectorAnchor(stage, st, opts.idxA || 0, opts.idxB);
    positionDirectorBubble(stage, db, anchor);
    db.setAttribute('data-open', '1');

    if (opts.line2 && opts.line2Delay > 0) {
      directorLine2Timer = setTimeout(function () {
        if (db.getAttribute('data-open') !== '1') return;
        const tag2 = opts.tag2 ? ('<span class="pp-db-tag pp-db-tag2">' + escapeHTML(opts.tag2) + '</span>') : '';
        const d2 = document.createElement('div');
        d2.className = 'pp-db-line pp-db-line2';
        d2.innerHTML = '↳ ' + tag2 + escapeHTML(opts.line2);
        db.appendChild(d2);
        positionDirectorBubble(stage, db, computeDirectorAnchor(stage, RT.getState(), opts.idxA || 0, opts.idxB));
      }, opts.line2Delay);
    }

    const dur = opts.durationMs || 2900;
    if (dur > 0) {
      directorTimer = setTimeout(function () {
        activeDirectorSpeakers = null;
        db.setAttribute('data-open', '0');
      }, dur);
    }
  }

  // MARK: - Dynamic Actor Pool & 1D Collision-Free Habitat Layouts

  function buildActorNode(idx, spId) {
    const div = document.createElement('div');
    div.className = 'pp-actor ' + (idx === 0 ? 'pp-actor-main' : 'pp-actor-comp');
    div.setAttribute('data-idx', String(idx));
    if (idx > 0) div.setAttribute('data-slot', String(idx - 1));
    div.setAttribute('data-sp', spId);
    div.setAttribute('data-edge', 'top');
    div.setAttribute('data-fresh', '1');
    div.setAttribute('data-pending-sprite', '1');
    div.title = '单击互动 · 双击召集全员开小会 · 按住自由拖拽 · 右键打开设置';
    div.innerHTML = [
      '<div class="pp-facing-wrap">',
      '  <div class="pp-hop-wrap">',
      '    <div class="pp-pet-aura"></div>',
      '    <div class="pp-accessory"></div>',
      '    <div class="pp-crown"></div>',
      '    <div class="pp-fx-layer"></div>',
      '    <img class="pp-sprite" alt="" draggable="false" />',
      '  </div>',
      '</div>'
    ].join('');
    return div;
  }

  function reconcileActorPool(stage, state) {
    const pool = stage.querySelector('.pp-actors-pool');
    if (!pool) return [];
    const squad = getSquadList(state);
    const existingList = pool.querySelectorAll('.pp-actor');
    const bySpecies = {};
    for (let k = 0; k < existingList.length; k++) {
      const node = existingList[k];
      const spKey = node.getAttribute('data-sp') || '';
      if (spKey && squad.indexOf(spKey) >= 0 && !bySpecies[spKey]) {
        bySpecies[spKey] = node;
      } else {
        node.remove();
      }
    }

    for (let i = 0; i < squad.length; i++) {
      const spId = squad[i];
      let el = bySpecies[spId];
      if (!el) {
        el = buildActorNode(i, spId);
        pool.appendChild(el);
        wireActorEvents(stage, el);
      } else {
        el.className = 'pp-actor ' + (i === 0 ? 'pp-actor-main' : 'pp-actor-comp');
        el.setAttribute('data-idx', String(i));
        if (i > 0) el.setAttribute('data-slot', String(i - 1));
        else el.removeAttribute('data-slot');
        el.setAttribute('data-sp', spId);
      }
      if (!actorPoses[i]) {
        actorPoses[i] = restingPoseForState(state);
      }
    }
    actorPoses.length = squad.length;
    return squad;
  }

  /// 2-Pass 1D Collision-Free Relaxation Solver guaranteeing `|x[a] - x[b]| >= minGap` within `[minX, maxX]`.
  function relaxNonOverlapping1D(entries, minGap, minX, maxX) {
    if (entries.length <= 1) return;
    const span = maxX - minX;
    const safeGap = Math.min(minGap, span / Math.max(1, entries.length - 1));
    entries.sort(function (a, b) { return a.xPct - b.xPct; });

    entries[0].xPct = Math.max(minX, Math.min(maxX, entries[0].xPct));
    for (let i = 1; i < entries.length; i++) {
      if (entries[i].xPct < entries[i - 1].xPct + safeGap) {
        entries[i].xPct = entries[i - 1].xPct + safeGap;
      }
    }
    const last = entries.length - 1;
    if (entries[last].xPct > maxX) {
      entries[last].xPct = maxX;
      for (let j = last - 1; j >= 0; j--) {
        if (entries[j].xPct > entries[j + 1].xPct - safeGap) {
          entries[j].xPct = entries[j + 1].xPct - safeGap;
        }
      }
    }
    for (let k = 0; k < entries.length; k++) {
      entries[k].xPct = Math.max(minX, Math.min(maxX, entries[k].xPct));
    }
  }

  function computeMinGapPct(stage, state, total) {
    const cardW = Math.max(320, parseFloat(stage.style.width) || 600);
    const mainPx = computeAdaptivePetPixelSize(state, cardW, total, true);
    return Math.min(18, Math.max(4.2, ((mainPx + 4) / cardW) * 100));
  }

  function computeSlotGeometry(stage, state, squad, clampedPct) {
    const total = squad.length;
    const formation = state.squadFormation || 'topPlayground';
    const minGap = computeMinGapPct(stage, state, total);
    const slots = new Array(total);

    if (formation === 'classicPlayhead') {
      // Collision-free queue anchored at Main Pet (`clampedPct`):
      // Fill available slots behind Main Pet first, then place overflow cleanly in front of Main Pet!
      const minX = 5.5;
      const maxX = 94.5;
      const dir = facingLeft ? 1 : -1; // trailing direction behind Main Pet
      const backCandidates = [];
      const frontCandidates = [];

      for (let step = 1; step <= total; step++) {
        const bx = clampedPct + dir * minGap * step;
        if (bx >= minX - 0.2 && bx <= maxX + 0.2) {
          backCandidates.push({ xPct: Math.max(minX, Math.min(maxX, bx)), flip: facingLeft });
        }
        const fx = clampedPct - dir * minGap * step;
        if (fx >= minX - 0.2 && fx <= maxX + 0.2) {
          frontCandidates.push({ xPct: Math.max(minX, Math.min(maxX, fx)), flip: !facingLeft });
        }
      }

      const orderedChoices = backCandidates.concat(frontCandidates);
      const entries = [{ idx: 0, xPct: clampedPct, flip: facingLeft }];
      for (let i = 1; i < total; i++) {
        const pick = orderedChoices[i - 1];
        if (pick) {
          entries.push({ idx: i, xPct: pick.xPct, flip: pick.flip });
        } else {
          entries.push({ idx: i, xPct: minX + (maxX - minX) * (i / Math.max(1, total - 1)), flip: facingLeft });
        }
      }
      relaxNonOverlapping1D(entries, minGap * 0.94, minX, maxX);
      for (let e = 0; e < entries.length; e++) {
        slots[entries[e].idx] = { edge: 'top', xPct: entries[e].xPct, yPct: 0, flip: entries[e].flip };
      }
      return slots;
    }

    if (formation === 'aroundBox' && total >= 3) {
      const card = RT.findComposerCard();
      const cardW = Math.max(320, parseFloat(stage.style.width) || (card && card.offsetWidth) || 600);
      const cr = (card && typeof card.getBoundingClientRect === 'function') ? card.getBoundingClientRect() : null;
      const cardH = Math.max(72, (cr && cr.height > 0) ? cr.height : (parseFloat(stage.style.height) || (card && card.offsetHeight) || 96));
      const sidePetPx = computeAdaptivePetPixelSize(state, cardW, total, false);
      const leftMargin = (cr && cr.width > 0) ? cr.left : 0;
      const rightMargin = (cr && cr.width > 0 && typeof window.innerWidth === 'number') ? (window.innerWidth - cr.right) : 0;
      const needMargin = sidePetPx + 10;
      // Dynamically scale side-edge capacity with composer height so tall multi-line drafts host more pets along both sides!
      const maxPerSide = Math.max(0, Math.floor(cardH / (sidePetPx * 1.12)));
      const capLeft = leftMargin >= needMargin ? maxPerSide : 0;
      const capRight = rightMargin >= needMargin ? maxPerSide : 0;

      const leftList = [];
      const rightList = [];
      const topIndices = [];
      const wantSide = Math.min(capLeft + capRight, Math.max(0, total - 1));
      let sideIdx = 0;

      for (let i = 0; i < total; i++) {
        const spId = squad[i];
        if (typeof customXPctBySpecies[spId] === 'number' || i === 0 || i <= total - 1 - wantSide || sideIdx >= wantSide) {
          topIndices.push(i);
          continue;
        }
        if ((sideIdx % 2 === 0 && leftList.length < capLeft) || rightList.length >= capRight) {
          if (leftList.length < capLeft) { leftList.push(i); sideIdx++; }
          else topIndices.push(i);
        } else if (rightList.length < capRight) {
          rightList.push(i); sideIdx++;
        } else {
          topIndices.push(i);
        }
      }
      for (let li = 0; li < leftList.length; li++) {
        const yPct = leftList.length === 1 ? 50 : (14 + 72 * (li / (leftList.length - 1)));
        slots[leftList[li]] = { edge: 'left', xPct: 0, yPct: yPct, flip: false };
      }
      for (let ri = 0; ri < rightList.length; ri++) {
        const yPct = rightList.length === 1 ? 50 : (14 + 72 * (ri / (rightList.length - 1)));
        slots[rightList[ri]] = { edge: 'right', xPct: 100, yPct: yPct, flip: true };
      }

      const topEntries = [];
      for (let t = 0; t < topIndices.length; t++) {
        const actorIdx = topIndices[t];
        const sp = squad[actorIdx];
        let xPct;
        if (typeof customXPctBySpecies[sp] === 'number') {
          xPct = customXPctBySpecies[sp];
        } else if (topIndices.length === 1) {
          xPct = 82;
        } else {
          xPct = 10 + 80 * (t / (topIndices.length - 1));
        }
        topEntries.push({ idx: actorIdx, xPct: xPct });
      }
      relaxNonOverlapping1D(topEntries, minGap * 0.92, 6, 94);
      for (let te = 0; te < topEntries.length; te++) {
        const item = topEntries[te];
        slots[item.idx] = { edge: 'top', xPct: item.xPct, yPct: 0, flip: item.xPct > 52 };
      }
      return slots;
    }

    // Default Habitat A: `topPlayground` (框顶自由散步乐园 — decoupled & non-overlapping!)
    const topEntries = [];
    for (let i = 0; i < total; i++) {
      const spId = squad[i];
      let xPct;
      if (typeof customXPctBySpecies[spId] === 'number') {
        xPct = customXPctBySpecies[spId];
      } else if (total === 1) {
        xPct = 85;
      } else if (total === 2) {
        xPct = i === 0 ? 74 : 26;
      } else {
        const slotOrder = (i === 0) ? Math.floor(total / 2) : (i <= Math.floor(total / 2) ? i - 1 : i);
        xPct = 8 + 84 * (slotOrder / (total - 1));
      }
      topEntries.push({ idx: i, xPct: xPct });
    }
    relaxNonOverlapping1D(topEntries, minGap * 0.92, 6, 94);
    for (let k = 0; k < topEntries.length; k++) {
      const it = topEntries[k];
      slots[it.idx] = { edge: 'top', xPct: it.xPct, yPct: 0, flip: it.xPct > 54 };
    }
    return slots;
  }

  function layoutSquadPositions(stage, state, clampedPct) {
    const squad = getSquadList(state);
    const slots = computeSlotGeometry(stage, state, squad, clampedPct);
    const card = RT.findComposerCard();
    const topFootY = resolveTopRimFootY(state);
    const stageWForSide = Math.max(320, parseFloat(stage.style.width) || (card && card.offsetWidth) || 600);
    const sidePetPx = computeAdaptivePetPixelSize(state, stageWForSide, squad.length, false);
    // Keep side pets completely OUTSIDE the composer border (`-petPx/2 - 6px`) so they NEVER overlap text or `+`!
    const leftSafeOffsetPx = -(sidePetPx * 0.5 + 6);
    const rightSafeOffsetPx = (sidePetPx * 0.5 + 6);

    // Relax all top-edge positions when temporary FSM choreography overrides are active so
    // `runSocialEncounter` and `runSquadHuddle` never stack pets on top of each other or innocent bystanders.
    const relaxedXByIdx = {};
    const hasOverrides = Object.keys(tempPositionOverrides).length > 0;
    let topEdgeCount = 0;
    const mergedTop = [];
    for (let i = 0; i < squad.length; i++) {
      const slot = slots[i] || { edge: 'top', xPct: 50, yPct: 0, flip: false };
      const override = tempPositionOverrides[i];
      if ((override ? 'top' : slot.edge) === 'top') {
        topEdgeCount++;
        mergedTop.push({ idx: i, xPct: override ? override.xPct : slot.xPct });
      }
    }
    if (hasOverrides && mergedTop.length >= 2 && !dragCtx) {
      const huddleGap = Math.min(computeMinGapPct(stage, state, squad.length) * 0.86, 92 / Math.max(1, mergedTop.length - 1));
      relaxNonOverlapping1D(mergedTop, huddleGap, 4, 96);
      for (let m = 0; m < mergedTop.length; m++) {
        relaxedXByIdx[mergedTop[m].idx] = mergedTop[m].xPct;
      }
    }
    const mainPx = computeAdaptivePetPixelSize(state, stageWForSide, squad.length, true);
    const slotW = stageWForSide / Math.max(1, topEdgeCount);
    const propCrowded = (fsmPriority >= 2) || (topEdgeCount >= 3 && slotW < mainPx * 1.48);

    for (let i = 0; i < squad.length; i++) {
      const el = getActorEl(i);
      if (!el) continue;
      if (dragCtx && dragCtx.idx === i) continue;

      const slot = slots[i] || { edge: 'top', xPct: 50, yPct: 0, flip: false };
      const override = tempPositionOverrides[i];
      const finalEdge = override ? 'top' : slot.edge;
      const finalXPct = (typeof relaxedXByIdx[i] === 'number') ? relaxedXByIdx[i] : (override ? override.xPct : slot.xPct);

      const prevX = parseFloat(el.getAttribute('data-xpct'));
      const prevEdge = el.getAttribute('data-edge') || 'top';
      const isFreshPlacement = el.getAttribute('data-fresh') === '1' || Number.isNaN(prevX) || prevEdge !== finalEdge;
      const movedFar = !isFreshPlacement && Math.abs(finalXPct - prevX) >= 4.0;

      if (isFreshPlacement) {
        el.setAttribute('data-snap', '1');
        el.removeAttribute('data-fresh');
      }

      el.setAttribute('data-edge', finalEdge);
      el.setAttribute('data-xpct', finalXPct.toFixed(2));
      el.setAttribute('data-ypct', String(slot.yPct || 0));
      el.setAttribute('data-transiting', (!isFreshPlacement && ((override && override.transiting) || movedFar)) ? '1' : '0');

      if (!isFreshPlacement && finalEdge === 'top' && ((override && override.transiting) || movedFar)) {
        emitTransitPawTrail(prevX, finalXPct, 720);
      }

      if (finalEdge === 'left') {
        const cardW = Math.max(320, parseFloat(stage.style.width) || 600);
        const leftPct = (leftSafeOffsetPx / cardW) * 100;
        el.style.left = leftPct.toFixed(2) + '%';
        el.style.top = slot.yPct + '%';
      } else if (finalEdge === 'right') {
        const cardW = Math.max(320, parseFloat(stage.style.width) || 600);
        const rightPct = 100 + (rightSafeOffsetPx / cardW) * 100;
        el.style.left = rightPct.toFixed(2) + '%';
        el.style.top = slot.yPct + '%';
      } else {
        el.style.left = finalXPct.toFixed(2) + '%';
        el.style.top = topFootY + 'px';
      }

      if (isFreshPlacement) {
        if (typeof requestAnimationFrame === 'function') {
          requestAnimationFrame(function () {
            el.removeAttribute('data-snap');
          });
        } else {
          el.removeAttribute('data-snap');
        }
      }

      const flip = (override && typeof override.flip === 'boolean') ? override.flip : slot.flip;
      el.setAttribute('data-flip', flip ? '1' : '0');
      if (i === 0) {
        const acc = el.querySelector('.pp-accessory');
        if (acc) {
          // Keep the side prop inward toward the composer center (left when xPct > 52, right when xPct <= 52)
          // accounting for `.pp-facing-wrap` `scaleX(-1)` when `flip === true`, and fade out when crowded.
          const wantVisualLeft = (finalXPct > 52);
          acc.setAttribute('data-prop-inward', (wantVisualLeft !== flip) ? '1' : '0');
          acc.setAttribute('data-prop-crowded', propCrowded ? '1' : '0');
        }
      }
    }

    const db = document.getElementById(DIRECTOR_BUBBLE_ID);
    if (db && db.getAttribute('data-open') === '1' && activeDirectorSpeakers) {
      positionDirectorBubble(stage, db, computeDirectorAnchor(stage, state, activeDirectorSpeakers.idxA, activeDirectorSpeakers.idxB));
    }
  }

  function syncSingleSprite(actorEl, state, spId, poseName, petPx, isMain, actorIdx) {
    if (!actorEl || !state) return;
    const img = actorEl.querySelector('.pp-sprite');
    if (!img) return;
    const pack = state.squadSprites ? state.squadSprites[spId] : null;
    const p = poseForMood(poseName);
    const uri = pack ? (pack[p] || pack.idle || '') : '';
    if (!uri) {
      // Optimistic patch window (~10ms before Swift sends PNG DataURI): keep invisible, ZERO broken-image box!
      actorEl.setAttribute('data-pending-sprite', '1');
      if (img.getAttribute('src')) img.removeAttribute('src');
    } else {
      const wasPending = actorEl.getAttribute('data-pending-sprite') === '1';
      if (img.getAttribute('src') !== uri) {
        img.setAttribute('src', uri);
      }
      if (wasPending) {
        actorEl.setAttribute('data-pending-sprite', '0');
        const sig = SPECIES_SIGNATURE[spId] || SPECIES_SIGNATURE.nyx;
        triggerActorAnim(actorIdx, sig.anim);
        const xPct = parseFloat(actorEl.getAttribute('data-xpct')) || 50;
        if (!state.isZenMuted && state.musicVisualizer && state.musicVisualizer !== 'off') {
          RT.dispatchVisualizerPulse({ kind: 'petPaw', xRatio: xPct / 100, intensity: 0.56 });
        }
      }
    }
    img.style.width = petPx + 'px';
    img.style.height = petPx + 'px';
    actorEl.setAttribute('data-sz', String(petPx));

    const accEl = actorEl.querySelector('.pp-accessory');
    const crownEl = actorEl.querySelector('.pp-crown');
    const auraEl = actorEl.querySelector('.pp-pet-aura');
    if (accEl) {
      const eq = isMain ? (state.equippedAccessory || 'none') : 'none';
      const tier = state.detailTier || (state.isPixelated ? 'pixel32' : 'hd');
      const mTheme = (state.milestoneTheme === 'bookstack') ? 'bookstack' : 'botanical';
      const propRoot = state.milestoneProps || {};
      const propPack = (propRoot[mTheme] && typeof propRoot[mTheme] === 'object') ? propRoot[mTheme] : {};
      const hasHDProp = Boolean(tier === 'hd' && propPack[eq]);
      const vis = resolveMilestoneVisuals(eq, mTheme, Boolean(state.isDarkPalette), Boolean(state.isZenMuted));
      if (auraEl) {
        auraEl.style.background = vis.aura === 'none' ? '' : vis.aura;
        auraEl.style.opacity = vis.aura === 'none' ? '0' : '1';
      }
      const sigKey = spId + '_' + eq + '_' + mTheme + '_' + tier + '_' + (hasHDProp ? '1' : '0') + '_' + petPx + '_' + (state.isDarkPalette ? 'd' : 'l') + '_' + (state.isZenMuted ? 'z' : 'a');
      if (accEl.getAttribute('data-acc-sig') !== sigKey) {
        accEl.setAttribute('data-acc', eq);
        accEl.setAttribute('data-acc-tier', tier);
        accEl.setAttribute('data-acc-theme', mTheme);
        accEl.setAttribute('data-acc-sig', sigKey);
        if (eq && eq !== 'none') {
          const ratios = MILESTONE_PROP_RATIO[mTheme] || MILESTONE_PROP_RATIO.botanical;
          const propSz = Math.max(16, Math.round(petPx * (ratios[eq] || 0.42)));
          const innerArt = hasHDProp
            ? '<img src="' + propPack[eq] + '" width="' + propSz + '" height="' + propSz + '" alt="" draggable="false" />'
            : buildPixelPropSVG(eq, mTheme, tier, petPx);
          const glowHTML = vis.propGlow === 'none' ? '' : '<div class="pp-prop-glow" style="background:' + vis.propGlow + '"></div>';
          accEl.innerHTML = glowHTML + '<div class="pp-prop-body">' + innerArt + '</div><div class="pp-nurture-fx"></div>';
        } else {
          accEl.innerHTML = '';
        }
      }
      if (crownEl) {
        const unlocked = (state.statsSummary && Array.isArray(state.statsSummary.unlockedAccessories)) ? state.statsSummary.unlockedAccessories : [];
        const hasEarnedCrown = (unlocked.indexOf('crown') >= 0);
        const showCrown = (eq === 'crown') || (eq === 'moon' && hasEarnedCrown);
        const cSig = showCrown ? (spId + '_' + p + '_' + tier + '_' + petPx) : 'none';
        if (crownEl.getAttribute('data-crown-sig') !== cSig) {
          crownEl.setAttribute('data-crown-sig', cSig);
          if (showCrown) {
            const cPose = resolveCrownPose(spId, tier, p);
            crownEl.style.setProperty('--ax', cPose.x.toFixed(1) + '%');
            crownEl.style.setProperty('--ay', cPose.y.toFixed(1) + '%');
            crownEl.style.setProperty('--arot', cPose.rot);
            crownEl.setAttribute('data-acc-hidden', cPose.hidden ? '1' : '0');
            crownEl.innerHTML = buildCrownSVG(tier, petPx, spId, p);
          } else {
            crownEl.setAttribute('data-acc-hidden', '0');
            crownEl.innerHTML = '';
          }
        }
      }
    }
  }

  function syncAllSprites(state, stageEl) {
    if (!state) return;
    const stage = stageEl || document.getElementById(STAGE_ID);
    const stageW = stage ? (parseFloat(stage.style.width) || 600) : 600;
    const squad = getSquadList(state);
    for (let i = 0; i < squad.length; i++) {
      const el = getActorEl(i);
      if (!el) continue;
      el.setAttribute('data-hidden', '0');
      const pose = actorPoses[i] || restingPoseForState(state);
      const px = computeAdaptivePetPixelSize(state, stageW, squad.length, i === 0);
      syncSingleSprite(el, state, squad[i], pose, px, i === 0, i);
    }
  }

  // MARK: - Physical Main <-> Companion Choreography & Double-Click "Squad Huddle (召集开小会)"

  function pickNearestPeerIdx(targetIdx, total) {
    if (total <= 1) return -1;
    const targetEl = getActorEl(targetIdx);
    const tx = targetEl ? (parseFloat(targetEl.getAttribute('data-xpct')) || 50) : 50;
    let best = -1;
    let bestDist = 9999;
    for (let i = 0; i < total; i++) {
      if (i === targetIdx) continue;
      const el = getActorEl(i);
      const x = el ? (parseFloat(el.getAttribute('data-xpct')) || 50) : 50;
      const d = Math.abs(x - tx);
      if (d < bestDist) {
        bestDist = d;
        best = i;
      }
    }
    return best;
  }

  function faceEachOther(idxA, idxB) {
    const elA = getActorEl(idxA);
    const elB = getActorEl(idxB);
    if (!elA || !elB) return;
    const xA = parseFloat(elA.getAttribute('data-xpct')) || 40;
    const xB = parseFloat(elB.getAttribute('data-xpct')) || 60;
    if (Math.abs(xA - xB) > 0.4) {
      elA.setAttribute('data-flip', xB < xA ? '1' : '0');
      elB.setAttribute('data-flip', xA < xB ? '1' : '0');
    }
  }

  /// Double-Click Any Pet -> Summons ALL companions to trot over & huddle around the leader!
  function runSquadHuddle(leaderIdx) {
    const s = RT.getState();
    if (!s || !s.petVisible) return;
    const stage = document.getElementById(STAGE_ID);
    if (!stage) return;
    const squad = getSquadList(s);
    if (squad.length < 2) {
      handleSinglePetClick(0);
      return;
    }

    const lIdx = (typeof leaderIdx === 'number' && leaderIdx >= 0 && leaderIdx < squad.length) ? leaderIdx : 0;
    const leaderEl = getActorEl(lIdx);
    const rawLeaderX = leaderEl ? (parseFloat(leaderEl.getAttribute('data-xpct')) || 50) : 50;
    const pad = squad.length >= 12 ? Math.min(48, Math.round(squad.length * 2.2)) : 24;
    const centerX = Math.max(pad, Math.min(100 - pad, rawLeaderX));
    const minGap = Math.min(computeMinGapPct(stage, s, squad.length) * 0.88, 90 / Math.max(1, squad.length - 1));

    const leaderSp = squad[lIdx];
    const lSig = SPECIES_SIGNATURE[leaderSp] || SPECIES_SIGNATURE.nyx;
    const lNick = nicknameOf(s, leaderSp);
    const owner = (s.ownerName || '').trim();

    enterSquadFSM(3, function () {
      tempPositionOverrides[lIdx] = { xPct: centerX, flip: false, transiting: Math.abs(centerX - rawLeaderX) > 3 };
      actorPoses[lIdx] = 'walk';

      let ringRank = 1;
      for (let i = 0; i < squad.length; i++) {
        if (i === lIdx) continue;
        const side = (ringRank % 2 === 1) ? -1 : 1;
        const tier = Math.ceil(ringRank / 2);
        const targetX = Math.max(5, Math.min(95, centerX + side * minGap * tier));
        tempPositionOverrides[i] = { xPct: targetX, flip: targetX > centerX, transiting: true };
        actorPoses[i] = 'walk';
        ringRank++;
      }
      layoutSquadPositions(stage, s, lastPct !== null ? lastPct : 12);
      syncAllSprites(s, stage);

      // Arrival cheer wave once everyone trots into the huddle!
      scheduleFSM(function () {
        clearTransitingFlags();
        const cur = RT.getState();
        if (!cur) return;
        for (let i = 0; i < squad.length; i++) {
          actorPoses[i] = (i === lIdx) ? 'idle' : ((i % 2 === 0) ? 'working' : 'reading');
          const sig = SPECIES_SIGNATURE[squad[i]] || lSig;
          triggerActorAnim(i, i === lIdx ? 'pp-anim-combo' : 'pp-anim-highfive');
          spawnActorParticles(i, [sig.ptcls[0], '✦'], false);
        }
        syncAllSprites(cur, stage);
        emitFootstepAt(centerX / 100, 0.95, 20);

        const buddyIdx = (lIdx === 0) ? 1 : 0;
        const bSp = squad[buddyIdx];
        const bSig = SPECIES_SIGNATURE[bSp] || lSig;
        showDirectorBubble({
          idxA: lIdx, idxB: buddyIdx,
          tag1: lSig.icon + ' ' + lNick,
          line1: '📢 集合开小会啦！全员 ' + squad.length + ' 只小伙伴报到 ✦',
          tag2: bSig.icon + ' ' + nicknameOf(cur, bSp),
          line2: (owner ? ('守护' + owner + '！') : '') + bSig.socialReply,
          line2Delay: 180,
          durationMs: 3200,
          forceInMute: true
        });
      }, 780);

      // Disperse happily back to posts
      scheduleFSM(function () {
        for (let i = 0; i < squad.length; i++) actorPoses[i] = 'walk';
        tempPositionOverrides = {};
        const cur = RT.getState();
        if (cur) {
          layoutSquadPositions(stage, cur, lastPct !== null ? lastPct : 12);
          syncAllSprites(cur, stage);
        }
      }, 3150);
    }, 3950);
  }

  /// Autonomous Foreground Physical Social Encounter: Main Pet & Companions genuinely trot over & interact!
  function runSocialEncounter(forceImmediate) {
    const s = RT.getState();
    if (!s || !s.petVisible) return false;
    if (s.isZenMuted && !forceImmediate) return false;
    const squad = getSquadList(s);
    if (squad.length < 2) return false;
    if (!forceImmediate && fsmPriority > 0) return false;

    const stage = document.getElementById(STAGE_ID);
    if (!stage) return false;

    // 70% of autonomous scenes directly feature Main Pet (`0`) bonding with a Companion (`1..N-1`)!
    let idxA, idxB;
    if (squad.length === 2 || (sceneCounter % 3 !== 2)) {
      const compIdx = 1 + (sceneCounter % (squad.length - 1));
      if (sceneCounter % 2 === 0) { idxA = 0; idxB = compIdx; } // Main Pet runs over to visit Companion!
      else { idxA = compIdx; idxB = 0; }                        // Companion runs over to visit Main Pet!
    } else {
      idxA = 1 + (sceneCounter % (squad.length - 1));
      idxB = (idxA + 1) % squad.length;
    }

    const spA = squad[idxA];
    const spB = squad[idxB];
    const sigA = SPECIES_SIGNATURE[spA] || SPECIES_SIGNATURE.nyx;
    const sigB = SPECIES_SIGNATURE[spB] || SPECIES_SIGNATURE.nyx;
    const nickA = nicknameOf(s, spA);
    const nickB = nicknameOf(s, spB);

    const elA = getActorEl(idxA);
    const elB = getActorEl(idxB);
    // Bring side-edge pets in `aroundBox` onto the top rim so both visibly meet shoulder-to-shoulder!
    const rawXB = elB ? (parseFloat(elB.getAttribute('data-xpct')) || 65) : 65;
    const homeXB = Math.max(14, Math.min(86, rawXB));
    const rawXA = elA ? (parseFloat(elA.getAttribute('data-xpct')) || 30) : 30;
    const meetGap = Math.max(6.2, computeMinGapPct(stage, s, squad.length) * 0.86);

    const scenes = ['leaderHighFive', 'elementalSynergy', 'buddyStroll', 'playfulBump'];
    const scene = scenes[sceneCounter % scenes.length];
    sceneCounter++;

    const prio = forceImmediate ? 3 : 2;
    const approachFromLeft = rawXA <= homeXB;
    const meetXA = Math.max(7, Math.min(93, homeXB + (approachFromLeft ? -meetGap : meetGap)));

    if (scene === 'leaderHighFive' || scene === 'elementalSynergy') {
      enterSquadFSM(prio, function () {
        // Phase 1: Physically trot over to buddy!
        actorPoses[idxA] = 'walk';
        actorPoses[idxB] = 'idle';
        tempPositionOverrides[idxA] = { xPct: meetXA, flip: meetXA > homeXB, transiting: true };
        tempPositionOverrides[idxB] = { xPct: homeXB, flip: homeXB > meetXA, transiting: Math.abs(homeXB - rawXB) > 3 };
        layoutSquadPositions(stage, s, lastPct !== null ? lastPct : 12);
        syncAllSprites(s, stage);

        // Phase 2: Shoulder-to-shoulder arrival -> synchronized high-five / elemental gift!
        scheduleFSM(function () {
          clearTransitingFlags();
          const cur = RT.getState();
          if (!cur) return;
          actorPoses[idxA] = 'idle';
          actorPoses[idxB] = 'idle';
          syncAllSprites(cur, stage);
          faceEachOther(idxA, idxB);

          if (scene === 'leaderHighFive') {
            triggerActorAnim(idxA, 'pp-anim-highfive');
            triggerActorAnim(idxB, 'pp-anim-highfive');
            spawnActorParticles(idxA, ['✦', sigA.ptcls[0]], false);
            spawnActorParticles(idxB, ['♥', sigB.ptcls[0]], false);
            emitFootstepAt(homeXB / 100, 0.78, 30);
            showDirectorBubble({
              idxA: idxA, idxB: idxB,
              tag1: sigA.icon + ' ' + nickA, line1: sigA.socialAsk,
              tag2: sigB.icon + ' ' + nickB, line2: '啪！击掌成功~ ' + sigB.socialReply,
              line2Delay: 200, durationMs: 3200
            });
          } else {
            triggerActorAnim(idxA, sigA.anim);
            triggerActorAnim(idxB, 'pp-anim-doublehop');
            spawnActorParticles(idxA, sigA.ptcls, false);
            spawnActorParticles(idxB, [sigA.ptcls[0], '♥'], false);
            emitFootstepAt(homeXB / 100, 0.82, 40);
            showDirectorBubble({
              idxA: idxA, idxB: idxB,
              tag1: sigA.icon + ' ' + nickA, line1: sigA.giftMsg,
              tag2: sigB.icon + ' ' + nickB, line2: '哇~ 元气拉满！' + sigB.socialReply,
              line2Delay: 220, durationMs: 3300
            });
          }
        }, 800);

        // Phase 3: Trot happily back to home perch
        scheduleFSM(function () {
          actorPoses[idxA] = 'walk';
          delete tempPositionOverrides[idxA];
          delete tempPositionOverrides[idxB];
          const cur = RT.getState();
          if (cur) {
            layoutSquadPositions(stage, cur, lastPct !== null ? lastPct : 12);
            syncAllSprites(cur, stage);
          }
        }, 3100);
      }, 3950);
    } else if (scene === 'buddyStroll') {
      // Phase 1: Meet up, then Phase 2: Stroll side-by-side 18% across the rim together!
      const strollDir = homeXB > 52 ? -1 : 1;
      const destB = Math.max(14, Math.min(86, homeXB + strollDir * 18));
      const destA = Math.max(8, Math.min(92, destB - strollDir * meetGap));

      enterSquadFSM(prio, function () {
        actorPoses[idxA] = 'walk';
        actorPoses[idxB] = 'idle';
        tempPositionOverrides[idxA] = { xPct: meetXA, flip: meetXA > homeXB, transiting: true };
        tempPositionOverrides[idxB] = { xPct: homeXB, flip: strollDir < 0, transiting: false };
        layoutSquadPositions(stage, s, lastPct !== null ? lastPct : 12);
        syncAllSprites(s, stage);

        scheduleFSM(function () {
          const cur = RT.getState();
          if (!cur) return;
          actorPoses[idxA] = 'walk';
          actorPoses[idxB] = 'walk';
          tempPositionOverrides[idxA] = { xPct: destA, flip: strollDir < 0, transiting: true };
          tempPositionOverrides[idxB] = { xPct: destB, flip: strollDir < 0, transiting: true };
          layoutSquadPositions(stage, cur, lastPct !== null ? lastPct : 12);
          syncAllSprites(cur, stage);
          spawnActorParticles(idxA, ['♪'], false);
          spawnActorParticles(idxB, ['♪', '✦'], false);
          emitFootstepAt(destB / 100, 0.70, 200);
          emitFootstepAt(destA / 100, 0.72, 420);
          if (forceImmediate) {
            showDirectorBubble({
              idxA: idxA, idxB: idxB,
              tag1: sigA.icon + ' ' + nickA, line1: '走呀~ 陪我沿着输入框并肩散散步 ♪',
              tag2: sigB.icon + ' ' + nickB, line2: '好呀，一步一音符~ ' + sigB.socialReply,
              line2Delay: 180, durationMs: 3100
            });
          }
        }, 760);

        scheduleFSM(function () {
          tempPositionOverrides = {};
          const cur = RT.getState();
          if (cur) {
            layoutSquadPositions(stage, cur, lastPct !== null ? lastPct : 12);
            syncAllSprites(cur, stage);
          }
        }, 3150);
      }, 3950);
    } else {
      // `playfulBump`: Sneak up, playful boop & joyful double-hop reaction!
      enterSquadFSM(prio, function () {
        actorPoses[idxA] = 'walk';
        tempPositionOverrides[idxA] = { xPct: meetXA, flip: meetXA > homeXB, transiting: true };
        tempPositionOverrides[idxB] = { xPct: homeXB, flip: !(meetXA > homeXB), transiting: false }; // turned away initially!
        layoutSquadPositions(stage, s, lastPct !== null ? lastPct : 12);
        syncAllSprites(s, stage);

        scheduleFSM(function () {
          clearTransitingFlags();
          const cur = RT.getState();
          if (!cur) return;
          actorPoses[idxA] = 'idle';
          actorPoses[idxB] = 'idle';
          syncAllSprites(cur, stage);
          triggerActorAnim(idxA, 'pp-anim-jiggle');
          // 140ms later Pet B turns around surprised & hops happily!
          scheduleFSM(function () {
            faceEachOther(idxA, idxB);
            triggerActorAnim(idxB, 'pp-anim-doublehop');
            spawnActorParticles(idxB, ['!', '♥'], false);
            spawnActorParticles(idxA, ['♪'], false);
            emitFootstepAt(homeXB / 100, 0.80, 20);
          }, 140);

          if (forceImmediate) {
            showDirectorBubble({
              idxA: idxA, idxB: idxB,
              tag1: sigA.icon + ' ' + nickA, line1: '嘿！悄悄溜过来轻轻撞你一下 ✦',
              tag2: sigB.icon + ' ' + nickB, line2: '呀！抓到你啦~ ' + sigB.socialReply,
              line2Delay: 220, durationMs: 3100
            });
          }
        }, 780);

        scheduleFSM(function () {
          actorPoses[idxA] = 'walk';
          tempPositionOverrides = {};
          const cur = RT.getState();
          if (cur) {
            layoutSquadPositions(stage, cur, lastPct !== null ? lastPct : 12);
            syncAllSprites(cur, stage);
          }
        }, 3050);
      }, 3850);
    }
    return true;
  }

  function canRunSocialTheater(state) {
    if (!state || !state.petVisible || state.socialTheater === false || state.isZenMuted) return false;
    if (getSquadList(state).length < 2) return false;
    if (typeof document.visibilityState === 'string' && document.visibilityState === 'hidden') return false;
    if (state.isHostFrontmost === false) return false;
    return true;
  }

  function stopSocialTimer() {
    if (socialTimer) {
      clearTimeout(socialTimer);
      socialTimer = null;
    }
  }

  function isDirectorBubbleOpen() {
    const db = document.getElementById(DIRECTOR_BUBBLE_ID);
    return Boolean(db && db.getAttribute('data-open') === '1');
  }

  function scheduleNextSocialTimer(customDelayMs) {
    stopSocialTimer();
    const s = RT.getState();
    if (!canRunSocialTheater(s)) return;
    const delay = typeof customDelayMs === 'number'
      ? customDelayMs
      : (!hasPlayedInitialGreeting ? 18000 : (45000 + Math.floor(Math.random() * 30000)));
    socialTimer = setTimeout(function () {
      socialTimer = null;
      const cur = RT.getState();
      if (!canRunSocialTheater(cur)) return;
      if (isDirectorBubbleOpen() || (Date.now() - lastUserTypingAt < 6000)) {
        scheduleNextSocialTimer(15000);
        return;
      }
      hasPlayedInitialGreeting = true;
      const ran = runSocialEncounter(false);
      scheduleNextSocialTimer(ran ? undefined : 15000);
    }, delay);
  }

  function syncSocialLifecycle() {
    const s = RT.getState();
    if (canRunSocialTheater(s)) {
      if (!socialTimer) scheduleNextSocialTimer();
    } else {
      stopSocialTimer();
    }
  }

  function ensureVisibilityListener() {
    if (visListenerBound) return;
    visListenerBound = true;
    document.addEventListener('visibilitychange', syncSocialLifecycle);
  }

  function removeVisibilityListener() {
    if (!visListenerBound) return;
    visListenerBound = false;
    document.removeEventListener('visibilitychange', syncSocialLifecycle);
  }

  // MARK: - Single Click, Double-Click Huddle & Drag-and-Drop

  function handleSinglePetClick(clickedIdx) {
    const s = RT.getState();
    if (!s) return;
    const squad = getSquadList(s);
    if (clickedIdx < 0 || clickedIdx >= squad.length) return;

    const spId = squad[clickedIdx];
    const sig = SPECIES_SIGNATURE[spId] || SPECIES_SIGNATURE.nyx;
    const nick = nicknameOf(s, spId);
    const owner = (s.ownerName || '').trim();
    const ownerCall = owner ? (owner + '，') : '';
    const vit = (s.vitalityLink && s.metrics) ? s.metrics.vitality : 'energetic';

    const clickedEl = getActorEl(clickedIdx);
    const xRatio = ((clickedEl ? parseFloat(clickedEl.getAttribute('data-xpct')) : 50) || 50) / 100;
    const isStuffedMain = (clickedIdx === 0 && vit === 'stuffed');
    const bubbleDur = isStuffedMain ? 4200 : 2600;

    triggerActorAnim(clickedIdx, sig.anim);
    enterSquadFSM(3, function () {
      actorPoses[clickedIdx] = (vit === 'focused' && clickedIdx === 0) ? 'working' : 'walk';
      syncAllSprites(s);
      scheduleFSM(function () {
        actorPoses[clickedIdx] = 'idle';
        syncAllSprites(RT.getState());
      }, 360);
    }, bubbleDur);
    spawnActorParticles(clickedIdx, sig.ptcls, false);
    emitFootstepAt(xRatio, 0.85, 180);

    let soloLine;
    if (isStuffedMain) {
      const pool = (Array.isArray(s.greetings) && s.greetings.length) ? s.greetings : ['摸摸头 ♪'];
      const greet = pool[Math.floor(Math.random() * pool.length)];
      soloLine = greet + '（已满 ' + (s.metrics ? s.metrics.pct : 80) + '%，点气泡可填 /compact）';
    } else if (clickedIdx === 0 && vit === 'focused') {
      soloLine = ownerCall + '陪你专注冲刺 (' + (s.metrics ? s.metrics.pct : 0) + '%) ♪';
    } else if (clickedIdx === 0) {
      const pool = (Array.isArray(s.greetings) && s.greetings.length) ? s.greetings : ['摸摸头 ♪'];
      soloLine = pool[Math.floor(Math.random() * pool.length)];
    } else {
      const cPool = (s.companionGreetings && s.companionGreetings[spId]) || [sig.socialReply];
      soloLine = (owner ? (owner + '~ ') : '') + cPool[Math.floor(Math.random() * cPool.length)];
    }

    showDirectorBubble({
      idxA: clickedIdx,
      tag1: sig.icon + ' ' + nick,
      line1: soloLine,
      durationMs: bubbleDur,
      clickableCompact: isStuffedMain,
      forceInMute: true
    });
  }

  function wireActorEvents(stage, actorEl) {
    actorEl.addEventListener('mouseenter', function () { stage.setAttribute('data-hover', '1'); });
    actorEl.addEventListener('mouseleave', function () { stage.setAttribute('data-hover', '0'); });

    actorEl.addEventListener('contextmenu', function (e) {
      e.preventDefault();
      e.stopPropagation();
      RT.toggleSettingsPopover(actorEl);
    }, true);

    actorEl.addEventListener('mousedown', function (e) {
      if (e.button === 2 || (e.button === 0 && e.ctrlKey)) {
        e.stopPropagation();
        return;
      }
      if (e.button !== 0) return;
      const idx = parseInt(actorEl.getAttribute('data-idx') || '0', 10);
      const sp = actorEl.getAttribute('data-sp') || 'nyx';
      const stageRect = stage.getBoundingClientRect();
      if (!stageRect || stageRect.width <= 0) return;

      dragCtx = {
        idx: idx,
        sp: sp,
        el: actorEl,
        startX: e.clientX,
        startY: e.clientY,
        stageLeft: stageRect.left,
        stageWidth: stageRect.width,
        moved: false,
        lastXPct: parseFloat(actorEl.getAttribute('data-xpct')) || 50,
        lastPianoKey: -1,
        lastPawPulseAt: 0
      };

      function onMove(ev) {
        if (!dragCtx) return;
        const dx = ev.clientX - dragCtx.startX;
        const dy = ev.clientY - dragCtx.startY;
        if (!dragCtx.moved && Math.hypot(dx, dy) > 5) {
          dragCtx.moved = true;
          dragCtx.el.setAttribute('data-dragging', '1');
          dragCtx.el.setAttribute('data-edge', 'top');
          const cur = RT.getState();
          dragCtx.el.style.top = resolveTopRimFootY(cur) + 'px';
          actorPoses[dragCtx.idx] = 'dragged';
          syncAllSprites(cur, stage);
        }
        if (dragCtx.moved) {
          const rawPct = ((ev.clientX - dragCtx.stageLeft) / Math.max(1, dragCtx.stageWidth)) * 100;
          const clamped = Math.max(4, Math.min(96, rawPct));
          dragCtx.el.setAttribute('data-flip', clamped < dragCtx.lastXPct ? '1' : '0');
          dragCtx.lastXPct = clamped;
          dragCtx.el.style.left = clamped.toFixed(2) + '%';
          dragCtx.el.setAttribute('data-xpct', clamped.toFixed(2));
          // Feather-touch paw ripple on the exact piano key underneath the dragged pet!
          const curSt = RT.getState();
          if (curSt && !curSt.isZenMuted && curSt.musicVisualizer && curSt.musicVisualizer !== 'off') {
            const keyUnderPaw = Math.floor((clamped / 100) * 35);
            const nowMs = (typeof performance !== 'undefined' && performance.now) ? performance.now() : Date.now();
            if (keyUnderPaw !== dragCtx.lastPianoKey && (nowMs - dragCtx.lastPawPulseAt) >= 42) {
              dragCtx.lastPianoKey = keyUnderPaw;
              dragCtx.lastPawPulseAt = nowMs;
              RT.dispatchVisualizerPulse({ kind: 'petPaw', xRatio: clamped / 100, intensity: 0.45 });
            }
          }
          const dbOpen = document.getElementById(DIRECTOR_BUBBLE_ID);
          if (dbOpen && dbOpen.getAttribute('data-open') === '1' && activeDirectorSpeakers) {
            positionDirectorBubble(stage, dbOpen, computeDirectorAnchor(stage, RT.getState(), activeDirectorSpeakers.idxA, activeDirectorSpeakers.idxB));
          }
        }
      }

      function onUp() {
        if (activeDragCleanup) activeDragCleanup();
        if (!dragCtx) return;
        const finished = dragCtx;
        dragCtx = null;

        if (finished.moved) {
          suppressClickUntil = Date.now() + 260;
          finished.el.setAttribute('data-dragging', '0');
          customXPctBySpecies[finished.sp] = finished.lastXPct;
          const cur = RT.getState();
          actorPoses[finished.idx] = restingPoseForState(cur);
          if (cur) {
            layoutSquadPositions(stage, cur, lastPct !== null ? lastPct : 12);
            syncAllSprites(cur, stage);
          }
          const sig = SPECIES_SIGNATURE[finished.sp] || SPECIES_SIGNATURE.nyx;
          triggerActorAnim(finished.idx, sig.anim);
          spawnActorParticles(finished.idx, [sig.ptcls[0]], false);
          emitFootstepAt(finished.lastXPct / 100, 0.84, 15);

          if (cur) {
            const squad = getSquadList(cur);
            const peerIdx = pickNearestPeerIdx(finished.idx, squad.length);
            if (peerIdx >= 0) {
              const peerEl = getActorEl(peerIdx);
              const peerX = peerEl ? (parseFloat(peerEl.getAttribute('data-xpct')) || 50) : 50;
              if (Math.abs(peerX - finished.lastXPct) <= 13) {
                const peerSp = squad[peerIdx];
                const peerSig = SPECIES_SIGNATURE[peerSp] || SPECIES_SIGNATURE.nyx;
                enterSquadFSM(2, function () {
                  faceEachOther(finished.idx, peerIdx);
                  triggerActorAnim(peerIdx, 'pp-anim-highfive');
                  spawnActorParticles(peerIdx, ['♥', '✦'], false);
                }, 2900);
                showDirectorBubble({
                  idxA: finished.idx,
                  idxB: peerIdx,
                  tag1: sig.icon + ' ' + nicknameOf(cur, finished.sp),
                  line1: '嘿咻~ 空降到你身边贴贴啦 ✦',
                  tag2: peerSig.icon + ' ' + nicknameOf(cur, peerSp),
                  line2: '欢迎新同桌~ ' + peerSig.socialReply,
                  line2Delay: 160,
                  durationMs: 2900,
                  forceInMute: true
                });
              }
            }
          }
        }
      }

      if (activeDragCleanup) activeDragCleanup();
      activeDragCleanup = function () {
        window.removeEventListener('mousemove', onMove, true);
        window.removeEventListener('mouseup', onUp, true);
        activeDragCleanup = null;
      };
      window.addEventListener('mousemove', onMove, true);
      window.addEventListener('mouseup', onUp, true);
    });

    actorEl.addEventListener('click', function (e) {
      if (Date.now() < suppressClickUntil) {
        e.stopPropagation();
        return;
      }
      const idx = parseInt(actorEl.getAttribute('data-idx') || '0', 10);
      // Respond immediately on single click (no sluggish artificial delay!), while letting `dblclick` upgrade cleanly to Squad Huddle!
      handleSinglePetClick(idx);
    });

    actorEl.addEventListener('dblclick', function (e) {
      e.preventDefault();
      e.stopPropagation();
      const idx = parseInt(actorEl.getAttribute('data-idx') || '0', 10);
      runSquadHuddle(idx);
    });
  }

  function renderStage(state) {
    ensureStyle();
    ensureVisibilityListener();
    const card = RT.findComposerCard();
    if (!card || !card.parentElement) return;

    let stage = document.getElementById(STAGE_ID);
    const expectedHost = (typeof RT.findUnclippedOverlayHost === 'function')
      ? RT.findUnclippedOverlayHost(card)
      : card.parentElement;
    const isFreshStage = !stage || stage.parentElement !== expectedHost;
    if (!stage) {
      stage = document.createElement('div');
      stage.id = STAGE_ID;
      stage.innerHTML = [
        '<div class="pp-track"><div class="pp-track-fill"></div><div class="pp-track-tick80"></div></div>',
        '<div class="pp-actors-pool"></div>',
        '<div id="' + DIRECTOR_BUBBLE_ID + '" class="pp-director-bubble"></div>'
      ].join('');

      const db = stage.querySelector('#' + DIRECTOR_BUBBLE_ID);
      if (db) {
        db.addEventListener('click', function (e) {
          if (db.getAttribute('data-clickable') === '1') {
            e.stopPropagation();
            const act = db.getAttribute('data-action') || 'compact';
            if (act === 'update') {
              RT.emitToNative({ type: 'checkForUpdates' });
              showDirectorBubble({ idxA: 0, line1: '正在为你打开版本更新向导… ✦', durationMs: 2600, forceInMute: true });
              return;
            }
            const res = RT.insertCompactToComposer(function (finalRes) {
              const asyncMsg = finalRes === 'executed'
                ? '已自动触发 /compact 上下文压缩 ✓'
                : (finalRes === 'pill_selected'
                  ? '已选中 /compact 指令，发送即可执行压缩 ✓'
                  : '已唤起 /compact 斜杠菜单，点选菜单项或按 Enter 执行 ✓');
              showDirectorBubble({ idxA: 0, line1: asyncMsg, durationMs: 2800, forceInMute: true });
            });
            if (res === 'draft_preserved_copied' || res === 'copied') {
              const syncMsg = res === 'draft_preserved_copied'
                ? '输入框已有草稿未覆盖，已复制 /compact ✓'
                : '已复制 /compact 到剪贴板 ✓';
              showDirectorBubble({ idxA: 0, line1: syncMsg, durationMs: 2600, forceInMute: true });
            }
          }
        });
      }
    }

    RT.anchorOverlayToComposer(stage, true);
    observedCard = card;
    lastObservedCardW = (card && card.offsetWidth) || lastObservedCardW;

    const squad = reconcileActorPool(stage, state);
    const squadSig = squad.join('+');
    const squadChanged = (squadSig !== lastSquadSignature);
    if (squadChanged) {
      lastSquadSignature = squadSig;
      clearFSMTimers();
      clearTransitingFlags();
      fsmPriority = 0;
      tempPositionOverrides = {};
      hasPlayedInitialGreeting = false; // Trigger welcome buddy interaction 3.2s after adding new companion!
    }

    const formation = state.squadFormation || 'topPlayground';
    const formationChanged = (formation !== lastFormationMode);
    if (formationChanged) {
      lastFormationMode = formation;
      clearFSMTimers();
      clearTransitingFlags();
      fsmPriority = 0;
      tempPositionOverrides = {};
      customXPctBySpecies = {};
    }
    const visActive = Boolean(state.musicVisualizer && state.musicVisualizer !== 'off' && !state.isZenMuted);
    const visSig = (state.isZenMuted ? 'muted' : (state.musicVisualizer || 'off')) + ':' + (state.isPixelated ? '1' : '0');
    const visChanged = (visSig !== lastVisSignature);
    lastVisSignature = visSig;

    stage.style.setProperty('--pp-accent', state.accentHex || '#7C3AED');
    stage.setAttribute('data-pixelated', state.isPixelated ? '1' : '0');
    stage.setAttribute('data-formation', formation);
    stage.setAttribute('data-has-visualizer', visActive ? '1' : '0');
    stage.setAttribute('data-vis-mode', visActive ? state.musicVisualizer : 'off');

    // Tier-up celebration bubble (strictly once per newly unlocked daily tier; never fires on initial app load).
    if (state.statsSummary && state.accessoryMode !== 'none') {
      const nowD = new Date();
      const todayKey = nowD.getFullYear() + '-' + String(nowD.getMonth() + 1).padStart(2, '0') + '-' + String(nowD.getDate()).padStart(2, '0');
      if (lastCelebratedDayKey && lastCelebratedDayKey !== todayKey) {
        lastCelebratedTierIdx = 0;
      }
      lastCelebratedDayKey = todayKey;
      const unlocked = Array.isArray(state.statsSummary.unlockedAccessories) ? state.statsSummary.unlockedAccessories : [];
      let topIdx = 0;
      for (let ti = 0; ti < MILESTONE_ORDER.length; ti++) {
        if (unlocked.indexOf(MILESTONE_ORDER[ti]) >= 0) topIdx = ti;
      }
      if (lastCelebratedTierIdx < 0) {
        lastCelebratedTierIdx = topIdx;
      } else if (topIdx > lastCelebratedTierIdx) {
        lastCelebratedTierIdx = topIdx;
        if (!state.isZenMuted && state.showBubbles !== false) {
          const tierId = MILESTONE_ORDER[topIdx];
          const isBook = (state.milestoneTheme === 'bookstack');
          const msgs = isBook ? {
            ribbon: '专注满 15 分钟啦，书堆叠到第 2 册 📕',
            note: '进入心流 1 小时，夹上金色书签啦 📚',
            bloom: '专注满 2 小时，第 4 册笃学落成 ✨',
            crown: '书山 5 册达成，皇冠加冕 👑'
          } : {
            ribbon: '专注满 15 分钟啦，嫩芽长成三叶草 🍀',
            note: '进入心流 1 小时，小花含苞待放啦 🌷',
            bloom: '专注满 2 小时，小花悄悄绽放啦 🌸',
            crown: '繁花盛开满级，皇冠加冕 👑'
          };
          const msg = msgs[tierId];
          if (msg) {
            const mainSp = (getSquadList(state)[0]) || 'nyx';
            const mainSig = SPECIES_SIGNATURE[mainSp] || SPECIES_SIGNATURE.nyx;
            triggerActorAnim(0, 'pp-anim-doublehop');
            spawnActorParticles(0, ['✦', '♥'], false);
            showDirectorBubble({
              idxA: 0,
              tag1: mainSig.icon + ' ' + nicknameOf(state, mainSp),
              line1: msg,
              durationMs: 5000
            });
          }
        }
      }
    }

    if (state.isZenMuted) {
      const db = document.getElementById(DIRECTOR_BUBBLE_ID);
      if (db) {
        activeDirectorSpeakers = null;
        db.setAttribute('data-open', '0');
      }
    }

    const incomingCid = (state.metrics && state.metrics.cid) || state.activeCascadeId || '';
    if (incomingCid && incomingCid !== lastCascadeCid) {
      lastCascadeCid = incomingCid;
      lastPct = null;
    }

    const rawPct = (state.metrics && typeof state.metrics.pct === 'number')
      ? Math.max(0, Math.min(100, Number(state.metrics.pct)))
      : (lastPct !== null ? lastPct : 6);
    const vitality = (state.vitalityLink && state.metrics) ? (state.metrics.vitality || 'energetic') : 'energetic';
    stage.setAttribute('data-vitality', vitality);
    const needsDarkOutline = Boolean(
      (state.detailTier || 'hd') === 'hd'
      && (state.artStyle === 'ink' || state.artStyle === 'sketch')
      && state.isDarkPalette
    );
    stage.setAttribute('data-dark-outline', needsDarkOutline ? '1' : '0');

    const fill = stage.querySelector('.pp-track-fill');
    if (fill) fill.style.width = Math.max(2, rawPct) + '%';

    const clamped = Math.max(6, Math.min(94, rawPct));
    const spriteReadySig = squad.map(function (sp) {
      const pk = state.squadSprites ? state.squadSprites[sp] : null;
      const idl = (pk && pk.idle) ? pk.idle : '';
      return sp + ':' + idl.length + ':' + idl.slice(-12);
    }).join(',');
    const renderSig = [
      squadSig,
      spriteReadySig,
      formation,
      visSig,
      clamped,
      rawPct,
      vitality,
      state.petScale || 3,
      state.detailTier || 'hd',
      state.artStyle || 'storybook',
      state.isDarkPalette ? '1' : '0',
      state.equippedAccessory || 'none',
      state.accentHex || '',
      state.isZenMuted ? '1' : '0',
      state.showBubbles ? '1' : '0',
      state.socialTheater === false ? '0' : '1',
      state.isHostFrontmost === false ? '0' : '1'
    ].join('|');

    if (!isFreshStage && renderSig === lastStageRenderSig) {
      syncSocialLifecycle();
      return;
    }
    lastStageRenderSig = renderSig;

    if (formation === 'classicPlayhead') {
      if (lastPct !== null && Math.abs(clamped - lastPct) >= 1.0 && !state.isZenMuted) {
        facingLeft = clamped < lastPct;
        // Priority 1 so a 1% context update never aborts an active Priority 2 social encounter!
        enterSquadFSM(1, function () {
          for (let i = 0; i < squad.length; i++) actorPoses[i] = 'walk';
          syncAllSprites(state, stage);
        }, 850, function () {
          emitFootstepAt(clamped / 100, 0.65, 10);
        });
      }
    }
    lastPct = clamped;

    if (fsmPriority === 0) {
      resetAllPosesToRest(state);
    }

    // Protect active Priority >= 2 physical choreography (`faceEachOther`, buddy stroll, Squad Huddle)
    // from being overwritten when background quota / metric syncs arrive!
    if (fsmPriority < 2 || squadChanged || formationChanged || visChanged) {
      layoutSquadPositions(stage, state, clamped);
    }
    syncAllSprites(state, stage);
    syncSocialLifecycle();
  }

  RT.register({
    id: 'playheadPet',
    shouldEnable: function (s) {
      return Boolean(s && s.petVisible && s.carrierMode !== 'desktopOnly');
    },
    mount: renderStage,
    update: renderStage,
    onCardResize: function (card, s) {
      const stage = document.getElementById(STAGE_ID);
      if (!stage || !card) return;
      observedCard = card;
      RT.anchorOverlayToComposer(stage, true);
      const nextW = card.offsetWidth || parseFloat(stage.style.width) || 0;
      const nextH = card.offsetHeight || parseFloat(stage.style.height) || 0;
      const widthChanged = Math.abs(nextW - lastObservedCardW) >= 2;
      const heightChanged = Boolean(s && s.squadFormation === 'aroundBox' && Math.abs(nextH - lastObservedCardH) >= 8);
      if (nextW > 0) lastObservedCardW = nextW;
      if (nextH > 0) lastObservedCardH = nextH;
      if (s && (widthChanged || heightChanged) && fsmPriority < 2 && !dragCtx) {
        layoutSquadPositions(stage, s, lastPct !== null ? lastPct : 12);
        syncAllSprites(s, stage);
      }
    },
    onRemountCheck: function (s) {
      const stage = document.getElementById(STAGE_ID);
      const card = RT.findComposerCard();
      if (!card) {
        if (stage) stage.style.display = 'none';
        return;
      }
      if (stage && stage.style.display === 'none') stage.style.display = '';
      if (!stage || card !== observedCard) {
        renderStage(s);
      } else {
        RT.anchorOverlayToComposer(stage, true);
      }
    },
    onTypingColumn: function () {
      // Only record typing activity so autonomous social chatter pauses quietly while you type;
      // do NOT snap `data-flip` left/right on every keystroke (piano xRatio spans 13%..87% and would make pets spin!).
      lastUserTypingAt = Date.now();
    },
    onSquadParty: function () {
      runSquadHuddle(0);
    },
    onMilestoneNurture: function () {
      const s = RT.getState();
      if (!s || s.isZenMuted || !s.equippedAccessory || s.equippedAccessory === 'none') return;
      const mainActor = getActorEl(0);
      if (!mainActor) return;
      const accEl = mainActor.querySelector('.pp-accessory');
      if (!accEl || accEl.getAttribute('data-prop-crowded') === '1') return;
      const fxEl = accEl.querySelector('.pp-nurture-fx');
      const bodyEl = accEl.querySelector('.pp-prop-body');
      if (!fxEl) return;
      if (nurtureTimer) { clearTimeout(nurtureTimer); nurtureTimer = null; }
      if (s.equippedAccessory === 'moon') {
        fxEl.innerHTML = LAMP_SPARK_SVG;
      } else {
        fxEl.innerHTML = (s.milestoneTheme === 'bookstack') ? BOOK_DROP_SVG : WATERING_CAN_SVG;
      }
      if (bodyEl) {
        bodyEl.classList.remove('pp-prop-bounce');
        void bodyEl.offsetWidth;
        bodyEl.classList.add('pp-prop-bounce');
      }
      nurtureTimer = setTimeout(function () {
        nurtureTimer = null;
        if (fxEl) fxEl.innerHTML = '';
        if (bodyEl) bodyEl.classList.remove('pp-prop-bounce');
      }, 1350);
    },
    onMoodEvent: function (mood, bubbleText) {
      const s = RT.getState();
      if (!s || s.isZenMuted) return;
      const squad = getSquadList(s);
      const targetPose = poseForMood(mood);

      const dur = mood === 'awaiting' ? 18000 : (mood === 'idle' || mood === 'sleep' ? 0 : 4200);
      const accepted = enterSquadFSM(1, function () {
        for (let i = 0; i < squad.length; i++) {
          if (mood === 'working' || mood === 'reading' || mood === 'thinking') {
            if (i === 0) actorPoses[i] = targetPose === 'idle' ? 'working' : targetPose;
            else if (i % 3 === 1) actorPoses[i] = (targetPose === 'working') ? 'reading' : 'working';
            else if (i % 3 === 2) actorPoses[i] = 'reading';
            else actorPoses[i] = 'walk';
          } else {
            actorPoses[i] = targetPose;
          }
        }
        syncAllSprites(s);
      }, dur);

      const mainSp = squad[0] || 'nyx';
      const mainSig = SPECIES_SIGNATURE[mainSp] || SPECIES_SIGNATURE.nyx;

      if (accepted) {
        if (mood === 'happy') {
          const stepMs = Math.max(45, Math.min(115, Math.round(720 / Math.max(1, squad.length))));
          for (let i = 0; i < squad.length; i++) {
            (function (idx) {
              scheduleFSM(function () {
                const cSig = SPECIES_SIGNATURE[squad[idx]] || mainSig;
                triggerActorAnim(idx, cSig.anim);
                spawnActorParticles(idx, idx === 0 ? cSig.ptcls : [cSig.ptcls[0]], false);
              }, idx * stepMs);
            })(i);
          }
        } else if (mood === 'awaiting' || mood === 'error') {
          triggerActorAnim(0, 'pp-anim-doublehop');
          spawnActorParticles(0, mood === 'error' ? ['!'] : ['✦', '♪'], false);
        }
      }

      if (bubbleText !== undefined) {
        if (!bubbleText) {
          showDirectorBubble({ line1: '' });
        } else {
          const isUpdateNudge = bubbleText.indexOf('[PP_UPDATE:') === 0;
          let displayLine = bubbleText;
          if (isUpdateNudge) {
            const closeBracket = bubbleText.indexOf(']');
            if (closeBracket > 0) displayLine = bubbleText.slice(closeBracket + 1);
          }
          const isCompactHint = !isUpdateNudge && displayLine.indexOf('/compact') >= 0;
          showDirectorBubble({
            idxA: 0,
            tag1: mainSig.icon + ' ' + nicknameOf(s, mainSp),
            line1: displayLine,
            durationMs: isUpdateNudge ? 8500 : (mood === 'awaiting' ? 18000 : 3200),
            clickAction: isUpdateNudge ? 'update' : (isCompactHint ? 'compact' : '')
          });
        }
      }
    },
    dispose: function () {
      stopSocialTimer();
      removeVisibilityListener();
      clearFSMTimers();
      clearTransitingFlags();
      fsmPriority = 0;
      tempPositionOverrides = {};
      if (activeDragCleanup) activeDragCleanup();
      dragCtx = null;
      lastStageRenderSig = '';
      hasPlayedInitialGreeting = false;
      if (directorTimer) { clearTimeout(directorTimer); directorTimer = null; }
      if (directorLine2Timer) { clearTimeout(directorLine2Timer); directorLine2Timer = null; }
      if (nurtureTimer) { clearTimeout(nurtureTimer); nurtureTimer = null; }
      lastCelebratedTierIdx = -1;
      activeDirectorSpeakers = null;
      observedCard = null;
      lastObservedCardW = 0;
      lastObservedCardH = 0;
      lastPct = null;
      lastVisSignature = '';
      const stage = document.getElementById(STAGE_ID);
      if (stage) stage.remove();
      const st = document.getElementById(STYLE_ID);
      if (st) st.remove();
    }
  });
})();
