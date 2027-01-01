const preview = !window.Native;
const N = window.Native || {
  load: () => JSON.stringify({ settings: JSON.parse(localStorage.getItem('tp-settings') || '{}'), pcs: JSON.parse(localStorage.getItem('tp-pcs') || '[]'), lastPc: '', lastDevice: '', version: '1.3.0', dark: matchMedia('(prefers-color-scheme: dark)').matches }),
  saveSettings: s => localStorage.setItem('tp-settings', s),
  scan() { setTimeout(() => onEvent({ t: 'found', list: [{ id: 'demo', name: 'DESKTOP', host: '192.168.1.20', port: 27190 }] }), 900); },
  pair(host, port, code) { setTimeout(() => code === '123456' ? onEvent({ t: 'paired', pc: { id: 'demo', name: 'DESKTOP', host, port } }) : onEvent({ t: 'pairError', reason: 'code' }), 700); },
  openPc(id) { setTimeout(() => { onEvent({ t: 'pcState', pc: id, state: 'online' }); onEvent({ t: 'devices', pc: id, last: 'avd:Twinphone', list: [{ id: 'avd:Twinphone', name: 'Twinphone', detail: 'Android 16, Play Store', state: 'on', external: false }, { id: 'avd:Games', name: 'Games', detail: 'Android 15', state: 'off', external: false }, { id: 'adb:127.0.0.1:16384', name: 'MuMu Player SM-A546E', detail: 'Found on this PC', state: 'on', external: true }] }); }, 500); },
  closePc() {}, power() {}, open() {}, forgetPc() {}, editPc() {}, copyLogs() {}, openSite() {}
};

const ICONS = {
  menu: 'M3 18h18v-2H3v2zm0-5h18v-2H3v2zm0-7v2h18V6H3z',
  add: 'M19 13h-6v6h-2v-6H5v-2h6V5h2v6h6z',
  back: 'M20 11H7.83l5.59-5.59L12 4l-8 8 8 8 1.41-1.41L7.83 13H20z',
  pc: 'M20 18c1.1 0 1.99-.9 1.99-2L22 6c0-1.1-.9-2-2-2H4c-1.1 0-2 .9-2 2v10c0 1.1.9 2 2 2H0v2h24v-2h-4zM4 6h16v10H4V6z',
  phone: 'M17 1.01 7 1c-1.1 0-2 .9-2 2v18c0 1.1.9 2 2 2h10c1.1 0 2-.9 2-2V3c0-1.1-.9-1.99-2-1.99zM17 19H7V5h10v14z',
  power: 'M13 3h-2v10h2V3zm4.83 2.17-1.42 1.42A6.92 6.92 0 0 1 19 12c0 3.87-3.13 7-7 7a6.995 6.995 0 0 1-4.42-12.42L6.17 5.17A8.932 8.932 0 0 0 3 12a9 9 0 0 0 18 0c0-2.74-1.23-5.18-3.17-6.83z',
  refresh: 'M17.65 6.35A7.96 7.96 0 0 0 12 4a8 8 0 1 0 7.73 10h-2.08A6 6 0 1 1 12 6c1.66 0 3.14.69 4.22 1.78L13 11h7V4l-2.35 2.35z',
  settings: 'M19.14 12.94c.04-.3.06-.61.06-.94 0-.32-.02-.64-.07-.94l2.03-1.58a.49.49 0 0 0 .12-.61l-1.92-3.32a.49.49 0 0 0-.59-.22l-2.39.96c-.5-.38-1.03-.7-1.62-.94l-.36-2.54a.48.48 0 0 0-.48-.41h-3.84a.48.48 0 0 0-.47.41l-.36 2.54c-.59.24-1.13.57-1.62.94l-2.39-.96a.48.48 0 0 0-.59.22L2.74 8.87a.48.48 0 0 0 .12.61l2.03 1.58c-.05.3-.09.63-.09.94s.02.64.07.94l-2.03 1.58a.49.49 0 0 0-.12.61l1.92 3.32c.12.22.37.29.59.22l2.39-.96c.5.38 1.03.7 1.62.94l.36 2.54c.05.24.24.41.48.41h3.84c.24 0 .44-.17.47-.41l.36-2.54c.59-.24 1.13-.56 1.62-.94l2.39.96c.22.08.47 0 .59-.22l1.92-3.32a.48.48 0 0 0-.12-.61l-2.01-1.58zM12 15.6a3.6 3.6 0 1 1 0-7.2 3.6 3.6 0 0 1 0 7.2z',
  info: 'M12 2a10 10 0 1 0 0 20 10 10 0 0 0 0-20zm1 15h-2v-6h2v6zm0-8h-2V7h2v2z',
  home: 'M10 20v-6h4v6h5v-8h3L12 3 2 12h3v8z',
  copy: 'M16 1H4c-1.1 0-2 .9-2 2v14h2V3h12V1zm3 4H8c-1.1 0-2 .9-2 2v14c0 1.1.9 2 2 2h11c1.1 0 2-.9 2-2V7c0-1.1-.9-2-2-2zm0 16H8V7h11v14z'
};

