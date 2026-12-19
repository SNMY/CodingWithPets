/*
 * 07-settings-popover.js — Zero-Idle-DOM 3-Tab Control Center, Milestone Accessories & Stats Journal (v6.1)
 * - 0 DOM nodes, 0 timers, 0 listeners when closed!
 * - Clean, scroll-free 3-Tab Architecture:
 *     * Tab 1 [🐾 灵宠与剧场]: Owner/Pet Nicknames, 20-Species Roster, Habitats A/B/C, Carrier/Size, Pet Switches
 *     * Tab 2 [🎨 主题与律动]: 7 Palettes + 4 Accents, 3 Authentic Pixel Tiers, Grand Piano / Soundwave, HUD & Zen Mute Switches
 *     * Tab 3 [📊 手账与饰品]: Milestone Pixel Headwear Picker & Unlock Progress + 5-Dimension Productivity Journal
 */
(function () {
  'use strict';
  const RT = window.__PrismPetRuntime;
  if (!RT) return;

  const STYLE_ID = 'pp-settings-popover-style';
  const POP_ID = 'pp-settings-popover';

  let popEl = null;
  let anchorKind = 'card';        // 'pill' | 'pet' | 'card'
  let pinnedRatioX = 0.5;         // Normalized 0..1 relative to composer card width (frozen on pet open)
  let outsideClickHandler = null;
  let escKeyHandler = null;
  let resizeHandler = null;
  let cardResizeObserver = null;
  let observedCardEl = null;
  let repositionRafId = null;

  let activeTab = 'pets';       // 'pets' | 'style' | 'stats'
  let pickMode = 'main';        // 'main' | 'companion'
  let editingNickSpecies = null;
  let statsRange = 'day';       // 'hour' | 'day' | 'week' | 'month' | 'year'
  let importerOpen = false;
  let importerName = '';
  let importerDesc = '';
  let importerStatus = '选 1 张 3×2 姿势表自动切图，或选 1–6 张散图（仅 1 张也可）。';
  let importerFrames = {};      // { pose: dataURI }
  let importerFlips = {};       // { pose: true }
  let importerBusy = false;
  let importerTimeoutId = null;
  let renamingCustomId = null;

  const SPECIES_LIST = [
    { id: 'nyx',        icon: '🐈‍⬛', name: '黑猫' },
    { id: 'mochi',      icon: '🐱', name: '三花' },
    { id: 'redpanda',   icon: '🐾', name: '小熊猫' },
    { id: 'panda',      icon: '🐼', name: '熊猫' },
    { id: 'voltchu',    icon: '⚡', name: '电电鼠' },
    { id: 'emberdino',  icon: '🔥', name: '小火龙' },
    { id: 'aquaturtle', icon: '💧', name: '小水龟' },
    { id: 'leafdino',   icon: '🌱', name: '小草龙' },
    { id: 'rat',        icon: '🐭', name: '子鼠' },
    { id: 'ox',         icon: '🐮', name: '丑牛' },
    { id: 'tiger',      icon: '🐯', name: '寅虎' },
    { id: 'rabbit',     icon: '🐰', name: '卯兔' },
    { id: 'dragon',     icon: '🐲', name: '辰龙' },
    { id: 'snake',      icon: '🐍', name: '巳蛇' },
    { id: 'horse',      icon: '🐴', name: '午马' },
    { id: 'goat',       icon: '🐑', name: '未羊' },
    { id: 'monkey',     icon: '🐵', name: '申猴' },
    { id: 'rooster',    icon: '🐥', name: '酉鸡' },
    { id: 'shiba',      icon: '🐶', name: '戌狗' },
    { id: 'pig',        icon: '🐷', name: '亥猪' }
  ];

  const PET_TOGGLES = [
    { key: 'petVisible',         label: '显示灵宠' },
    { key: 'socialTheater',      label: '低频自然偶遇' },
    { key: 'showBubbles',        label: '对话气泡粒子' },
    { key: 'vitalityLink',       label: '饱腹与 80% 提醒' },
    { key: 'dialogInteraction',  label: '打字静默联动' },
    { key: 'approvalAlert',      label: '权限/提问提醒' }
  ];

  const STYLE_HUD_TOGGLES = [
    { key: 'showPerimeterRing',  label: '一周环形进度光环' },
    { key: 'showFooterHUD',      label: '底栏圆环与双配额' },
    { key: 'deepThemeCards',     label: '全局五级色阶深度融合' },
    { key: 'showMenuBarPercent', label: '菜单栏精雕胶囊 %' },
    { key: 'focusMute',          label: '🔇 专注静默模式' },
    { key: 'autoMirrorMute',     label: '投屏镜像自动静默' },
    { key: 'soundAlert',         label: '后台完工系统提示音' },
    { key: 'lowBatterySaver',    label: '低电量极致省电' }
  ];

  const MILESTONE_THEME_ITEMS = [
    { v: 'botanical', t: '🌿 成长花语' },
    { v: 'bookstack', t: '📚 书山灯火' }
  ];

  function milestoneItemsForTheme(theme) {
    const isBook = (theme === 'bookstack');
    return [
      { v: 'auto',   t: '✨自动' },
      { v: 'clover', t: isBook ? '📖开卷' : '🌱萌芽' },
      { v: 'ribbon', t: isBook ? '📕叠册' : '🍀长叶' },
      { v: 'note',   t: isBook ? '📚书签' : '🌷含苞' },
      { v: 'bloom',  t: isBook ? '📚笃学' : '🌸开花' },
      { v: 'crown',  t: isBook ? '👑书山' : '💐繁花' },
      { v: 'moon',   t: isBook ? '🕯️灯火' : '🌙夜灯' },
      { v: 'none',   t: '关闭' }
    ];
  }

  function escapeAttr(s) {
    return String(s || '').replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
  }

  function ensureStyle() {
    if (document.getElementById(STYLE_ID)) return;
    const st = document.createElement('style');
    st.id = STYLE_ID;
    st.textContent = [
      '@keyframes ppSpIn{from{opacity:0;transform:translateY(5px) scale(0.985);}to{opacity:1;transform:none;}}',
      '#' + POP_ID + '{',
      '  --pp-pop-bg:color-mix(in srgb,var(--pp-s4,var(--popover,var(--card,#FFFFFF))) 86%,transparent);',
      '  --pp-pop-bg-solid:var(--pp-s4,var(--popover,var(--card,#FFFFFF)));',
      '  --pp-pop-fg:var(--popover-foreground,var(--foreground,#1C1917));',
      '  --pp-pop-muted:var(--muted-foreground,#78716C);',
      '  --pp-pop-bdr:rgba(28,25,23,0.11);',
      '  --pp-pop-hi:rgba(255,255,255,0.72);',
      '  --pp-pop-surf:rgba(28,25,23,0.038);',
      '  --pp-pop-surf-h:rgba(28,25,23,0.075);',
      '  --pp-pop-track:rgba(28,25,23,0.17);',
      '  --pp-pop-pill:#FFFFFF;',
      '  position:fixed;z-index:9999;width:408px;max-width:calc(100vw - 20px);max-height:min(520px,calc(100vh - 84px));',
      '  display:flex;flex-direction:column;overflow:visible;padding:0;border-radius:16px;',
      '  background:var(--pp-pop-bg);color:var(--pp-pop-fg);',
      '  -webkit-backdrop-filter:blur(24px) saturate(1.5);backdrop-filter:blur(24px) saturate(1.5);',
      '  border:1px solid var(--pp-pop-bdr);',
      '  box-shadow:inset 0 1px 0 var(--pp-pop-hi),0 4px 12px -2px rgba(0,0,0,0.08),0 18px 40px -12px rgba(0,0,0,0.22);',
      '  font-family:-apple-system,BlinkMacSystemFont,"SF Pro Text",inherit;font-size:12px;line-height:1.35;user-select:none;',
      '  transform-origin:var(--pp-caret-x,50%) bottom;animation:ppSpIn 140ms cubic-bezier(0.2,0.9,0.25,1) both;',
      '}',
      '#' + POP_ID + '[data-scheme="dark"]{',
      '  --pp-pop-bg:color-mix(in srgb,var(--pp-s4,var(--popover,#1E1F24)) 84%,transparent);',
      '  --pp-pop-bg-solid:var(--pp-s4,var(--popover,#1E1F24));',
      '  --pp-pop-fg:var(--popover-foreground,var(--foreground,#F3F4F6));',
      '  --pp-pop-muted:var(--muted-foreground,#9CA3AF);',
      '  --pp-pop-bdr:rgba(255,255,255,0.13);',
      '  --pp-pop-hi:rgba(255,255,255,0.09);',
      '  --pp-pop-surf:rgba(255,255,255,0.055);',
      '  --pp-pop-surf-h:rgba(255,255,255,0.10);',
      '  --pp-pop-track:rgba(255,255,255,0.20);',
      '  --pp-pop-pill:rgba(255,255,255,0.14);',
      '  box-shadow:inset 0 1px 0 var(--pp-pop-hi),0 4px 14px -2px rgba(0,0,0,0.28),0 22px 48px -12px rgba(0,0,0,0.52);',
      '}',
      '#' + POP_ID + ' .pp-sp-caret{',
      '  position:absolute;bottom:-5.5px;left:var(--pp-caret-x,50%);width:10px;height:10px;',
      '  transform:translateX(-50%) rotate(45deg);border-radius:1.5px;',
      '  background:var(--pp-pop-bg-solid);border-right:1px solid var(--pp-pop-bdr);border-bottom:1px solid var(--pp-pop-bdr);',
      '  pointer-events:none;z-index:-1;',
      '}',
      '#' + POP_ID + '[data-caret="0"] .pp-sp-caret{display:none;}',
      '#' + POP_ID + ' .pp-sp-hdr{flex-shrink:0;display:flex;align-items:center;justify-content:space-between;gap:4px;padding:9px 10px 8px;border-bottom:1px solid var(--pp-pop-bdr);border-radius:16px 16px 0 0;overflow:hidden;}',
      '#' + POP_ID + ' .pp-sp-body{flex:1;min-height:0;overflow-y:auto;overflow-x:hidden;padding:9px 11px 10px;border-radius:0 0 16px 16px;}',
      '#' + POP_ID + ' .pp-sp-body::-webkit-scrollbar{width:4px;height:0;}',
      '#' + POP_ID + ' .pp-sp-body::-webkit-scrollbar-track{background:transparent;margin:4px 0 8px;}',
      '#' + POP_ID + ' .pp-sp-body::-webkit-scrollbar-thumb{background:var(--pp-pop-track);border-radius:999px;}',
      '#' + POP_ID + ' .pp-sp-tabs{display:inline-flex;gap:1.5px;background:var(--pp-pop-surf);padding:2px;border-radius:9px;min-width:0;flex-shrink:1;}',
      '#' + POP_ID + ' .pp-sp-tab{border:none;background:transparent;color:var(--pp-pop-muted);padding:3.5px 6px;border-radius:6.5px;font-size:10.5px;font-weight:550;cursor:pointer;white-space:nowrap;transition:color .12s,background .12s;}',
      '#' + POP_ID + ' .pp-sp-tab:hover{color:var(--pp-pop-fg);}',
      '#' + POP_ID + ' .pp-sp-tab[data-on="1"]{background:var(--pp-pop-pill);color:var(--pp-pop-fg);box-shadow:0 1px 3px rgba(0,0,0,0.12),0 0 0 0.5px var(--pp-pop-bdr);}',
      '#' + POP_ID + ' .pp-sp-actions{display:flex;align-items:center;gap:3px;flex-shrink:0;}',
      '#' + POP_ID + ' .pp-sp-actbtn{border:1px solid var(--pp-pop-bdr);background:var(--pp-pop-surf);color:var(--pp-pop-muted);border-radius:7px;padding:3px 5.5px;font-size:10.2px;cursor:pointer;white-space:nowrap;transition:background .12s,color .12s,border-color .12s;}',
      '#' + POP_ID + ' .pp-sp-actbtn:hover{background:var(--pp-pop-surf-h);color:var(--pp-pop-fg);}',
      '#' + POP_ID + ' .pp-sp-actbtn[data-active="1"]{background:rgba(245,158,11,0.16);border-color:rgba(245,158,11,0.48);color:#D97706;font-weight:600;}',
      '#' + POP_ID + '[data-scheme="dark"] .pp-sp-actbtn[data-active="1"]{color:#FBBF24;}',
      '#' + POP_ID + ' .pp-sp-close{border:none;background:transparent;color:var(--pp-pop-muted);width:22px;height:22px;border-radius:7px;cursor:pointer;font-size:13px;display:inline-flex;align-items:center;justify-content:center;transition:background .12s,color .12s;}',
      '#' + POP_ID + ' .pp-sp-close:hover{background:var(--pp-pop-surf-h);color:var(--pp-pop-fg);}',
      '#' + POP_ID + ' .pp-sp-sec{margin-bottom:8px;padding:7px 8px;border-radius:11px;background:var(--pp-pop-surf);border:1px solid color-mix(in srgb,var(--pp-pop-bdr) 65%,transparent);}',
      '#' + POP_ID + ' .pp-sp-sec:last-child{margin-bottom:0;}',
      '#' + POP_ID + ' .pp-sp-lbl{font-size:10.5px;font-weight:600;letter-spacing:0.01em;color:var(--pp-pop-muted);margin-bottom:5px;display:flex;align-items:center;justify-content:space-between;gap:6px;}',
      '#' + POP_ID + ' .pp-sp-lbl-nowrap{white-space:nowrap;flex-shrink:0;}',
      '#' + POP_ID + ' .pp-sp-nickrow{display:grid;grid-template-columns:1fr 1.15fr;gap:5.5px;}',
      '#' + POP_ID + ' .pp-sp-field{display:flex;align-items:center;gap:5px;padding:3px 7px;border-radius:7.5px;border:1px solid var(--pp-pop-bdr);background:var(--pp-pop-bg);}',
      '#' + POP_ID + ' .pp-sp-field span{font-size:10.2px;color:var(--pp-pop-muted);white-space:nowrap;}',
      '#' + POP_ID + ' .pp-sp-field input{width:100%;min-width:0;border:none;outline:none;background:transparent;color:var(--pp-pop-fg);font-size:11.2px;font-weight:550;padding:2px 0;}',
      '#' + POP_ID + ' .pp-kc-row{display:flex;align-items:flex-start;gap:8px;padding:5.5px 7px;border-radius:9px;background:var(--pp-pop-bg);border:1px solid var(--pp-pop-bdr);}',
      '#' + POP_ID + ' .pp-kc-thumb{width:46px;height:46px;flex-shrink:0;border-radius:10px;display:block;object-fit:contain;margin-top:2px;}',
      '#' + POP_ID + ' .pp-kc-ctrl{flex:1;min-width:0;display:flex;flex-direction:column;gap:4px;}',
      '#' + POP_ID + ' .pp-kc-top{display:flex;align-items:center;gap:3.5px;flex-wrap:wrap;}',
      '#' + POP_ID + ' .pp-kc-top > .pp-sp-seg{flex:1;min-width:148px;}',
      '#' + POP_ID + ' .pp-kc-pets{display:grid;grid-template-columns:repeat(10,1fr);gap:2px;}',
      '#' + POP_ID + ' .pp-kc-chip{border:1px solid transparent;background:var(--pp-pop-surf);border-radius:5px;padding:2px 0;font-size:11.5px;line-height:1.2;cursor:pointer;text-align:center;transition:background .1s,border-color .1s;}',
      '#' + POP_ID + ' .pp-kc-chip:hover{background:var(--pp-pop-surf-h);}',
      '#' + POP_ID + ' .pp-kc-chip[data-on="1"]{border-color:var(--pp-accent,#7C3AED);background:color-mix(in srgb,var(--pp-accent,#7C3AED) 18%,transparent);}',
      '#' + POP_ID + ' .pp-sp-grid10{display:grid;grid-template-columns:repeat(10,1fr);gap:3px;}',
      '#' + POP_ID + ' .pp-sp-pet{position:relative;display:flex;flex-direction:column;align-items:center;gap:1px;padding:3.5px 1px;border-radius:7px;border:1px solid transparent;background:var(--pp-pop-bg);cursor:pointer;color:inherit;font-size:9px;transition:background .1s,border-color .1s,transform .1s;}',
      '#' + POP_ID + ' .pp-sp-pet:hover{background:var(--pp-pop-surf-h);transform:translateY(-1px);}',
      '#' + POP_ID + ' .pp-sp-pet[data-role="main"]{border-color:var(--pp-accent,#7C3AED);background:color-mix(in srgb,var(--pp-accent,#7C3AED) 15%,transparent);font-weight:600;}',
      '#' + POP_ID + ' .pp-sp-pet[data-role="comp"]{border-color:#10B981;background:rgba(16,185,129,0.13);font-weight:600;}',
      '#' + POP_ID + ' .pp-sp-badge{position:absolute;top:-3px;right:-2px;font-size:7.5px;line-height:1;padding:1.5px 2.8px;border-radius:999px;background:var(--pp-accent,#7C3AED);color:#FFF;font-weight:700;}',
      '#' + POP_ID + ' .pp-sp-pet[data-role="comp"] .pp-sp-badge{background:#10B981;}',
      '#' + POP_ID + ' .pp-sp-pet .pp-ico{font-size:13.5px;line-height:1.1;}',
      '#' + POP_ID + ' .pp-sp-seg{display:flex;flex-wrap:wrap;gap:2px;background:var(--pp-pop-bg);padding:2.5px;border-radius:8px;border:1px solid color-mix(in srgb,var(--pp-pop-bdr) 60%,transparent);}',
      '#' + POP_ID + ' .pp-sp-seg-4{display:grid;grid-template-columns:repeat(4,1fr);}',
      '#' + POP_ID + ' .pp-sp-seg button{flex:1;min-width:40px;border:none;background:transparent;color:var(--pp-pop-muted);padding:3.5px 4.5px;border-radius:6px;font-size:10.5px;cursor:pointer;white-space:nowrap;transition:color .12s,background .12s;}',
      '#' + POP_ID + ' .pp-sp-seg button:hover{color:var(--pp-pop-fg);}',
      '#' + POP_ID + ' .pp-sp-seg button[data-on="1"]{background:var(--pp-pop-pill);color:var(--pp-pop-fg);font-weight:580;box-shadow:0 1px 2.5px rgba(0,0,0,0.11),0 0 0 0.5px var(--pp-pop-bdr);}',
      '#' + POP_ID + ' .pp-sp-seg button:disabled{opacity:0.42;cursor:not-allowed;}',
      '#' + POP_ID + ' .pp-cp-list{display:flex;flex-wrap:wrap;gap:5px;margin-top:4px;}',
      '#' + POP_ID + ' .pp-cp-card{position:relative;display:flex;align-items:center;gap:6px;padding:4px 6px 4px 4px;border-radius:8px;border:1px solid var(--pp-pop-bdr);background:var(--pp-pop-bg);cursor:pointer;max-width:100%;transition:border-color .12s,background .12s;}',
      '#' + POP_ID + ' .pp-cp-card:hover{background:var(--pp-pop-surf-h);}',
      '#' + POP_ID + ' .pp-cp-card[data-role="main"]{border-color:var(--pp-accent,#7C3AED);background:color-mix(in srgb,var(--pp-accent,#7C3AED) 14%,transparent);}',
      '#' + POP_ID + ' .pp-cp-card[data-role="comp"]{border-color:#10B981;background:rgba(16,185,129,0.12);}',
      '#' + POP_ID + ' .pp-cp-thumb{width:28px;height:28px;border-radius:6px;object-fit:contain;background:var(--pp-pop-surf);flex-shrink:0;}',
      '#' + POP_ID + ' .pp-cp-name{font-size:10.5px;font-weight:580;color:var(--pp-pop-fg);max-width:86px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;}',
      '#' + POP_ID + ' .pp-cp-tag{font-size:8px;padding:1px 3.5px;border-radius:999px;background:var(--pp-accent,#7C3AED);color:#FFF;font-weight:700;flex-shrink:0;}',
      '#' + POP_ID + ' .pp-cp-card[data-role="comp"] .pp-cp-tag{background:#10B981;}',
      '#' + POP_ID + ' .pp-cp-mini{border:none;background:transparent;color:var(--pp-pop-muted);cursor:pointer;font-size:10px;padding:1px 2.5px;border-radius:4px;line-height:1;}',
      '#' + POP_ID + ' .pp-cp-mini:hover{background:var(--pp-pop-surf-h);color:var(--pp-pop-fg);}',
      '#' + POP_ID + ' .pp-imp-grid{display:grid;grid-template-columns:repeat(6,1fr);gap:4px;margin-top:6px;}',
      '#' + POP_ID + ' .pp-imp-cell{display:flex;flex-direction:column;align-items:center;gap:2px;border:1px solid var(--pp-pop-bdr);border-radius:8px;padding:3px;background:var(--pp-pop-bg);cursor:pointer;}',
      '#' + POP_ID + ' .pp-imp-cell:nth-child(even){background:#1E1F24;color:#D1D5DB;}',
      '#' + POP_ID + ' .pp-imp-cell img{width:46px;height:46px;object-fit:contain;display:block;}',
      '#' + POP_ID + ' .pp-imp-cell span{font-size:8.5px;color:var(--pp-pop-muted);}',
      '#' + POP_ID + ' .pp-imp-cell[data-flip="1"] img{transform:scaleX(-1);}',
      '#' + POP_ID + ' .pp-imp-empty{width:46px;height:46px;display:flex;align-items:center;justify-content:center;font-size:9px;opacity:0.4;}',
      '#' + POP_ID + ' .pp-sp-row2{display:grid;grid-template-columns:1.25fr 1fr;gap:5.5px;}',
      '#' + POP_ID + ' .pp-sp-toggles{display:grid;grid-template-columns:1fr 1fr;gap:3.5px;}',
      '#' + POP_ID + ' .pp-sp-toggles > .pp-sp-chk:last-child:nth-child(odd){grid-column:1 / -1;}',
      '#' + POP_ID + ' .pp-sp-chk{display:flex;align-items:center;justify-content:space-between;gap:6px;padding:4px 7px;border-radius:7.5px;border:1px solid color-mix(in srgb,var(--pp-pop-bdr) 65%,transparent);background:var(--pp-pop-bg);color:inherit;font-size:10.5px;cursor:pointer;text-align:left;transition:background .12s,border-color .12s;}',
      '#' + POP_ID + ' .pp-sp-chk:hover{background:var(--pp-pop-surf-h);}',
      '#' + POP_ID + ' .pp-sp-dot{position:relative;width:24px;height:14px;border-radius:999px;background:var(--pp-pop-track);font-size:0;color:transparent;flex-shrink:0;transition:background .16s ease;}',
      '#' + POP_ID + ' .pp-sp-dot::after{content:"";position:absolute;top:2px;left:2px;width:10px;height:10px;border-radius:50%;background:#FFFFFF;box-shadow:0 1px 2px rgba(0,0,0,0.22);transition:transform .16s cubic-bezier(0.2,0.9,0.25,1);}',
      '#' + POP_ID + ' .pp-sp-chk[data-on="1"] .pp-sp-dot{background:var(--pp-accent,#7C3AED);}',
      '#' + POP_ID + ' .pp-sp-chk[data-on="1"] .pp-sp-dot::after{transform:translateX(10px);}',

      /* Tab 3: Milestone Badges & 5-Dimension Stats Journal */
      '#' + POP_ID + ' .pp-ms-grid{display:grid;grid-template-columns:repeat(5,1fr);gap:4px;margin-top:5px;}',
      '#' + POP_ID + ' .pp-ms-item{padding:4px 3px;border-radius:7px;text-align:center;background:var(--pp-pop-bg);border:1px solid var(--pp-pop-bdr);font-size:9.5px;}',
      '#' + POP_ID + ' .pp-ms-item[data-unlocked="1"]{border-color:color-mix(in srgb,var(--pp-accent,#7C3AED) 42%,transparent);background:color-mix(in srgb,var(--pp-accent,#7C3AED) 10%,transparent);}',
      '#' + POP_ID + ' .pp-ms-ico{font-size:14px;line-height:1.15;display:block;}',
      '#' + POP_ID + ' .pp-ms-st{font-size:8.8px;color:var(--pp-pop-muted);display:block;margin-top:1px;}',
      '#' + POP_ID + ' .pp-ms-item[data-unlocked="1"] .pp-ms-st{color:var(--pp-pop-fg);font-weight:600;}',
      '#' + POP_ID + ' .pp-gq-row{display:grid;grid-template-columns:1fr 1fr;gap:5.5px;margin-bottom:7px;}',
      '#' + POP_ID + ' .pp-gq-card{padding:6.5px 9px;border-radius:9px;background:color-mix(in srgb,var(--pp-accent,#7C3AED) 8%,transparent);border:1px solid color-mix(in srgb,var(--pp-accent,#7C3AED) 24%,transparent);}',
      '#' + POP_ID + ' .pp-gq-top{display:flex;align-items:baseline;justify-content:space-between;font-size:10.5px;color:var(--pp-pop-muted);}',
      '#' + POP_ID + ' .pp-gq-top b{font-size:13.5px;font-weight:680;color:var(--pp-pop-fg);font-variant-numeric:tabular-nums;}',
      '#' + POP_ID + ' .pp-gq-track{height:4px;border-radius:999px;background:var(--pp-pop-track);overflow:hidden;margin:4px 0 3px;}',
      '#' + POP_ID + ' .pp-gq-fill{height:100%;border-radius:999px;background:var(--pp-accent,#7C3AED);}',
      '#' + POP_ID + ' .pp-gq-rst{font-size:9.5px;color:var(--pp-pop-muted);}',
      '#' + POP_ID + ' .pp-st-kpis{display:grid;grid-template-columns:1fr 1fr;gap:5.5px;margin:7px 0;}',
      '#' + POP_ID + ' .pp-st-card{padding:7px 9px;border-radius:9px;background:var(--pp-pop-bg);border:1px solid var(--pp-pop-bdr);}',
      '#' + POP_ID + ' .pp-st-k{font-size:10.5px;color:var(--pp-pop-muted);margin-bottom:2px;}',
      '#' + POP_ID + ' .pp-st-v{font-size:14.5px;font-weight:650;font-variant-numeric:tabular-nums;color:var(--pp-pop-fg);}',
      '#' + POP_ID + ' .pp-st-sub{font-size:9.8px;color:var(--pp-pop-muted);margin-top:1px;}',
      '#' + POP_ID + ' .pp-st-chart{padding:7px 8px;border-radius:9px;background:var(--pp-pop-bg);border:1px solid var(--pp-pop-bdr);margin-bottom:6px;}',
      '#' + POP_ID + ' .pp-st-bars{display:flex;align-items:flex-end;gap:2.5px;height:36px;padding-top:3px;}',
      '#' + POP_ID + ' .pp-st-bcol{flex:1;display:flex;flex-direction:column;align-items:center;height:100%;justify-content:flex-end;}',
      '#' + POP_ID + ' .pp-st-bar{width:100%;min-height:2px;border-radius:2px 2px 0 0;background:var(--pp-accent,#7C3AED);opacity:0.86;}',
      '#' + POP_ID + ' .pp-st-bar[data-empty="1"]{background:var(--pp-pop-track);opacity:0.45;}',
      '#' + POP_ID + ' .pp-st-xaxis{display:flex;align-items:center;gap:2.5px;margin-top:3px;}',
      '#' + POP_ID + ' .pp-st-xcell{flex:1;min-width:0;text-align:center;line-height:1.1;}',
      '#' + POP_ID + ' .pp-st-xlbl{font-size:8.5px;color:var(--pp-pop-muted);font-variant-numeric:tabular-nums;white-space:nowrap;}',
      '#' + POP_ID + ' .pp-st-foot{font-size:11px;padding:6px 9px;border-radius:8px;background:color-mix(in srgb,var(--pp-accent,#7C3AED) 10%,transparent);color:var(--pp-pop-fg);display:flex;align-items:center;justify-content:space-between;}'
    ].join('\n');
    document.head.appendChild(st);
  }

  function syncPillActiveAttr(isOpen) {
    const pill = document.getElementById('pp-footer-hud-pill');
    if (pill) pill.setAttribute('data-open', isOpen ? '1' : '0');
  }

  function resolveOptimisticTheme(mode) {
    if (mode === 'off') return 'off';
    if (mode === 'warmDark') return 'dark';
    if (mode === 'alabasterLight') return 'light';
    if (mode === 'parchment') return 'parchment';
    if (mode === 'forestDark') return 'forest-dark';
    if (mode === 'forestLight') return 'forest-light';
    if (typeof window.matchMedia === 'function' && window.matchMedia('(prefers-color-scheme: dark)').matches) {
      return 'dark';
    }
    return 'light';
  }

  function resolveOptimisticAccentHex(tone, resolvedTheme) {
    const dark = (resolvedTheme === 'dark' || resolvedTheme === 'forest-dark');
    if (tone === 'amber') return dark ? '#F2B84B' : '#D97706';
    if (tone === 'cobalt') return dark ? '#669DF6' : '#2563EB';
    if (tone === 'emerald') return dark ? '#52C48C' : '#15803D';
    return dark ? '#A58AF8' : '#7C3AED';
  }

  function resolveOptimisticEquippedAccessory(mode, statsSummary) {
    if (mode === 'none') return 'none';
    if (mode === 'auto') return (statsSummary && (statsSummary.dailyAutoAccessory || statsSummary.highestAccessory)) || 'clover';
    return mode;
  }

  function sendPatch(patch) {
    const cur = RT.getState();
    if (cur) {
      const next = Object.assign({}, cur, patch);
      if (patch.species) {
        editingNickSpecies = patch.species;
        next.companions = (cur.companions || []).filter(function (c) { return c !== patch.species; });
      }
      if (patch.clearCompanions) {
        next.companions = [];
        delete next.clearCompanions;
      }
      if (patch.selectAllCompanions) {
        next.companions = SPECIES_LIST.map(function (s) { return s.id; }).filter(function (id) { return id !== (next.species || 'nyx'); });
        delete next.selectAllCompanions;
      }
      if (patch.toggleCompanion) {
        const tc = patch.toggleCompanion;
        editingNickSpecies = tc;
        const list = (cur.companions || []).slice();
        const idx = list.indexOf(tc);
        if (idx >= 0) list.splice(idx, 1);
        else list.push(tc);
        next.companions = list;
        delete next.toggleCompanion;
      }
      if (patch.toggleFocusMute) {
        next.focusMute = !Boolean(cur.focusMute);
        delete next.toggleFocusMute;
      }
      next.isZenMuted = Boolean(next.focusMute || (next.autoMirrorMute && next.isScreenMirrored));
      if (patch.accessoryMode) {
        next.equippedAccessory = resolveOptimisticEquippedAccessory(patch.accessoryMode, cur.statsSummary);
      }
      if (patch.nicknameSpecies) {
        const nm = Object.assign({}, cur.petNicknames || {});
        if (patch.nicknameValue) nm[patch.nicknameSpecies] = patch.nicknameValue;
        else delete nm[patch.nicknameSpecies];
        next.petNicknames = nm;
      }
      if (patch.detailTier) {
        next.isPixelated = (patch.detailTier !== 'hd');
      }
      if (patch.themeMode) {
        next.resolvedTheme = resolveOptimisticTheme(patch.themeMode);
        next.isDarkPalette = (next.resolvedTheme === 'dark' || next.resolvedTheme === 'forest-dark');
        next.accentHex = resolveOptimisticAccentHex(next.accentTone || 'iris', next.resolvedTheme);
      }
      if (patch.accentTone) {
        next.accentHex = resolveOptimisticAccentHex(patch.accentTone, next.resolvedTheme || 'dark');
      }
      if (patch.pianoSoundMode !== undefined) {
        next.pianoSound = (patch.pianoSoundMode !== 'off');
      }
      if (patch.vitalityLink !== undefined) {
        next.contextAlert80 = Boolean(patch.vitalityLink);
      }
      RT.sync(next);
    }
    RT.emitToNative({ type: 'updateConfig', patch: patch });
  }

  function segButtonsHTML(field, currentVal, items, extraClass) {
    return '<div class="pp-sp-seg' + (extraClass ? (' ' + extraClass) : '') + '">' + items.map(function (it) {
      const on = String(currentVal) === String(it.v) ? '1' : '0';
      return '<button type="button" data-patch-key="' + field + '" data-patch-val="' + it.v + '" data-on="' + on + '">' + it.t + '</button>';
    }).join('') + '</div>';
  }

  const DEFAULT_OFF_KEYS = { focusMute: 1, showMenuBarPercent: 1, soundAlert: 1, pianoSound: 1, showDockIcon: 1 };

  function togglesGridHTML(state, list) {
    return '<div class="pp-sp-toggles">' + list.map(function (tg) {
      const val = state[tg.key];
      const isOn = (val === undefined) ? !DEFAULT_OFF_KEYS[tg.key] : Boolean(val);
      return '<button type="button" class="pp-sp-chk" data-toggle-key="' + tg.key + '" data-on="' + (isOn ? '1' : '0') + '">'
        + '<span>' + tg.label + '</span><span class="pp-sp-dot">✓</span></button>';
    }).join('') + '</div>';
  }

  function readStageClearancePx() {
    const docEl = document.documentElement;
    if (!docEl) return 0;
    let raw = '';
    if (docEl.style && typeof docEl.style.getPropertyValue === 'function') {
      raw = docEl.style.getPropertyValue('--pp-stage-clearance') || '';
    }
    if (!raw && typeof window.getComputedStyle === 'function') {
      try {
        raw = window.getComputedStyle(docEl).getPropertyValue('--pp-stage-clearance') || '';
      } catch (_) {}
    }
    const n = parseFloat(raw);
    return (Number.isFinite(n) && n > 0) ? n : 0;
  }

  function captureAnchor(anchorEl) {
    if (anchorEl && anchorEl.id === 'pp-footer-hud-pill') {
      anchorKind = 'pill';
      return;
    }
    const winW = window.innerWidth || 1200;
    if (anchorEl && anchorEl.isConnected !== false) {
      anchorKind = 'pet';
      const card = RT.findComposerCard();
      const r = (typeof anchorEl.getBoundingClientRect === 'function') ? anchorEl.getBoundingClientRect() : null;
      const cardR = (card && card.isConnected !== false && typeof card.getBoundingClientRect === 'function')
        ? card.getBoundingClientRect() : null;
      if (r && r.width > 0 && cardR && cardR.width > 0) {
        pinnedRatioX = Math.max(0, Math.min(1, ((r.left + r.width * 0.5) - cardR.left) / cardR.width));
      } else if (r && r.width > 0) {
        pinnedRatioX = Math.max(0, Math.min(1, (r.left + r.width * 0.5) / Math.max(1, winW)));
      } else {
        pinnedRatioX = 0.5;
      }
      return;
    }
    anchorKind = 'card';
    pinnedRatioX = 0.5;
  }

  function scheduleReposition() {
    if (!popEl || repositionRafId !== null) return;
    const raf = (typeof window.requestAnimationFrame === 'function')
      ? window.requestAnimationFrame
      : function (fn) { return setTimeout(fn, 16); };
    repositionRafId = raf(function () {
      repositionRafId = null;
      if (popEl) positionPopover();
    });
  }

  function syncCardResizeObserver(card) {
    if (typeof ResizeObserver !== 'function') return;
    const nextEl = (card && card.isConnected !== false) ? card : null;
    if (observedCardEl === nextEl) return;
    if (cardResizeObserver) {
      try { cardResizeObserver.disconnect(); } catch (_) {}
      cardResizeObserver = null;
    }
    observedCardEl = nextEl;
    if (!nextEl) return;
    try {
      cardResizeObserver = new ResizeObserver(scheduleReposition);
      cardResizeObserver.observe(nextEl);
    } catch (_) {
      cardResizeObserver = null;
      observedCardEl = null;
    }
  }

  function positionPopover() {
    if (!popEl) return;
    const winW = window.innerWidth || 1200;
    const winH = window.innerHeight || 800;
    const card = RT.findComposerCard();
    syncCardResizeObserver(card);

    const cardR = (card && card.isConnected !== false && typeof card.getBoundingClientRect === 'function')
      ? card.getBoundingClientRect() : null;
    const validCard = Boolean(cardR && cardR.width > 0 && cardR.height > 0);

    const pill = (anchorKind === 'pill') ? document.getElementById('pp-footer-hud-pill') : null;
    const pillR = (pill && pill.isConnected !== false && typeof pill.getBoundingClientRect === 'function')
      ? pill.getBoundingClientRect() : null;
    const validPill = Boolean(pillR && pillR.width > 0);

    if (!validCard && !validPill) return;
    const refCardR = validCard ? cardR : pillR;

    const padX = 10;
    const maxPopW = Math.min(408, Math.max(120, winW - padX * 2));
    const measuredW = popEl.offsetWidth || 0;
    const popW = (measuredW > 0 && measuredW <= maxPopW) ? measuredW : maxPopW;

    let targetCenterX;
    if (validPill) {
      targetCenterX = pillR.left + pillR.width * 0.5;
    } else if (validCard) {
      targetCenterX = cardR.left + pinnedRatioX * cardR.width;
    } else {
      targetCenterX = pinnedRatioX * winW;
    }
    const maxLeft = Math.max(padX, winW - popW - padX);
    const left = Math.round(Math.min(maxLeft, Math.max(padX, targetCenterX - popW * 0.5)));

    // Keep the popover cleanly above the deterministic piano + pet stage clearance (no bounce jitter!)
    const clearance = validCard ? readStageClearancePx() : 0;
    const safeBottomEdge = refCardR.top - clearance - 14;
    const availAbove = safeBottomEdge - 12;
    if (availAbove >= 200) {
      popEl.style.maxHeight = Math.min(520, Math.floor(availAbove)) + 'px';
      popEl.style.bottom = Math.round(Math.max(12, winH - safeBottomEdge)) + 'px';
      popEl.setAttribute('data-caret', '1');
    } else {
      popEl.style.maxHeight = Math.min(520, Math.max(140, winH - 24)) + 'px';
      popEl.style.bottom = '12px';
      popEl.setAttribute('data-caret', '0');
    }
    popEl.style.left = left + 'px';
    const caretX = Math.round(Math.max(22, Math.min(popW - 22, targetCenterX - left)));
    if (popEl.style && typeof popEl.style.setProperty === 'function') {
      popEl.style.setProperty('--pp-caret-x', caretX + 'px');
    }
  }

  function isAntigravityHost(state) {
    return !state || !state.hostKind || state.hostKind === 'antigravity';
  }

  function detectHostIsDark(state) {
    const docEl = document.documentElement;
    const scheme = (docEl && docEl.getAttribute) ? docEl.getAttribute('data-prism-pet-scheme') : '';
    if (scheme === 'dark') return true;
    if (scheme === 'light') return false;
    if (isAntigravityHost(state) && state && state.resolvedTheme && state.resolvedTheme !== 'off') {
      return state.resolvedTheme === 'dark' || state.resolvedTheme === 'forest-dark';
    }
    const bodyCls = (document.body && typeof document.body.className === 'string') ? document.body.className : '';
    if (/\b(vs-dark|hc-black|dark|theme-dark)\b/.test(bodyCls)) return true;
    if (/\b(vs|light|theme-light)\b/.test(bodyCls)) return false;
    if (typeof window.matchMedia === 'function') {
      try { return window.matchMedia('(prefers-color-scheme: dark)').matches; } catch (_) {}
    }
    return false;
  }

  function buildHeaderHTML(state) {
    const muted = Boolean(state && state.isZenMuted);
    const updVer = (state && state.availableUpdateVersion) ? String(state.availableUpdateVersion).trim() : '';
    const updPill = updVer
      ? ('    <button type="button" class="pp-sp-actbtn" data-act="checkUpdate" data-active="1" title="发现新版本 ' + escapeAttr(updVer) + '，点击一键更新">✦ ' + escapeAttr(updVer) + '</button>\n')
      : '';
    const compactBtn = isAntigravityHost(state)
      ? '    <button type="button" class="pp-sp-actbtn" data-act="compact" title="向输入框填入 /compact 压缩上下文">/compact</button>\n'
      : '';
    return [
      '<div class="pp-sp-hdr">',
      '  <div class="pp-sp-tabs">',
      '    <button type="button" class="pp-sp-tab" data-tab="pets" data-on="' + (activeTab === 'pets' ? '1' : '0') + '">🐾 灵宠与剧场</button>',
      '    <button type="button" class="pp-sp-tab" data-tab="style" data-on="' + (activeTab === 'style' ? '1' : '0') + '">🎨 主题与律动</button>',
      '    <button type="button" class="pp-sp-tab" data-tab="stats" data-on="' + (activeTab === 'stats' ? '1' : '0') + '">📊 手账与饰品</button>',
      '  </div>',
      '  <div class="pp-sp-actions">',
      updPill + '    <button type="button" class="pp-sp-actbtn" data-act="toggleMute" data-active="' + (muted ? '1' : '0') + '" title="一键专注/投屏静默 (快捷键 ⌥⇧M)">' + (muted ? '🔇静默中' : '🔔静默') + '</button>',
      compactBtn + '    <button type="button" class="pp-sp-close" data-act="close" title="关闭 (Esc)">✕</button>',
      '  </div>',
      '</div>'
    ].join('\n');
  }

  const CUSTOM_POSES = ['idle', 'walk', 'sleep', 'working', 'reading', 'dragged'];

  function buildPromptText(desc) {
    const subj = (desc || '').trim() || '一只戴圆框眼镜的蓝灰色小猫';
    return 'Generate ONE 3x2 character sprite sheet image for a desktop companion pet: ' + subj + '.\n'
      + '- Layout: EXACT 3 columns x 2 rows grid on a 100% pure solid flat #FFFFFF white background, wide generous margins between all 6 poses, NO grid lines, NO borders, NO text, NO labels, NO shadows.\n'
      + '- Row 1: 1. idle (sitting happily facing slightly right), 2. walk (walking facing RIGHT), 3. sleep (curled up sleeping).\n'
      + '- Row 2: 4. working (typing on tiny laptop), 5. reading (holding tiny open book), 6. dragged (dangled mid-air, surprised face).\n'
      + '- Cute chibi proportions, consistent design & colors across all 6 poses.';
  }

  function buildImporterViewHTML() {
    const hasIdle = Boolean(importerFrames.idle);
    const gridHTML = CUSTOM_POSES.map(function (p) {
      const src = importerFrames[p] || importerFrames.idle || '';
      const flipped = importerFlips[p] ? '1' : '0';
      return '<button type="button" class="pp-imp-cell" data-imp-flip="' + p + '" data-flip="' + flipped + '" title="点击左右翻转 ' + p + '">'
        + (src ? '<img src="' + escapeAttr(src) + '" alt="' + p + '" />' : '<div class="pp-imp-empty">' + p + '</div>')
        + '<span>' + p + (flipped === '1' ? ' ⇄' : '') + '</span></button>';
    }).join('');

    return [
      '<div class="pp-sp-sec">',
      '  <div class="pp-sp-lbl"><span>✨ 新增自定义灵宠（本地零联网 · 可与内置 20 宠混编）</span><button type="button" class="pp-sp-actbtn" data-act="closeImporter">← 返回</button></div>',
      '  <div class="pp-sp-nickrow" style="margin-bottom:6px;">',
      '    <label class="pp-sp-field"><span>名称</span><input type="text" data-input="impName" maxlength="16" placeholder="如：蓝猫少女" value="' + escapeAttr(importerName) + '" /></label>',
      '    <label class="pp-sp-field"><span>描述</span><input type="text" data-input="impDesc" maxlength="40" placeholder="用于生成提示词" value="' + escapeAttr(importerDesc) + '" /></label>',
      '  </div>',
      '  <div style="display:flex;gap:4px;flex-wrap:wrap;">',
      '    <button type="button" class="pp-sp-actbtn" data-act="copyImpPrompt">📋 复制 3×2 提示词</button>',
      '    <button type="button" class="pp-sp-actbtn" style="flex:1;" data-act="pickImpSheet">🖼 导入 3×2 姿势表</button>',
      '    <button type="button" class="pp-sp-actbtn" style="flex:1;" data-act="pickImpMulti">🧩 导入 1–6 张散图</button>',
      '  </div>',
      '  <input type="file" id="pp-imp-file-sheet" accept="image/png,image/jpeg,image/webp" style="display:none;" />',
      '  <input type="file" id="pp-imp-file-multi" accept="image/png,image/jpeg,image/webp" multiple style="display:none;" />',
      '</div>',
      '<div class="pp-sp-sec">',
      '  <div class="pp-sp-lbl"><span>6 姿势明/暗底预览（点击任意格左右翻转）</span><span>200×200</span></div>',
      '  <div class="pp-imp-grid">' + gridHTML + '</div>',
      '  <div style="font-size:10px;color:var(--pp-pop-muted);margin-top:6px;">' + escapeAttr(importerBusy ? '正在抠图切图，请稍候…' : importerStatus) + '</div>',
      '  <div style="display:flex;justify-content:flex-end;gap:5px;margin-top:7px;">',
      '    <button type="button" class="pp-sp-actbtn" data-act="closeImporter">取消</button>',
      '    <button type="button" class="pp-sp-actbtn" data-active="' + (hasIdle ? '1' : '0') + '" ' + (hasIdle && !importerBusy ? '' : 'disabled') + ' data-act="saveImpPet">保存并加入编队</button>',
      '  </div>',
      '</div>'
    ].join('\n');
  }

  function clearImporterTimeout() {
    if (importerTimeoutId !== null) {
      clearTimeout(importerTimeoutId);
      importerTimeoutId = null;
    }
  }

  function startImporterTimeout() {
    clearImporterTimeout();
    importerTimeoutId = setTimeout(function () {
      importerTimeoutId = null;
      if (importerBusy) {
        importerBusy = false;
        importerStatus = '抠图超时，请换一张尺寸更小的 PNG/JPG/WebP 重试。';
        if (popEl && importerOpen) renderContent(RT.getState());
      }
    }, 10000);
  }

  function downscaleFileToDataURI(file, maxSide, cb) {
    const reader = new FileReader();
    reader.onload = function () {
      const rawUrl = String(reader.result || '');
      if (typeof Image !== 'function' || typeof document.createElement !== 'function') {
        cb(rawUrl);
        return;
      }
      const img = new Image();
      img.onload = function () {
        const w = img.naturalWidth || img.width || 0;
        const h = img.naturalHeight || img.height || 0;
        if (!w || !h) {
          cb(rawUrl);
          return;
        }
        const needsResize = Math.max(w, h) > maxSide;
        const needsCompress = rawUrl.length > 350000;
        if (!needsResize && !needsCompress) {
          cb(rawUrl);
          return;
        }
        const scale = needsResize ? (maxSide / Math.max(w, h)) : 1;
        const canvas = document.createElement('canvas');
        canvas.width = Math.max(1, Math.round(w * scale));
        canvas.height = Math.max(1, Math.round(h * scale));
        const ctx = canvas.getContext('2d');
        ctx.drawImage(img, 0, 0, canvas.width, canvas.height);
        try {
          const webp = canvas.toDataURL('image/webp', 0.90);
          if (webp && webp.indexOf('data:image/webp') === 0) {
            cb(webp);
            return;
          }
        } catch (_) {}
        try { cb(canvas.toDataURL('image/png')); } catch (_) { cb(rawUrl); }
      };
      img.onerror = function () { cb(rawUrl); };
      img.src = rawUrl;
    };
    reader.readAsDataURL(file);
  }

  function wireImporterFileInputs() {
    if (!popEl) return;
    const sheetInp = popEl.querySelector('#pp-imp-file-sheet');
    if (sheetInp) {
      sheetInp.addEventListener('change', function () {
        const f = sheetInp.files && sheetInp.files[0];
        if (!f) return;
        importerBusy = true;
        importerStatus = '正在抠图切图…';
        startImporterTimeout();
        renderContent(RT.getState());
        downscaleFileToDataURI(f, 960, function (uri) {
          RT.emitToNative({ type: 'previewCustomImport', mode: 'sheet', images: [uri] });
        });
      });
    }
    const multiInp = popEl.querySelector('#pp-imp-file-multi');
    if (multiInp) {
      multiInp.addEventListener('change', function () {
        const files = multiInp.files ? Array.prototype.slice.call(multiInp.files, 0, 6) : [];
        if (!files.length) return;
        importerBusy = true;
        importerStatus = '正在处理散图…';
        startImporterTimeout();
        renderContent(RT.getState());
        const out = new Array(files.length);
        let done = 0;
        files.forEach(function (f, idx) {
          downscaleFileToDataURI(f, 480, function (uri) {
            out[idx] = uri;
            done += 1;
            if (done === files.length) {
              RT.emitToNative({ type: 'previewCustomImport', mode: 'multi', images: out });
            }
          });
        });
      });
    }
  }

  function buildPetsTabHTML(state) {
    if (importerOpen) {
      return buildImporterViewHTML();
    }
    const comps = Array.isArray(state.companions) ? state.companions : [];
    const customSkins = Array.isArray(state.customSkins) ? state.customSkins : [];
    const mainCustomId = state.mainCustomPetId || '';
    const customComps = Array.isArray(state.customCompanions) ? state.customCompanions : [];
    const nickTarget = editingNickSpecies || state.species || 'nyx';
    const customMeta = customSkins.find(function (c) { return c.id === nickTarget; });
    const nickTargetMeta = customMeta
      ? { id: customMeta.id, icon: '🧩', name: customMeta.name }
      : (SPECIES_LIST.find(function (x) { return x.id === nickTarget; }) || SPECIES_LIST[0]);
    const curNickVal = (state.petNicknames && state.petNicknames[nickTarget])
      || (state.resolvedNicknames && state.resolvedNicknames[nickTarget]) || '';

    const petsHTML = SPECIES_LIST.map(function (sp) {
      const isMain = !mainCustomId && state.species === sp.id;
      const compIdx = comps.indexOf(sp.id);
      const role = isMain ? 'main' : (compIdx >= 0 ? 'comp' : 'none');
      const badge = isMain ? '<span class="pp-sp-badge">主</span>' : (compIdx >= 0 ? ('<span class="pp-sp-badge">伴' + (compIdx + 1) + '</span>') : '');
      const displayLabel = (state.petNicknames && state.petNicknames[sp.id]) ? state.petNicknames[sp.id] : sp.name;
      return '<button type="button" class="pp-sp-pet" data-pet-id="' + sp.id + '" data-role="' + role + '" title="' + escapeAttr(sp.name) + '">'
        + badge + '<span class="pp-ico">' + sp.icon + '</span><span>' + escapeAttr(displayLabel.slice(0, 4)) + '</span></button>';
    }).join('');

    const customListHTML = customSkins.length > 0
      ? ('<div class="pp-cp-list">' + customSkins.map(function (cs) {
          const isMain = mainCustomId === cs.id;
          const isComp = customComps.indexOf(cs.id) >= 0;
          const role = isMain ? 'main' : (isComp ? 'comp' : 'none');
          const tag = isMain ? '<span class="pp-cp-tag">主</span>' : (isComp ? '<span class="pp-cp-tag">伴</span>' : '');
          const thumb = cs.preview ? '<img class="pp-cp-thumb" src="' + escapeAttr(cs.preview) + '" alt="" />' : '<span class="pp-cp-thumb" style="display:flex;align-items:center;justify-content:center;">🧩</span>';
          if (renamingCustomId === cs.id) {
            return '<div class="pp-cp-card" data-role="' + role + '">' + thumb
              + '<input type="text" data-input="renameCustom" data-custom-id="' + escapeAttr(cs.id) + '" maxlength="16" value="' + escapeAttr(cs.name) + '" style="width:76px;border:none;outline:none;background:transparent;color:var(--pp-pop-fg);font-size:10.5px;font-weight:600;" />'
              + '<button type="button" class="pp-cp-mini" data-act="cancelRenameCustom" title="取消">✕</button></div>';
          }
          return '<div class="pp-cp-card" data-role="' + role + '" data-custom-pet-id="' + escapeAttr(cs.id) + '">'
            + thumb + '<span class="pp-cp-name">' + escapeAttr(cs.name) + '</span>' + tag
            + '<button type="button" class="pp-cp-mini" data-rename-custom="' + escapeAttr(cs.id) + '" title="重命名">✎</button>'
            + '<button type="button" class="pp-cp-mini" data-del-custom="' + escapeAttr(cs.id) + '" title="删除">🗑</button></div>';
        }).join('') + '</div>')
      : '<div style="font-size:10px;color:var(--pp-pop-muted);padding:3px 2px;">还没有自定义灵宠，点右上角导入一张 3×2 图或散图即可与内置 20 只自由混编。</div>';

    return [
      '<div class="pp-sp-sec">',
      '  <div class="pp-sp-lbl"><span>专属称呼（回车自动保存 · 双击框内灵宠可召集开小会）</span></div>',
      '  <div class="pp-sp-nickrow">',
      '    <label class="pp-sp-field"><span>它叫我</span><input type="text" data-input="ownerName" maxlength="16" placeholder="如：小明" value="' + escapeAttr(state.ownerName || '') + '" /></label>',
      '    <label class="pp-sp-field"><span>' + nickTargetMeta.icon + ' 昵称</span><input type="text" data-input="petNick" data-sp="' + nickTarget + '" maxlength="12" placeholder="如：皮卡丘" value="' + escapeAttr(curNickVal) + '" /></label>',
      '  </div>',
      '</div>',

      '<div class="pp-sp-sec">',
      '  <div class="pp-sp-lbl">',
      '    <span>全图鉴（已上场 ' + (1 + comps.length + customComps.length) + ' 只 · 可直接拖拽摆位）</span>',
      '    <span class="pp-sp-tabs" style="padding:1.5px;">',
      '      <button type="button" class="pp-sp-tab" style="padding:2px 6px;font-size:10.5px;" data-pick-mode="main" data-on="' + (pickMode === 'main' ? '1' : '0') + '">👑 选主宠</button>',
      '      <button type="button" class="pp-sp-tab" style="padding:2px 6px;font-size:10.5px;" data-pick-mode="companion" data-on="' + (pickMode === 'companion' ? '1' : '0') + '">➕ 多选伙伴(' + (comps.length + customComps.length) + ')</button>',
      '    </span>',
      '  </div>',
      '  <div class="pp-sp-grid10">' + petsHTML + '</div>',
      '  <div style="display:flex;gap:4px;margin-top:5px;">',
      '    <button type="button" class="pp-sp-actbtn" style="flex:1;" data-act="selectAllPets">🌟 全员上场</button>',
      '    <button type="button" class="pp-sp-actbtn" style="flex:1;" data-act="clearComps">🐾 仅留主宠</button>',
      '    <button type="button" class="pp-sp-actbtn" style="flex:1.25;color:var(--pp-pop-fg);font-weight:600;" data-act="squadParty">📢 召集全员开小会</button>',
      '  </div>',
      '  <div style="margin-top:5px;">',
      segButtonsHTML('squadFormation', state.squadFormation || 'topPlayground', [
        { v: 'topPlayground', t: '栖息A：框顶自由乐园' },
        { v: 'aroundBox', t: '栖息B：环框立体扒框' },
        { v: 'classicPlayhead', t: '栖息C：经典进度滑块' }
      ]),
      '  </div>',
      '</div>',

      '<div class="pp-sp-sec">',
      '  <div class="pp-sp-lbl"><span>✨ 我的自定义灵宠（独立伙伴 · 支持改名与混编）</span><button type="button" class="pp-sp-actbtn" style="padding:1.5px 6px;font-size:10px;" data-act="openImporter">＋ 新增自定义</button></div>',
      customListHTML,
      '</div>',

      '<div class="pp-sp-sec">',
      '  <div class="pp-sp-lbl"><span>显示载体 &amp; 体型尺寸</span></div>',
      '  <div class="pp-sp-row2">',
      segButtonsHTML('carrierMode', state.carrierMode || 'relay', [
        { v: 'relay', t: '双端接力' },
        { v: 'inDialogOnly', t: '仅框内' },
        { v: 'desktopOnly', t: '仅桌面' }
      ]),
      segButtonsHTML('petScale', state.petScale || 3, [
        { v: '2', t: '小' },
        { v: '3', t: '标准' },
        { v: '4', t: '大' }
      ]),
      '  </div>',
      '</div>',

      '<div class="pp-sp-sec">',
      '  <div class="pp-sp-lbl"><span>灵宠剧场与互动开关</span></div>',
      togglesGridHTML(state, PET_TOGGLES),
      '</div>'
    ].join('\n');
  }

  function buildStyleTabHTML(state) {
    const curIconSp = state.iconSpecies || 'followMain';
    const curMainObj = SPECIES_LIST.find(function (s) { return s.id === state.species; }) || SPECIES_LIST[0];
    const crownOn = (state.iconCrown === undefined) ? true : Boolean(state.iconCrown);
    const dockOn = Boolean(state.showDockIcon);
    const previewImgHTML = state.appIconPreview
      ? '<img class="pp-kc-thumb" src="' + escapeAttr(state.appIconPreview) + '" alt="" />'
      : '<div class="pp-kc-thumb" style="background:color-mix(in srgb,var(--foreground,#888) 10%,transparent);"></div>';
    const iconPetChipsHTML = SPECIES_LIST.map(function (sp) {
      const nick = (state.petNicknames && state.petNicknames[sp.id]) || sp.name;
      const isSel = (curIconSp === sp.id);
      return '<button type="button" class="pp-kc-chip" data-patch-key="iconSpecies" data-patch-val="' + sp.id + '" data-on="' + (isSel ? '1' : '0') + '" title="' + escapeAttr('锁定键帽图标为：' + sp.name + (nick !== sp.name ? (' · ' + nick) : '')) + '">' + sp.icon + '</button>';
    }).join('');

    const isAgy = isAntigravityHost(state);
    const themeSection = isAgy ? [
      '<div class="pp-sp-sec">',
      '  <div class="pp-sp-lbl"><span>护眼静态主题配色 &amp; 点缀色（全五套浮层对比度已校准）</span></div>',
      '  <div style="display:flex;flex-direction:column;gap:4px;">',
      segButtonsHTML('themeMode', state.themeMode || 'auto', [
        { v: 'auto', t: '自动' },
        { v: 'warmDark', t: '暖灰暗' },
        { v: 'alabasterLight', t: '暖白' },
        { v: 'parchment', t: '📜纸质' },
        { v: 'forestDark', t: '🌲暗森绿' },
        { v: 'forestLight', t: '🌿浅林绿' },
        { v: 'off', t: '原生' }
      ]),
      segButtonsHTML('accentTone', state.accentTone || 'iris', [
        { v: 'iris', t: '鸢尾紫' },
        { v: 'amber', t: '暖琥珀' },
        { v: 'cobalt', t: '钴蓝' },
        { v: 'emerald', t: '翡翠绿' }
      ]),
      '  </div>',
      '</div>'
    ].join('\n') : '';
    const visibleStyleToggles = isAgy
      ? STYLE_HUD_TOGGLES
      : STYLE_HUD_TOGGLES.filter(function (t) { return t.key !== 'deepThemeCards' && t.key !== 'showFooterHUD'; });

    const availStyles = Array.isArray(state.availableArtStyles) ? state.availableArtStyles : ['storybook', 'mochi', 'bot', 'mech'];
    const curArtStyle = state.artStyle || 'storybook';
    const customSkins = Array.isArray(state.customSkins) ? state.customSkins : [];
    void customSkins;
    const builtInStyleDefs = [
      { id: 'storybook', t: '📖绘本' },
      { id: 'mochi',     t: '🍡软团子' },
      { id: 'bot',       t: '🤖胶囊机' },
      { id: 'mech',      t: '🦾合金机' },
      { id: 'pastel',    t: '🖍油画棒' },
      { id: 'ink',       t: '🖌水墨' },
      { id: 'sketch',    t: '✏️速写' }
    ];
    const artStyleBtnsHTML = builtInStyleDefs.map(function (st) {
      const ok = availStyles.indexOf(st.id) >= 0;
      const on = (state.detailTier || 'hd') === 'hd' && curArtStyle === st.id;
      return '<button type="button" data-patch-key="artStyle" data-patch-val="' + st.id + '" data-on="' + (on ? '1' : '0') + '"'
        + (ok ? '' : ' disabled title="素材待补全"') + '>' + st.t + (ok ? '' : '·待') + '</button>';
    }).join('');
    const customSkinBtnsHTML = '';
    void customSkinBtnsHTML;

    return [
      themeSection,

      '<div class="pp-sp-sec">',
      '  <div class="pp-sp-lbl"><span>Mac 应用图标（CNC 机械键帽 · 同步菜单栏 / 启动台 / 程序坞）</span><button type="button" class="pp-sp-actbtn" style="padding:1.5px 6px;font-size:10px;" data-patch-key="iconSpecies" data-patch-val="followMain" data-active="' + (curIconSp === 'followMain' ? '1' : '0') + '">✨ 跟随主宠(' + escapeAttr(curMainObj.name) + ')</button></div>',
      '  <div class="pp-kc-row">',
      '    ' + previewImgHTML,
      '    <div class="pp-kc-ctrl">',
      '      <div class="pp-kc-top">',
      segButtonsHTML('iconStyle', state.iconStyle || 'dark', [
        { v: 'dark', t: '暗曜黑 CNC' },
        { v: 'light', t: '复古银白 PBT' },
        { v: 'auto', t: '跟随主题' }
      ]),
      '        <button type="button" class="pp-sp-actbtn" data-toggle-key="iconCrown" data-active="' + (crownOn ? '1' : '0') + '" title="在键帽像素宠头顶微刻黄金皇冠">👑皇冠</button>',
      '        <button type="button" class="pp-sp-actbtn" data-toggle-key="showDockIcon" data-active="' + (dockOn ? '1' : '0') + '" title="在底部程序坞(Dock)实时展示3D机械键帽图标">🖥Dock</button>',
      '      </div>',
      '      <div class="pp-kc-pets">' + iconPetChipsHTML + '</div>',
      '    </div>',
      '  </div>',
      '</div>',

      '<div class="pp-sp-sec">',
      '  <div class="pp-sp-lbl"><span>3 档真像素精细度</span></div>',
      segButtonsHTML('detailTier', state.detailTier || 'hd', [
        { v: 'pixel16', t: '16×16 真点阵' },
        { v: 'pixel32', t: '32×28 精致像素' },
        { v: 'hd', t: '160px 精绘插画' }
      ]),
      '</div>',

      '<div class="pp-sp-sec">',
      '  <div class="pp-sp-lbl"><span>高清画风（WebP 懒加载 · 内置 20 宠）</span></div>',
      '  <div class="pp-sp-seg pp-sp-seg-4">' + artStyleBtnsHTML + '</div>',
      '</div>',

      '<div class="pp-sp-sec">',
      '  <div class="pp-sp-lbl"><span>器乐级视觉与原声打字钢琴（停手 0.6s 停画 · 3s 休眠音频时钟）</span></div>',
      '  <div style="display:flex;flex-direction:column;gap:4px;">',
      segButtonsHTML('musicVisualizer', state.musicVisualizer || 'off', [
        { v: 'off', t: '律动：关 (0功耗)' },
        { v: 'soundwave', t: 'Hi-Fi 峰值音波谱' },
        { v: 'piano', t: '真实灰影三角琴' }
      ]),
      segButtonsHTML('pianoSoundMode', state.pianoSoundMode || (state.pianoSound ? 'grand' : 'off'), [
        { v: 'off', t: '🔇 琴音：静音' },
        { v: 'grand', t: '🎹 原声真三角琴' },
        { v: 'felt', t: '🎐 治愈暖毡八音盒' }
      ]),
      '  </div>',
      '</div>',

      '<div class="pp-sp-sec">',
      '  <div class="pp-sp-lbl"><span>环形进度、专注静默与系统省电开关</span></div>',
      togglesGridHTML(state, visibleStyleToggles),
      '</div>'
    ].join('\n');
  }

  function buildStatsTabHTML(state) {
    const st = state.statsSummary || {};
    const cur = st[statsRange] || { duration: '0秒', keys: 0, chars: 0, billableTok: '0', outTok: '0', cacheTok: '0', turns: 0 };
    const hours24 = Array.isArray(st.hours24) ? st.hours24 : [];
    const days7 = Array.isArray(st.days7) ? st.days7 : [];
    const mTheme = (state.milestoneTheme === 'bookstack') ? 'bookstack' : 'botanical';
    const isBook = (mTheme === 'bookstack');
    const streakDays = Math.max(1, Number(st.streakDays || 1));
    const milestones = Array.isArray(st.milestones) ? st.milestones : [
      { id: 'clover', icon: isBook ? '📖' : '🌱', name: isBook ? '开卷' : '萌芽', desc: '每日 0 点刷新 · 陪伴起步', unlocked: true, progress: 100 },
      { id: 'ribbon', icon: isBook ? '📕' : '🍀', name: isBook ? '叠册' : '长叶', desc: '专注满 15 分钟 且（敲键 150 次 或 6 轮对话）', unlocked: false, progress: 0 },
      { id: 'note',   icon: isBook ? '📚' : '🌷', name: isBook ? '书签' : '含苞', desc: '专注满 1 小时 且（敲键 500 次 或 18 轮对话）', unlocked: false, progress: 0 },
      { id: 'bloom',  icon: isBook ? '📚' : '🌸', name: isBook ? '笃学' : '开花', desc: '专注满 2 小时 且（敲键 1,200 次 或 32 轮对话）', unlocked: false, progress: 0 },
      { id: 'crown',  icon: isBook ? '👑' : '💐', name: isBook ? '书山' : '繁花', desc: '专注满 3.5 小时 且（敲键 2,200 次 或 50 轮对话）· 皇冠加冕', unlocked: false, progress: 0 }
    ];

    const themeMeta = isBook
      ? { clover: ['📖', '开卷'], ribbon: ['📕', '叠册'], note: ['📚', '书签'], bloom: ['📚', '笃学'], crown: ['👑', '书山'] }
      : { clover: ['🌱', '萌芽'], ribbon: ['🍀', '长叶'], note: ['🌷', '含苞'], bloom: ['🌸', '开花'], crown: ['💐', '繁花'] };
    const msGridHTML = milestones.filter(function (m) { return Boolean(themeMeta[m.id]); }).map(function (m) {
      const unl = Boolean(m.unlocked);
      const pair = themeMeta[m.id];
      return '<div class="pp-ms-item" data-unlocked="' + (unl ? '1' : '0') + '" title="' + escapeAttr(pair[1] + '：' + m.desc) + '">'
        + '<span class="pp-ms-ico">' + pair[0] + '</span>'
        + '<span>' + escapeAttr(pair[1]) + '</span>'
        + '<span class="pp-ms-st">' + (unl ? '✓ 已解锁' : ((m.progress || 0) + '%')) + '</span>'
        + '</div>';
    }).join('');

    let maxH = 1;
    for (let i = 0; i < hours24.length; i++) {
      const score = (hours24[i].tok || 0) + (hours24[i].keys || 0) * 40;
      if (score > maxH) maxH = score;
    }
    const bars24HTML = hours24.map(function (item) {
      const score = (item.tok || 0) + (item.keys || 0) * 40;
      const isEmpty = score <= 0;
      const hPct = isEmpty ? 5 : Math.max(8, Math.round((score / maxH) * 100));
      return '<div class="pp-st-bcol" title="' + item.h + ':00 · 专注 ' + (item.min || 0) + ' 分钟 · 敲键 ' + (item.keys || 0) + '">'
        + '<div class="pp-st-bar"' + (isEmpty ? ' data-empty="1"' : '') + ' style="height:' + hPct + '%"></div></div>';
    }).join('');
    const xaxis24HTML = hours24.map(function (item) {
      const showLbl = (item.h % 4 === 0 || item.h === 23);
      return '<span class="pp-st-xcell pp-st-xlbl">' + (showLbl ? item.h : '') + '</span>';
    }).join('');

    let maxD = 1;
    for (let j = 0; j < days7.length; j++) {
      const sc = (days7[j].tok || 0) + (days7[j].keys || 0) * 40;
      if (sc > maxD) maxD = sc;
    }
    const bars7HTML = days7.map(function (item) {
      const sc = (item.tok || 0) + (item.keys || 0) * 40;
      const isEmpty = sc <= 0;
      const hPct = isEmpty ? 5 : Math.max(8, Math.round((sc / maxD) * 100));
      return '<div class="pp-st-bcol" title="' + item.d + ' · 专注 ' + (item.min || 0) + ' 分钟 · 敲键 ' + (item.keys || 0) + '">'
        + '<div class="pp-st-bar"' + (isEmpty ? ' data-empty="1"' : '') + ' style="height:' + hPct + '%"></div></div>';
    }).join('');
    const xaxis7HTML = days7.map(function (item) {
      return '<span class="pp-st-xcell pp-st-xlbl">' + item.d + '</span>';
    }).join('');

    const owner = (state.ownerName || '').trim() || '你';
    const mainNick = (state.petNicknames && state.petNicknames[state.species])
      || (state.resolvedNicknames && state.resolvedNicknames[state.species]) || '灵宠';
    const gq = state.geminiQuota || null;
    let quotaCardsHTML = '';
    if (gq && typeof gq.fiveHourRemainingPct === 'number') {
      const p5 = Math.max(0, Math.min(100, gq.fiveHourRemainingPct));
      const pw = typeof gq.weeklyRemainingPct === 'number' ? Math.max(0, Math.min(100, gq.weeklyRemainingPct)) : null;
      quotaCardsHTML = '<div class="pp-gq-row">'
        + '<div class="pp-gq-card">'
        + '  <div class="pp-gq-top"><span>✦ Gemini 5h 余量</span><b>' + p5 + '%</b></div>'
        + '  <div class="pp-gq-track"><div class="pp-gq-fill" style="width:' + p5 + '%;' + (p5 <= 20 ? 'background:#F59E0B;' : '') + '"></div></div>'
        + '  <div class="pp-gq-rst">' + escapeAttr(gq.fiveHourResetLabel || '官方 5 小时滚动配额') + '</div>'
        + '</div>'
        + (pw !== null ? (
          '<div class="pp-gq-card">'
          + '  <div class="pp-gq-top"><span>✦ Gemini 周余量</span><b>' + pw + '%</b></div>'
          + '  <div class="pp-gq-track"><div class="pp-gq-fill" style="width:' + pw + '%;' + (pw <= 20 ? 'background:#F59E0B;' : '') + '"></div></div>'
          + '  <div class="pp-gq-rst">' + escapeAttr(gq.weeklyResetLabel || '官方 7 天滚动配额') + '</div>'
          + '</div>'
        ) : '')
        + '</div>';
    }

    const hasLocalTokens = (cur.hasLocalTokenData !== undefined)
      ? Boolean(cur.hasLocalTokenData)
      : ((cur.rawTok || 0) > 0 || (cur.cacheTok && cur.cacheTok !== '0'));
    const hasActivity = ((cur.keys || 0) > 0 || (cur.turns || 0) > 0 || (cur.activeSec || 0) > 0);
    const showMissingTokenHint = isAntigravityHost(state) && !hasLocalTokens && hasActivity;
    const tokMainText = (!hasLocalTokens && (!isAntigravityHost(state) || hasActivity)) ? '—' : cur.billableTok;
    const tokSubText = showMissingTokenHint
      ? '仅统计本机 Antigravity 会话'
      : (!isAntigravityHost(state) ? '当前宿主不读取 Token' : ('其中模型输出 ' + cur.outTok + ' tok'));
    const cacheMainText = (!hasLocalTokens && (!isAntigravityHost(state) || hasActivity)) ? '—' : cur.cacheTok;

    return [
      '<div class="pp-sp-sec">',
      '  <div class="pp-sp-lbl"><span>👑 里程碑装扮（0点刷新 · 23–05点亮灯）</span><span class="pp-sp-lbl-nowrap" style="opacity:.86;font-weight:600">🔥 连续 ' + streakDays + ' 天</span></div>',
      '  <div style="margin-bottom:5px">' + segButtonsHTML('milestoneTheme', mTheme, MILESTONE_THEME_ITEMS) + '</div>',
      segButtonsHTML('accessoryMode', state.accessoryMode || 'auto', milestoneItemsForTheme(mTheme), 'pp-sp-seg-4'),
      '  <div class="pp-ms-grid">' + msGridHTML + '</div>',
      '</div>',

      '<div class="pp-sp-sec">',
      quotaCardsHTML,
      '  <div class="pp-sp-seg">',
      ['hour:本小时', 'day:今日', 'week:近7天', 'month:本月', 'year:本年'].map(function (pair) {
        const p = pair.split(':');
        return '<button type="button" data-stats-range="' + p[0] + '" data-on="' + (statsRange === p[0] ? '1' : '0') + '">' + p[1] + '</button>';
      }).join(''),
      '  </div>',
      '  <div class="pp-st-kpis">',
      '    <div class="pp-st-card"><div class="pp-st-k">⏱ 专注工作陪伴</div><div class="pp-st-v">' + cur.duration + '</div><div class="pp-st-sub">5分钟活跃心跳自动折叠</div></div>',
      '    <div class="pp-st-card"><div class="pp-st-k">⌨️ 敲击键盘 / 净打字</div><div class="pp-st-v">' + (cur.keys || 0) + ' <span style="font-size:11px;font-weight:450;">次</span></div><div class="pp-st-sub">净输入约 ' + (cur.chars || 0) + ' 键（零文本留存）</div></div>',
      '    <div class="pp-st-card"><div class="pp-st-k">✦ 新增消耗 Token</div><div class="pp-st-v">' + tokMainText + '</div><div class="pp-st-sub">' + tokSubText + '</div></div>',
      '    <div class="pp-st-card"><div class="pp-st-k">⚡ KV 缓存命中复用</div><div class="pp-st-v">' + cacheMainText + '</div><div class="pp-st-sub">共完成 ' + (cur.turns || 0) + ' 轮对话</div></div>',
      '  </div>',
      '  <div class="pp-st-chart">',
      '    <div class="pp-sp-lbl"><span>今日 24 小时节奏分布</span><span>近7天：' + days7.map(function (d) { return d.d.slice(3); }).join('/') + '</span></div>',
      '    <div class="pp-st-bars">' + bars24HTML + '</div>',
      '    <div class="pp-st-xaxis">' + xaxis24HTML + '</div>',
      '  </div>',
      '  <div class="pp-st-chart">',
      '    <div class="pp-sp-lbl"><span>近 7 天活跃趋势</span><span>0轮询 · 顺风车统计</span></div>',
      '    <div class="pp-st-bars">' + bars7HTML + '</div>',
      '    <div class="pp-st-xaxis">' + xaxis7HTML + '</div>',
      '  </div>',
      '  <div class="pp-st-foot">',
      '    <span>🐾 ' + escapeAttr(mainNick) + '今年已累计陪伴 ' + escapeAttr(owner) + ' <b>' + (st.activeDaysYear || 1) + '</b> 天</span>',
      '    <button type="button" class="pp-sp-actbtn" data-act="refreshStats">刷新</button>',
      '  </div>',
      '</div>'
    ].join('\n');
  }

  function commitInputElement(inp) {
    if (!inp) return;
    const kind = inp.getAttribute('data-input');
    if (kind === 'ownerName') {
      sendPatch({ ownerName: inp.value.trim() });
    } else if (kind === 'petNick') {
      const sp = inp.getAttribute('data-sp');
      if (sp) sendPatch({ nicknameSpecies: sp, nicknameValue: inp.value.trim() });
    } else if (kind === 'renameCustom') {
      const id = inp.getAttribute('data-custom-id');
      const val = inp.value.trim();
      renamingCustomId = null;
      if (id && val) {
        RT.emitToNative({ type: 'renameCustomPet', id: id, name: val });
      }
      renderContent(RT.getState());
    } else if (kind === 'impName') {
      importerName = inp.value;
    } else if (kind === 'impDesc') {
      importerDesc = inp.value;
    }
  }

  function renderContent(state) {
    if (!popEl || !state) return;
    if (document.activeElement && popEl.contains(document.activeElement) && document.activeElement.tagName === 'INPUT') {
      return;
    }
    const prevBody = popEl.querySelector ? popEl.querySelector('.pp-sp-body') : null;
    const prevScrollTop = prevBody ? (prevBody.scrollTop || 0) : 0;
    popEl.setAttribute('data-scheme', detectHostIsDark(state) ? 'dark' : 'light');
    popEl.style.setProperty('--pp-accent', state.accentHex || '#7C3AED');
    let bodyHTML;
    if (activeTab === 'style') bodyHTML = buildStyleTabHTML(state);
    else if (activeTab === 'stats') bodyHTML = buildStatsTabHTML(state);
    else bodyHTML = buildPetsTabHTML(state);

    popEl.innerHTML = buildHeaderHTML(state)
      + '<div class="pp-sp-body">' + bodyHTML + '</div>'
      + '<div class="pp-sp-caret" aria-hidden="true"></div>';
    if (prevScrollTop > 0 && popEl.querySelector) {
      const nextBody = popEl.querySelector('.pp-sp-body');
      if (nextBody) nextBody.scrollTop = prevScrollTop;
    }
    if (importerOpen) wireImporterFileInputs();

    const inputs = popEl.querySelectorAll('input[data-input]');
    for (let i = 0; i < inputs.length; i++) {
      (function (inputEl) {
        const initialVal = inputEl.value;
        let committed = false;
        inputEl.addEventListener('change', function () {
          committed = true;
          commitInputElement(inputEl);
        });
        inputEl.addEventListener('keydown', function (e) {
          e.stopPropagation();
          if (e.key === 'Enter' && !e.isComposing && e.keyCode !== 229) {
            e.preventDefault();
            committed = false;
            inputEl.blur();
            if (!committed && inputEl.value !== initialVal) {
              commitInputElement(inputEl);
            }
          }
        });
      })(inputs[i]);
    }
  }

  function openPopover(anchorEl) {
    const state = RT.getState();
    if (!state) return;
    ensureStyle();
    captureAnchor(anchorEl || null);
    if (!editingNickSpecies) editingNickSpecies = state.species || 'nyx';

    if (!popEl) {
      popEl = document.createElement('div');
      popEl.id = POP_ID;
      popEl.addEventListener('mousedown', function (e) { e.stopPropagation(); });
      popEl.addEventListener('pointerdown', function (e) { e.stopPropagation(); });
      popEl.addEventListener('click', function (e) {
        const rawTarget = (e.target && e.target.nodeType === 1) ? e.target : (e.target ? e.target.parentElement : null);
        if (rawTarget && rawTarget.tagName === 'INPUT') return;
        const customCard = (rawTarget && rawTarget.closest) ? rawTarget.closest('.pp-cp-card') : null;
        if (customCard && (!rawTarget.closest('button'))) {
          const cid = customCard.getAttribute('data-custom-pet-id');
          if (cid) {
            e.preventDefault();
            e.stopPropagation();
            editingNickSpecies = cid;
            if (pickMode === 'companion') {
              sendPatch({ toggleCustomCompanion: cid });
            } else {
              sendPatch({ selectCustomMain: cid });
            }
            return;
          }
        }
        const btn = (rawTarget && rawTarget.closest) ? rawTarget.closest('button') : null;
        if (!btn) return;
        e.preventDefault();
        e.stopPropagation();

        const tab = btn.getAttribute('data-tab');
        if (tab) {
          activeTab = tab;
          importerOpen = false;
          if (tab === 'stats') RT.emitToNative({ type: 'requestStats', force: false });
          renderContent(RT.getState());
          return;
        }

        const pm = btn.getAttribute('data-pick-mode');
        if (pm) {
          pickMode = pm;
          renderContent(RT.getState());
          return;
        }

        const sr = btn.getAttribute('data-stats-range');
        if (sr) {
          statsRange = sr;
          renderContent(RT.getState());
          return;
        }

        const act = btn.getAttribute('data-act');
        if (act === 'close') { closePopover(); return; }
        if (act === 'checkUpdate') { closePopover(); RT.emitToNative({ type: 'checkForUpdates' }); return; }
        if (act === 'openCustomImporter' || act === 'openImporter') {
          activeTab = 'pets';
          importerOpen = true;
          importerFrames = {};
          importerFlips = {};
          clearImporterTimeout();
          importerBusy = false;
          importerStatus = '选 1 张 3×2 姿势表自动切图，或选 1–6 张散图（仅 1 张也可）。';
          renderContent(RT.getState());
          return;
        }
        if (act === 'closeImporter') {
          importerOpen = false;
          renderContent(RT.getState());
          return;
        }
        if (act === 'copyImpPrompt') {
          const txt = buildPromptText(importerDesc);
          if (navigator.clipboard && navigator.clipboard.writeText) {
            navigator.clipboard.writeText(txt).catch(function () {});
          }
          importerStatus = '已复制 3×2 标准生图提示词 ✓ 直接粘贴到豆包/即梦/Gemini 即可。';
          renderContent(RT.getState());
          return;
        }
        if (act === 'pickImpSheet') {
          const f = popEl && popEl.querySelector('#pp-imp-file-sheet');
          if (f) f.click();
          return;
        }
        if (act === 'pickImpMulti') {
          const f = popEl && popEl.querySelector('#pp-imp-file-multi');
          if (f) f.click();
          return;
        }
        if (act === 'saveImpPet') {
          if (!importerFrames.idle) return;
          const flipsArr = Object.keys(importerFlips).filter(function (k) { return Boolean(importerFlips[k]); });
          RT.emitToNative({
            type: 'saveCustomImport',
            name: (importerName || '').trim() || '自定义灵宠',
            frames: importerFrames,
            flips: flipsArr
          });
          importerOpen = false;
          importerName = '';
          importerDesc = '';
          importerFrames = {};
          importerFlips = {};
          renderContent(RT.getState());
          return;
        }
        if (act === 'cancelRenameCustom') {
          renamingCustomId = null;
          renderContent(RT.getState());
          return;
        }
        const renameId = btn.getAttribute('data-rename-custom');
        if (renameId) {
          renamingCustomId = renameId;
          renderContent(RT.getState());
          const ri = popEl && popEl.querySelector('input[data-input="renameCustom"]');
          if (ri && ri.focus) ri.focus();
          return;
        }
        const delId = btn.getAttribute('data-del-custom');
        if (delId) {
          RT.emitToNative({ type: 'deleteCustomPet', id: delId });
          return;
        }
        const flipPose = btn.getAttribute('data-imp-flip');
        if (flipPose) {
          importerFlips[flipPose] = !importerFlips[flipPose];
          renderContent(RT.getState());
          return;
        }
        if (act === 'compact') {
          closePopover();
          const res = RT.insertCompactToComposer(function (finalRes) {
            if (finalRes === 'executed') {
              RT.dispatchHookMood('happy', '已自动触发 /compact 上下文压缩 ✓');
            } else if (finalRes === 'pill_selected') {
              RT.dispatchHookMood('happy', '已选中 /compact 指令，发送即可执行压缩 ✓');
            } else if (finalRes === 'menu_opened') {
              RT.dispatchHookMood('happy', '已唤起 /compact 斜杠菜单，点选菜单项或按 Enter（勿按⌘Enter）执行 ✓');
            }
          });
          if (res === 'draft_preserved_copied') {
            RT.dispatchHookMood('happy', '输入框已有草稿未覆盖，已复制 /compact ✓');
          } else if (res === 'copied') {
            RT.dispatchHookMood('happy', '已复制 /compact 到剪贴板 ✓');
          }
          return;
        }
        if (act === 'toggleMute') { sendPatch({ toggleFocusMute: true }); return; }
        if (act === 'refreshStats') { RT.emitToNative({ type: 'requestStats', force: true }); return; }
        if (act === 'selectAllPets') { pickMode = 'companion'; sendPatch({ selectAllCompanions: true }); return; }
        if (act === 'clearComps') { sendPatch({ clearCompanions: true }); return; }
        if (act === 'squadParty') { if (typeof RT.dispatchSquadParty === 'function') RT.dispatchSquadParty(); return; }

        const petId = btn.getAttribute('data-pet-id');
        if (petId) {
          const cur = RT.getState();
          editingNickSpecies = petId;
          if (pickMode === 'companion' && cur && petId !== cur.species) {
            sendPatch({ toggleCompanion: petId });
          } else {
            sendPatch({ species: petId });
          }
          return;
        }

        const pKey = btn.getAttribute('data-patch-key');
        if (pKey) {
          let pVal = btn.getAttribute('data-patch-val');
          if (pKey === 'petScale') pVal = parseInt(pVal, 10) || 3;
          const cur = RT.getState() || {};
          const patch = {};
          patch[pKey] = pVal;
          if (pKey === 'artStyle') {
            patch.detailTier = 'hd';
          }
          sendPatch(patch);
          if (pKey === 'pianoSoundMode' && pVal !== 'off' && !cur.isZenMuted) {
            RT.dispatchVisualizerPulse({ kind: 'previewChord', intensity: 0.88 });
          }
          return;
        }

        const tKey = btn.getAttribute('data-toggle-key');
        if (tKey) {
          const cur = RT.getState() || {};
          const curVal = (cur[tKey] === undefined) ? !DEFAULT_OFF_KEYS[tKey] : Boolean(cur[tKey]);
          const nextVal = !curVal;
          const patch = {};
          patch[tKey] = nextVal;
          sendPatch(patch);
          if (tKey === 'pianoSound' && nextVal && !cur.isZenMuted) {
            RT.dispatchVisualizerPulse({ kind: 'previewChord', intensity: 0.85 });
          }
        }
      });
      document.body.appendChild(popEl);
    }

    if (activeTab === 'stats') {
      RT.emitToNative({ type: 'requestStats', force: false });
    }
    renderContent(state);
    positionPopover();
    syncPillActiveAttr(true);

    if (!resizeHandler) {
      resizeHandler = scheduleReposition;
      window.addEventListener('resize', resizeHandler, { passive: true });
    }

    if (!outsideClickHandler) {
      outsideClickHandler = function (e) {
        if (!popEl) return;
        if (popEl.contains(e.target)) return;
        const pill = document.getElementById('pp-footer-hud-pill');
        if (pill && pill.contains(e.target)) return;
        const stage = document.getElementById('pp-playhead-stage');
        if (stage && stage.contains(e.target)) return;
        closePopover();
      };
      setTimeout(function () {
        if (outsideClickHandler) document.addEventListener('mousedown', outsideClickHandler, true);
      }, 0);
    }

    if (!escKeyHandler) {
      escKeyHandler = function (e) {
        if (e.key === 'Escape') {
          e.stopPropagation();
          closePopover();
        }
      };
      document.addEventListener('keydown', escKeyHandler, true);
    }
  }

  function closePopover() {
    if (outsideClickHandler) {
      document.removeEventListener('mousedown', outsideClickHandler, true);
      outsideClickHandler = null;
    }
    if (escKeyHandler) {
      document.removeEventListener('keydown', escKeyHandler, true);
      escKeyHandler = null;
    }
    if (repositionRafId !== null) {
      if (typeof window.cancelAnimationFrame === 'function') {
        try { window.cancelAnimationFrame(repositionRafId); } catch (_) {}
      } else {
        clearTimeout(repositionRafId);
      }
      repositionRafId = null;
    }
    if (resizeHandler) {
      window.removeEventListener('resize', resizeHandler, { passive: true });
      resizeHandler = null;
    }
    if (cardResizeObserver) {
      try { cardResizeObserver.disconnect(); } catch (_) {}
      cardResizeObserver = null;
    }
    observedCardEl = null;
    if (popEl) {
      popEl.remove();
      popEl = null;
    }
    const st = document.getElementById(STYLE_ID);
    if (st) st.remove();
    anchorKind = 'card';
    pinnedRatioX = 0.5;
    syncPillActiveAttr(false);
  }

  RT.registerSettingsController({
    isOpen: function () { return Boolean(popEl); },
    open: openPopover,
    close: closePopover,
    toggle: function (anchorEl) {
      if (popEl) closePopover();
      else openPopover(anchorEl);
    },
    refresh: function (state) {
      if (popEl && state) {
        renderContent(state);
        positionPopover();
      }
    },
    onCustomImportPreview: function (payload) {
      clearImporterTimeout();
      importerBusy = false;
      if (payload && payload.frames && Object.keys(payload.frames).length > 0) {
        importerFrames = payload.frames;
        importerFlips = {};
        importerStatus = '已自动抠图切出 ' + Object.keys(payload.frames).length + ' 个姿势（200×200）✓ 确认无误点保存即可。';
      } else {
        importerStatus = (payload && payload.error) ? payload.error : '切图失败，请换一张纯白底或透明底图片重试。';
      }
      if (popEl && importerOpen) renderContent(RT.getState());
    }
  });
})();
