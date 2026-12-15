// SPDX-License-Identifier: GPL-3.0-or-later
// Shared client-side interactions for inkstead.org
(function () {
  'use strict';

  // 1. Theme switcher (light / dark / system) persisted in localStorage
  var THEME_KEY = 'ik-theme';
  var mq = window.matchMedia ? window.matchMedia('(prefers-color-scheme: dark)') : null;

  function getSavedTheme() {
    try {
      return localStorage.getItem(THEME_KEY) || 'system';
    } catch (e) {
      return 'system';
    }
  }

  function applyTheme(mode) {
    var dark = mode === 'dark' || (mode === 'system' && mq && mq.matches);
    document.documentElement.classList.toggle('ik-theme-dark', !!dark);
    document.querySelectorAll('[data-theme-pick]').forEach(function (btn) {
      btn.setAttribute('aria-checked', btn.getAttribute('data-theme-pick') === mode ? 'true' : 'false');
    });
  }

  applyTheme(getSavedTheme());

  if (mq && mq.addEventListener) {
    mq.addEventListener('change', function () {
      if (getSavedTheme() === 'system') applyTheme('system');
    });
  }

  document.addEventListener('click', function (e) {
    var btn = e.target.closest('[data-theme-pick]');
    if (!btn) return;
    var mode = btn.getAttribute('data-theme-pick');
    try { localStorage.setItem(THEME_KEY, mode); } catch (err) {}
    applyTheme(mode);
  });

  // 1b. Platform toggle (Apple / Android, default Apple) persisted in localStorage
  var PLAT_KEY = 'ik-platform';

  function getSavedPlatform() {
    try {
      var v = localStorage.getItem(PLAT_KEY);
      return v === 'android' ? 'android' : 'apple';
    } catch (e) {
      return 'apple';
    }
  }

  function applyPlatform(plat) {
    var p = plat === 'android' ? 'android' : 'apple';
    document.documentElement.setAttribute('data-platform', p);
    document.querySelectorAll('[data-platform-pick]').forEach(function (btn) {
      btn.setAttribute('aria-checked', btn.getAttribute('data-platform-pick') === p ? 'true' : 'false');
    });
    // Keep the caption in sync with the selected screenshot.
    document.querySelectorAll('[data-plat-apple][data-plat-android]').forEach(function (el) {
      el.textContent = p === 'android' ? el.getAttribute('data-plat-android') : el.getAttribute('data-plat-apple');
    });

  }

  applyPlatform(getSavedPlatform());

  document.addEventListener('click', function (e) {
    var btn = e.target.closest('[data-platform-pick]');
    if (!btn) return;
    var plat = btn.getAttribute('data-platform-pick');
    try { localStorage.setItem(PLAT_KEY, plat); } catch (err) {}
    applyPlatform(plat);
  });

  // 2. Mobile navigation drawer
  document.addEventListener('click', function (e) {
    var toggle = e.target.closest('[data-nav-toggle]');
    if (!toggle) return;
    var nav = document.getElementById('ik-nav-links');
    if (!nav) return;
    var open = nav.getAttribute('data-open') === 'true';
    nav.setAttribute('data-open', open ? 'false' : 'true');
    toggle.setAttribute('aria-expanded', open ? 'false' : 'true');
    if (!open && e.detail === 0) nav.querySelector('a').focus();
  });

  // 3. Safely carry ?ref= across links to /waitlist/ (no cookies, validated param)
  function preserveRefParam() {
    if (!window.location.search) return;
    var params = new URLSearchParams(window.location.search);
    var ref = params.get('ref');
    if (!ref) return;
    // Allow safe short referral tokens only
    var cleanRef = ref.trim().slice(0, 64);
    if (!/^[a-zA-Z0-9._-]+$/.test(cleanRef)) return;
    var safeQuery = '?ref=' + encodeURIComponent(cleanRef);
    document.querySelectorAll('a[href^="/waitlist"]').forEach(function (a) {
      var base = a.getAttribute('href').split('?')[0].split('#')[0];
      a.setAttribute('href', (base.endsWith('/') ? base : base + '/') + safeQuery);
    });
  }
  preserveRefParam();

  // A group keeps its selection when the visitor switches platforms.
  document.addEventListener('click', function (e) {
    var btn = e.target.closest('[data-pick-group][data-pick-value]');
    if (!btn) return;
    var group = btn.getAttribute('data-pick-group');
    var value = btn.getAttribute('data-pick-value');

    document.querySelectorAll('[data-pick-group="' + group + '"]').forEach(function (b) {
      b.setAttribute('aria-pressed', b.getAttribute('data-pick-value') === value ? 'true' : 'false');
    });

    document.querySelectorAll('[data-panel-group="' + group + '"]').forEach(function (panel) {
      var match = panel.getAttribute('data-panel-value') === value;
      panel.hidden = !match;
    });
  });

  // 5. Home 6-theme interactive card
  var CARD_THEMES = {
    light: { name: 'Light', bg: '#ffffff', fg: '#152022', line: '#e9eeee' },
    dark: { name: 'Dark', bg: '#121718', fg: '#e5eded', line: '#2c3637' },
    paper: { name: 'Paper', bg: '#f5f0e6', fg: '#28231a', line: '#d9cfbb' },
    'hc-light': { name: 'High contrast light', bg: '#ffffff', fg: '#000000', line: '#000000' },
    'hc-dark': { name: 'High contrast dark', bg: '#000000', fg: '#ffffff', line: '#ffffff' },
    eink: { name: 'E-ink', bg: '#ffffff', fg: '#000000', line: '#8c8c8c' }
  };

  document.addEventListener('click', function (e) {
    var dot = e.target.closest('[data-card-theme]');
    if (!dot) return;
    var key = dot.getAttribute('data-card-theme');
    var card = document.getElementById('ik-theme-card');
    var label = document.getElementById('ik-theme-card-label');
    var t = CARD_THEMES[key];
    if (!card || !t) return;
    card.style.background = t.bg;
    card.style.color = t.fg;
    card.style.boxShadow = 'inset 0 0 0 1px ' + t.line;
    if (label) label.textContent = t.name + '. Try one.';
    document.querySelectorAll('[data-card-theme]').forEach(function (b) {
      var on = b.getAttribute('data-card-theme') === key;
      b.setAttribute('aria-pressed', on ? 'true' : 'false');
      b.style.boxShadow = on
        ? 'inset 0 0 0 1px rgba(0,0,0,.18), 0 0 0 2px ' + t.bg + ', 0 0 0 4px ' + t.fg
        : 'inset 0 0 0 1px rgba(0,0,0,.18)';
    });
  });

  const menu = document.getElementById('ik-nav-links');
  const menuButton = document.querySelector('[data-nav-toggle]');
  if (!menu || !menuButton) return;
  // Keep platform selection beside the star count on narrow phones.
  const themeSwitch = document.querySelector('.ik-theme-switch');
  const narrow = matchMedia('(max-width: 540px)');
  function placeThemeSwitch() {
    if (narrow.matches) menu.append(themeSwitch);
    else menuButton.before(themeSwitch);
  }
  placeThemeSwitch();
  narrow.addEventListener('change', placeThemeSwitch);

  function closeMenu() {
    menu.dataset.open = 'false';
    menuButton.setAttribute('aria-expanded', 'false');
  }
  menu.addEventListener('click', event => {
    if (event.target.closest('a')) closeMenu();
  });
  document.addEventListener('keydown', event => {
    if (event.key === 'Escape' && menu.dataset.open === 'true') {
      closeMenu();
      menuButton.focus();
    }
  });
  document.addEventListener('click', event => {
    if (!event.target.closest('.ik-nav')) closeMenu();
  });
  document.addEventListener('focusin', event => {
    if (!event.target.closest('.ik-nav')) closeMenu();
  });
})();