const TEXT = {
  en: {
    pcs: 'Your PCs', addPc: 'Add a PC', noPc: 'No PC yet', noPcText: 'Install Twinphone on your PC, then add it here to open your virtual phone.',
    home: 'Home', settings: 'Settings', about: 'About', back: 'Back',
    addTitle: 'Add a PC', step1: 'Open Twinphone on your PC.', step2: 'Connect this phone to the same Wi-Fi.', step3: 'Choose your PC below and type its code.',
    searching: 'Looking for PCs', found: 'Found on this Wi-Fi', none: 'No PC found yet.', rescan: 'Search again', manual: 'Or type its address', address: 'Address', addressHint: '192.168.1.20', next: 'Next',
    codeTitle: 'Pairing code', codeText: 'Type the code shown on {pc} in Twinphone.', pair: 'Pair', pairing: 'Pairing', wrongCode: 'This code is not right. Check it on the PC.', unreachable: 'Cannot reach this PC. Check the address and the Wi-Fi.',
    connecting: 'Connecting', online: 'Connected', offline: 'This PC is not reachable', offlineText: 'Make sure Twinphone is open on it and that you are on the same network.', denied: 'This PC no longer knows this phone', pairAgain: 'Pair again', retry: 'Try again', changeAddress: 'Change address', save: 'Save',
    phones: 'Virtual phones', noPhones: 'No virtual phone on this PC yet. Create one in Twinphone on the PC.', on: 'Running', off: 'Off', starting: 'Starting', stopping: 'Stopping', busy: 'Getting ready', inUse: 'Open on a phone', last: 'Last used',
    start: 'Start', stop: 'Stop', forget: 'Forget this PC', sure: 'Tap again to forget',
    language: 'Language', theme: 'Theme', light: 'Light', system: 'System', dark: 'Dark',
    quality: 'Picture', saver: 'Saver', balanced: 'Balanced', best: 'Best', fps: 'Smoothness', size: 'Display size', small: 'Small', normal: 'Normal', large: 'Large',
    audio: 'Sound', rotate: 'Auto rotate', rotateSub: 'Follows how you hold this phone', volume: 'Volume buttons', volumeSub: 'Control the virtual phone volume', clipboard: 'Shared clipboard', clipboardSub: 'Copy on one phone, paste on the other',
    autoKeys: 'Automatic keyboard', autoKeysSub: 'Opens on its own in text fields on MuMu and similar', bubble: 'Floating button', bubbleSub: 'Keyboard, back, home and more over the virtual phone', pin: 'Lock me in', pinSub: 'Keeps your gestures inside the virtual phone', autoOpen: 'Open the last phone at launch', hint: 'Show the menu tip',
    version: 'Version {v}', aboutText: 'Your virtual Android phone, running on your PC, in your pocket.', logs: 'Copy logs', novaSub: 'More apps and games on novafox.fr', pairOff: 'Pairing is off on this PC. Turn it on in Settings, Connection.'
  },
  fr: {
    pcs: 'Tes PC', addPc: 'Ajouter un PC', noPc: 'Aucun PC', noPcText: 'Installe Twinphone sur ton PC, puis ajoute-le ici pour ouvrir ton téléphone virtuel.',
    home: 'Accueil', settings: 'Paramètres', about: 'À propos', back: 'Retour',
    addTitle: 'Ajouter un PC', step1: 'Ouvre Twinphone sur ton PC.', step2: 'Connecte ce téléphone au même Wi-Fi.', step3: 'Choisis ton PC ci-dessous et tape son code.',
    searching: 'Recherche des PC', found: 'Trouvés sur ce Wi-Fi', none: 'Aucun PC trouvé pour le moment.', rescan: 'Chercher encore', manual: 'Ou tape son adresse', address: 'Adresse', addressHint: '192.168.1.20', next: 'Suivant',
    codeTitle: "Code d'appairage", codeText: 'Tape le code affiché sur {pc} dans Twinphone.', pair: 'Appairer', pairing: 'Appairage', wrongCode: "Ce code n'est pas bon. Vérifie-le sur le PC.", unreachable: "Impossible de joindre ce PC. Vérifie l'adresse et le Wi-Fi.",
    connecting: 'Connexion', online: 'Connecté', offline: "Ce PC n'est pas joignable", offlineText: 'Vérifie que Twinphone y est ouvert et que tu es sur le même réseau.', denied: 'Ce PC ne reconnaît plus ce téléphone', pairAgain: 'Appairer à nouveau', retry: 'Réessayer', changeAddress: "Changer l'adresse", save: 'Enregistrer',
    phones: 'Téléphones virtuels', noPhones: 'Aucun téléphone virtuel sur ce PC. Crée-en un dans Twinphone sur le PC.', on: 'Allumé', off: 'Éteint', starting: 'Démarrage', stopping: 'Arrêt', busy: 'Préparation', inUse: 'Ouvert sur un téléphone', last: 'Dernier utilisé',
    start: 'Démarrer', stop: 'Arrêter', forget: 'Oublier ce PC', sure: 'Touche encore pour oublier',
    language: 'Langue', theme: 'Thème', light: 'Clair', system: 'Système', dark: 'Sombre',
    quality: 'Image', saver: 'Économie', balanced: 'Équilibrée', best: 'Meilleure', fps: 'Fluidité', size: "Taille d'affichage", small: 'Petite', normal: 'Normale', large: 'Grande',
    audio: 'Son', rotate: 'Rotation auto', rotateSub: 'Suit la façon dont tu tiens ce téléphone', volume: 'Boutons de volume', volumeSub: 'Règlent le volume du téléphone virtuel', clipboard: 'Presse-papiers partagé', clipboardSub: "Copie sur un téléphone, colle sur l'autre",
    autoKeys: 'Clavier automatique', autoKeysSub: "S'ouvre seul dans les champs de texte sur MuMu et similaires", bubble: 'Bouton flottant', bubbleSub: 'Clavier, retour, accueil et plus sur le téléphone virtuel', pin: 'Me garder dedans', pinSub: 'Garde tes gestes dans le téléphone virtuel', autoOpen: 'Ouvrir le dernier téléphone au lancement', hint: "Afficher l'astuce du menu",
    version: 'Version {v}', aboutText: 'Ton téléphone Android virtuel, sur ton PC, dans ta poche.', logs: 'Copier les logs', novaSub: "Plus d'applis et de jeux sur novafox.fr", pairOff: "L'appairage est désactivé sur ce PC. Active-le dans Paramètres, Connexion."
  }
};

const DEFAULTS = { lang: 'en', theme: 'system', quality: 'balanced', fps: 60, size: 100, audio: true, rotate: true, volume: true, clipboard: true, pin: false, autoOpen: false, autoKeys: true, bubble: false, hint: true };
const S = { pcs: [], settings: { ...DEFAULTS }, lastPc: '', lastDevice: '', version: '', dark: false };
let view = 'home';
let pcId = '';
const pcInfo = {};
let found = [];
let scanning = false;
let target = null;
let pairBusy = false;
let pairError = '';
let forgetArmed = false;

function load() {
  let d = {};
  try { d = JSON.parse(N.load() || '{}'); } catch { d = {}; }
  S.pcs = d.pcs || [];
  S.settings = { ...DEFAULTS, ...(d.settings || {}) };
  S.lastPc = d.lastPc || '';
  S.lastDevice = d.lastDevice || '';
  S.version = d.version || '';
  S.dark = !!d.dark;
  applyTheme();
}

function t(key, vars) {
  let s = (TEXT[S.settings.lang] || TEXT.en)[key] || key;
  if (vars) for (const k in vars) s = s.replace('{' + k + '}', vars[k]);
  return s;
}

function applyTheme() {
  const m = S.settings.theme;
  document.documentElement.classList.toggle('dark', m === 'dark' || (m === 'system' && S.dark));
  document.documentElement.lang = S.settings.lang;
}