(function () {
  const form = document.querySelector('.alpha-form');
  if (!form) return;
  const status = form.querySelector('[role="status"]');
  const button = form.querySelector('button');
  form.addEventListener('submit', async function (event) {
    event.preventDefault();
    if (button.disabled) return;
    const data = Object.fromEntries(new FormData(form));
    for (const field of [form.elements.email, form.elements.device]) {
      field.removeAttribute('aria-invalid');
      if (!field.checkValidity()) {
        field.setAttribute('aria-invalid', 'true');
        status.textContent = field.name === 'email' ? 'Enter a valid email address.' : 'Pick your device.';
        field.focus();
        return;
      }
    }
    data.source = new URLSearchParams(location.search).get('ref');
    button.disabled = true;
    status.textContent = 'Signing up…';
    try {
      const response = await fetch('/api/join.php', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(data)
      });
      const result = await response.json();
      if (!response.ok) {
        status.textContent = result.error || 'Please try again.';
        return;
      }
      form.reset();
      status.textContent = 'Open the link in your email, then select “Confirm my spot” on the page.';
      window.rybbit?.event?.('waitlist_signup', { device: data.device });
    } catch {
      status.textContent = 'Could not confirm your signup. Please try again.';
    } finally {
      button.disabled = false;
    }
  });
  form.hidden = false;
})();