function el(tag, props = {}, ...kids) {
  const node = Object.assign(document.createElement(tag), props);
  node.append(...kids.filter(k => k != null && k !== false));
  return node;
}

function icon(name) {
  const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  svg.setAttribute('viewBox', '0 0 24 24');
  const p = document.createElementNS('http://www.w3.org/2000/svg', 'path');
  p.setAttribute('d', ICONS[name]);
  svg.append(p);
  return svg;
}

function iconButton(name, label, onclick) {
  return el('button', { className: 'icon', ariaLabel: label, onclick }, icon(name));
}

function button(label, onclick, kind = '', disabled = false) {
  return el('button', { className: 'btn ' + kind, onclick, disabled }, label);
}

function save() {
  N.saveSettings(JSON.stringify(S.settings));
  applyTheme();
}

function go(v) {
  view = v;
  forgetArmed = false;
  document.body.classList.remove('drawer');
  render();
  document.getElementById('view').scrollTop = 0;
}

function pcById(id) { return S.pcs.find(p => p.id === id); }

function render() {
  const bar = document.getElementById('bar');
  const main = document.getElementById('view');
  bar.replaceChildren();
  main.replaceChildren();
  const top = ['home', 'settings', 'about'].includes(view);
  bar.append(top ? iconButton('menu', 'Menu', () => document.body.classList.add('drawer')) : iconButton('back', t('back'), back));
  const titles = { home: 'Twinphone', add: t('addTitle'), code: t('codeTitle'), settings: t('settings'), about: t('about'), edit: t('changeAddress') };
  bar.append(el('h1', {}, view === 'pc' ? (pcById(pcId) || {}).name || '' : titles[view] || ''));
  if (view === 'pc') bar.append(iconButton('refresh', t('retry'), () => N.openPc(pcId)));
  if (view === 'add') bar.append(iconButton('refresh', t('rescan'), scan));
  ({ home: renderHome, add: renderAdd, code: renderCode, pc: renderPc, settings: renderSettings, about: renderAbout, edit: renderEdit })[view](main);
  renderDrawer();
}

function renderDrawer() {
  const d = document.getElementById('drawer');
  d.replaceChildren(
    el('div', { className: 'brand' }, el('img', { src: 'icon.svg', alt: '' }), el('b', {}, 'Twinphone')),
    ...[['home', 'home'], ['settings', 'settings'], ['about', 'info']].map(([v, ic]) =>
      el('button', { className: 'nav' + (view === v ? ' on' : ''), onclick: () => go(v) }, icon(ic), t(v)))
  );
}

function renderHome(main) {
  if (!S.pcs.length) {
    main.append(el('div', { className: 'empty' }, el('img', { src: 'nova.svg', alt: '' }), el('b', {}, t('noPc')), el('p', {}, t('noPcText'))));
    main.append(button(t('addPc'), () => { go('add'); scan(); }, 'main'));
    return;
  }
  main.append(el('div', { className: 'section' }, t('pcs')));
  for (const pc of S.pcs) {
    const info = pcInfo[pc.id] || {};
    const state = info.state === 'online' ? el('i', {}, t('online')) : null;
    main.append(el('button', { className: 'item', onclick: () => openPc(pc.id) },
      el('div', { className: 'glyph' + (info.state === 'online' ? ' on' : '') }, icon('pc')),
      el('div', { className: 'text' }, el('b', {}, pc.name || pc.host), el('small', {}, pc.host + (pc.port && pc.port !== 27190 ? ':' + pc.port : ''), state ? ', ' : '', state))));
  }
  main.append(button(t('addPc'), () => { go('add'); scan(); }));
}

function openPc(id) {
  pcId = id;
  pcInfo[id] = { ...(pcInfo[id] || {}), state: 'connecting' };
  go('pc');
  N.openPc(id);
}

function scan() {
  scanning = true;
  found = [];
  if (view === 'add') render();
  N.scan();
}

function renderAdd(main) {
  main.append(el('div', { className: 'steps' }, el('p', {}, t('step1')), el('p', {}, t('step2')), el('p', {}, t('step3'))));
  main.append(el('div', { className: 'section' }, t('found')));
  if (scanning) main.append(el('div', { className: 'scanning' }, el('div', { className: 'spin' }), t('searching')));
  for (const f of found) {
    const known = !!pcById(f.id);
    main.append(el('button', { className: 'item', onclick: () => {
      if (known) { const pc = pcById(f.id); if (pc.host !== f.host || (pc.port || 27190) !== (f.port || 27190)) N.editPc(f.id, f.host, f.port || 27190); reloadPcs(); openPc(f.id); return; }
      target = { host: f.host, port: f.port || 27190, name: f.name }; pairError = ''; go('code');
    } }, el('div', { className: 'glyph on' }, icon('pc')), el('div', { className: 'text' }, el('b', {}, f.name), el('small', {}, f.host))));
  }
  if (!scanning && !found.length) main.append(el('p', { className: 'lead' }, t('none')));
  main.append(el('div', { className: 'section' }, t('manual')));
  const input = el('input', { type: 'text', inputMode: 'url', placeholder: t('addressHint'), autocomplete: 'off', spellcheck: false });
  main.append(el('label', { className: 'field' }, el('span', {}, t('address')), input));
  const next = button(t('next'), () => {
    const v = input.value.trim();
    if (!v) { input.focus(); return; }
    const [host, port] = v.split(':');
    target = { host, port: parseInt(port, 10) || 27190, name: host };
    pairError = '';
    go('code');
  }, 'main');
  input.onkeydown = e => { if (e.key === 'Enter') next.click(); };
  main.append(next);
}

function renderCode(main) {
  if (!target) { go('add'); return; }
  main.append(el('p', { className: 'lead' }, t('codeText', { pc: target.name })));
  const input = el('input', { type: 'text', inputMode: 'numeric', maxLength: 7, className: 'code', placeholder: '000000', autocomplete: 'one-time-code' });
  input.oninput = () => { input.value = input.value.replace(/\D/g, '').slice(0, 6); if (input.value.length === 6) submit(); };
  const label = el('label', { className: 'field' }, input);
  main.append(label);
  if (pairError) main.append(el('p', { className: 'error' }, t(pairError)));
  const go2 = button(pairBusy ? t('pairing') : t('pair'), () => submit(), 'main', pairBusy);
  main.append(go2);
  function submit() {
    if (pairBusy || input.value.length !== 6) return;
    pairBusy = true;
    pairError = '';
    render();
    N.pair(target.host, target.port, input.value);
  }
  setTimeout(() => input.focus(), 120);
}