// Keep the pointer offset independent of the gradients' slow idle transforms.
(function () {
  const fine = matchMedia('(hover: hover) and (pointer: fine) and (prefers-reduced-motion: no-preference)');
  const cards = '.ik-bento > .ik-card, .answers, .pair-art, .ink-test';
  const surfaces = document.querySelectorAll('.ik-hero, #get, #switch, ' + cards);
  let active;

  function reset() {
    if (!active) return;
    active.classList.remove('ik-tracking');
    active.style.removeProperty('--ik-x');
    active.style.removeProperty('--ik-y');
    active = null;
  }

  surfaces.forEach(surface => {
    surface.addEventListener('pointermove', event => {
      if (!fine.matches || event.pointerType !== 'mouse' || event.buttons) return reset();
      if (active !== surface) reset();
      active = surface;
      const rect = surface.getBoundingClientRect();
      surface.style.setProperty('--ik-x', (event.clientX - rect.left) / rect.width - 0.5);
      surface.style.setProperty('--ik-y', (event.clientY - rect.top) / rect.height - 0.5);
      surface.classList.add('ik-tracking');
    }, { passive: true });
    surface.addEventListener('pointerleave', reset);
    surface.addEventListener('pointercancel', reset);
  });
  fine.addEventListener('change', reset);
  window.addEventListener('blur', reset);
  document.addEventListener('visibilitychange', reset);

  if ('IntersectionObserver' in window) {
    const observer = new IntersectionObserver(entries => {
      for (const entry of entries) {
        if (!entry.isIntersecting) continue;
        observer.unobserve(entry.target);
        entry.target.classList.add('ik-arrive');
      }
    });
    document.querySelectorAll('.desk, .pair-art, .systems, .ik-fanbox, .topics').forEach(el => observer.observe(el));
  }
})();

// The six equal rows share the route's 288-unit coordinate space.
(function () {
  const sources = document.querySelector('.sources');
  if (!sources) return;
  const route = document.getElementById('route');
  const sheet = document.querySelector('.traveller');
  const motion = sheet.querySelector('animateMotion');
  const reduced = matchMedia('(prefers-reduced-motion: reduce)');
  function stop() {
    sheet.classList.remove('moving');
  }
  motion.addEventListener('beginEvent', () => sheet.classList.add('moving'));
  motion.addEventListener('endEvent', stop);
  reduced.addEventListener('change', stop);
  sources.addEventListener('click', event => {
    const button = event.target.closest('button');
    if (!button) return;
    const y = 24 + 48 * Number(button.dataset.pickValue);
    route.setAttribute('d', 'M0 ' + y + 'C90 ' + y + ' 90 144 180 144');
    if (reduced.matches || !motion.beginElement) return;
    motion.beginElement();
  });
})();

// Keep measured values readable without scripts, including during the count-up.
(function () {
  const section = document.getElementById('speed');
  if (!section) return;
  const reduced = matchMedia('(prefers-reduced-motion: reduce)');
  const cards = Array.from(section.querySelectorAll('.ink-test'));
  const controls = section.querySelector('.ik-seg');
  const frames = new Map();

  function stop(card) {
    cancelAnimationFrame(frames.get(card));
    frames.delete(card);
    card.classList.remove('running');
    const number = card.querySelector('strong');
    number.textContent = number.dataset.result;
  }

  function play(card, lag) {
    stop(card);
    if (reduced.matches || document.hidden) return;
    const number = card.querySelector('strong');
    const result = parseFloat(number.dataset.result);
    card.style.setProperty('--lag', lag + 'ms');
    const start = performance.now() + lag;
    // Flush the old animation before replaying a different stroke length.
    void card.offsetWidth;
    card.classList.add('running');
    function tick(now) {
      const t = Math.max(0, Math.min(1, (now - start) / 850));
      number.textContent = (result * (1 - (1 - t) ** 3)).toFixed(1) + '×';
      if (t < 1) frames.set(card, requestAnimationFrame(tick));
      else frames.delete(card);
    }
    tick(performance.now());
  }

  if ('IntersectionObserver' in window) {
    const observer = new IntersectionObserver(entries => {
      entries.filter(entry => entry.isIntersecting).forEach((entry, index) => {
        observer.unobserve(entry.target);
        play(entry.target, index * 65);
      });
    }, { threshold: .18 });
    cards.forEach(card => observer.observe(card));
  }

  controls.hidden = false;
  controls.addEventListener('click', event => {
    const button = event.target.closest('button');
    if (!button) return;
    controls.querySelectorAll('button').forEach(el => el.setAttribute('aria-pressed', String(el === button)));
    const times = cards.map(card => card.dataset[button.dataset.length].split(' ').map(Number));
    const max = Math.max(...times.flat());
    cards.forEach((card, index) => {
      const [incremental, full] = times[index];
      const ratio = (full / incremental).toFixed(1) + '×';
      card.querySelector('strong').dataset.result = ratio;
      card.querySelector('.sr-only').textContent = ratio;
      card.querySelectorAll('dd').forEach((bar, i) => {
        const value = times[index][i];
        bar.textContent = value + ' µs';
        bar.style.setProperty('--bar', 135 * value / max + 'px');
      });
      play(card, index * 65);
    });
  });
  reduced.addEventListener('change', () => cards.forEach(stop));
  document.addEventListener('visibilitychange', () => {
    if (document.hidden) cards.forEach(stop);
  });
})();