function renderPc(main) {
  const pc = pcById(pcId);
  if (!pc) { go('home'); return; }
  const info = pcInfo[pcId] || { state: 'connecting' };
  if (info.state === 'connecting') {
    main.append(el('div', { className: 'scanning' }, el('div', { className: 'spin' }), t('connecting')));
  } else if (info.state === 'offline' || info.state === 'denied') {
    main.append(el('div', { className: 'empty' }, el('img', { src: 'nova.svg', alt: '' }),
      el('b', {}, t(info.state === 'denied' ? 'denied' : 'offline')), el('p', {}, info.state === 'denied' ? '' : t('offlineText'))));
    if (info.state === 'denied') main.append(button(t('pairAgain'), () => { target = { host: pc.host, port: pc.port || 27190, name: pc.name }; pairError = ''; go('code'); }, 'main'));
    else main.append(el('div', { className: 'row' }, button(t('retry'), () => openPc(pcId), 'main'), button(t('changeAddress'), () => go('edit'))));
  } else {
    main.append(el('div', { className: 'section' }, t('phones')));
    const list = info.list || [];
    if (!list.length) main.append(el('p', { className: 'lead' }, t('noPhones')));
    for (const d of list) main.append(deviceItem(d, info.last));
  }
  main.append(el('div', { style: 'height:8px' }));
  main.append(button(forgetArmed ? t('sure') : t('forget'), () => {
    if (!forgetArmed) { forgetArmed = true; render(); return; }
    N.forgetPc(pcId);
    reloadPcs();
    go('home');
  }, 'bad'));
}

function deviceItem(d, last) {
  const live = d.inUse, on = d.state === 'on';
  const words = { on: t('on'), off: t('off'), starting: t('starting'), stopping: t('stopping'), busy: t('busy') };
  let sub = d.detail + ', ' + (live ? t('inUse') : words[d.state] || d.state);
  const usable = d.state !== 'busy' && d.state !== 'stopping' && !(d.external && !on);
  const kids = [
    el('div', { className: 'glyph' + (live ? ' live' : on ? ' on' : '') }, icon('phone')),
    el('div', { className: 'text' }, el('b', {}, d.name), el('small', {}, sub))
  ];
  const item = el('div', { className: 'item' + (usable ? '' : ' off'), role: 'button', tabIndex: 0, onclick: () => { if (usable) N.open(pcId, d.id); } }, ...kids);
  if (!d.external && (d.state === 'on' || d.state === 'off')) {
    const b = iconButton('power', on ? t('stop') : t('start'), e => { e.stopPropagation(); N.power(d.id, !on); });
    if (on) b.style.color = 'var(--orange)';
    item.append(b);
  }
  return item;
}

function renderEdit(main) {
  const pc = pcById(pcId);
  if (!pc) { go('home'); return; }
  const input = el('input', { type: 'text', inputMode: 'url', value: pc.host + (pc.port && pc.port !== 27190 ? ':' + pc.port : ''), autocomplete: 'off', spellcheck: false });
  main.append(el('label', { className: 'field' }, el('span', {}, t('address')), input));
  main.append(button(t('save'), () => {
    const [host, port] = input.value.trim().split(':');
    if (!host) return;
    N.editPc(pcId, host, parseInt(port, 10) || 27190);
    reloadPcs();
    openPc(pcId);
  }, 'main'));
}

function reloadPcs() {
  try { S.pcs = JSON.parse(N.load()).pcs || []; } catch { }
}

function seg(key, options) {
  const box = el('div', { className: 'seg' });
  for (const [value, label] of options) {
    box.append(el('button', { className: S.settings[key] === value ? 'on' : '', onclick: () => { S.settings[key] = value; save(); render(); } }, label));
  }
  return box;
}

function toggle(key) {
  return el('button', { className: 'toggle' + (S.settings[key] ? ' on' : ''), role: 'switch', ariaChecked: String(!!S.settings[key]), onclick: () => { S.settings[key] = !S.settings[key]; save(); render(); } });
}

function setRow(label, control, sub, flip) {
  return el('div', { className: 'set' + (flip ? ' flip' : '') }, el('span', {}, label, sub ? el('small', {}, sub) : null), control);
}

function renderSettings(main) {
  main.append(el('div', { className: 'card' },
    setRow(t('language'), seg('lang', [['en', 'English'], ['fr', 'Français']])),
    setRow(t('theme'), seg('theme', [['light', t('light')], ['system', t('system')], ['dark', t('dark')]]))));
  main.append(el('div', { className: 'card' },
    setRow(t('quality'), seg('quality', [['saver', t('saver')], ['balanced', t('balanced')], ['best', t('best')]])),
    setRow(t('fps'), seg('fps', [[30, '30'], [60, '60'], [90, '90']])),
    setRow(t('size'), seg('size', [[85, t('small')], [100, t('normal')], [115, t('large')]]))));
  main.append(el('div', { className: 'card' },
    setRow(t('audio'), toggle('audio'), null, true),
    setRow(t('rotate'), toggle('rotate'), t('rotateSub'), true),
    setRow(t('volume'), toggle('volume'), t('volumeSub'), true),
    setRow(t('clipboard'), toggle('clipboard'), t('clipboardSub'), true),
    setRow(t('bubble'), toggle('bubble'), t('bubbleSub'), true),
    setRow(t('autoKeys'), toggle('autoKeys'), t('autoKeysSub'), true),
    setRow(t('pin'), toggle('pin'), t('pinSub'), true),
    setRow(t('autoOpen'), toggle('autoOpen'), null, true),
    setRow(t('hint'), toggle('hint'), null, true)));
}

function renderAbout(main) {
  main.append(el('div', { className: 'about' }, el('img', { src: 'icon.svg', alt: '' }), el('h2', {}, 'Twinphone'),
    el('p', { className: 'ver' }, t('version', { v: S.version })), el('p', {}, t('aboutText'))));
  main.append(el('button', { className: 'item nova', onclick: () => N.openSite() }, el('img', { src: 'nova.svg', alt: '' }), el('div', { className: 'text' }, el('b', {}, 'NovaFox'), el('small', {}, t('novaSub')))));
  main.append(el('button', { className: 'btn', onclick: () => N.copyLogs() }, icon('copy'), t('logs')));
}

window.onEvent = e => {
  if (e.t === 'found') {
    scanning = false;
    found = e.list || [];
    if (view === 'add') render();
  } else if (e.t === 'paired') {
    pairBusy = false;
    reloadPcs();
    openPc(e.pc.id);
  } else if (e.t === 'pairError') {
    pairBusy = false;
    pairError = { code: 'wrongCode', closed: 'pairOff' }[e.reason] || 'unreachable';
    if (view === 'code') render();
  } else if (e.t === 'pcState') {
    pcInfo[e.pc] = { ...(pcInfo[e.pc] || {}), state: e.state };
    if (e.state === 'online') reloadPcs();
    if ((view === 'pc' && e.pc === pcId) || view === 'home') render();
  } else if (e.t === 'devices') {
    pcInfo[e.pc] = { ...(pcInfo[e.pc] || {}), state: 'online', list: e.list, last: e.last };
    if (view === 'pc' && e.pc === pcId) render();
  }
};

window.back = () => {
  if (document.body.classList.contains('drawer')) { document.body.classList.remove('drawer'); return true; }
  const parent = { add: 'home', code: 'add', pc: 'home', edit: 'pc', settings: 'home', about: 'home' }[view];
  if (!parent) return false;
  if (view === 'pc') { N.closePc(); delete pcInfo[pcId]; }
  if (parent === 'add') scan();
  go(parent);
  return true;
};

window.resume = () => {
  load();
  if (view === 'pc' && pcId) N.openPc(pcId);
  else render();
};

window.themeChanged = dark => { S.dark = dark; applyTheme(); };
window.setSafe = (top, bottom) => {
  document.documentElement.style.setProperty('--top', top + 'px');
  document.documentElement.style.setProperty('--bottom', bottom + 'px');
};

document.getElementById('scrim').onclick = () => document.body.classList.remove('drawer');
load();
if (S.pcs.length === 1 && !preview) openPc(S.pcs[0].id);
else render();
