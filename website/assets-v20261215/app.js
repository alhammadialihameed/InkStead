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
    // Sync platform-aware copy tokens and keyboard shortcut badges
    document.querySelectorAll('[data-plat-apple][data-plat-android]').forEach(function (el) {
      el.textContent = p === 'android' ? el.getAttribute('data-plat-android') : el.getAttribute('data-plat-apple');
    });
    // On /download/, select iPad (apple) or Android tablet (android) when toggling top platform switch
    var dlTarget = p === 'android' ? 'android' : 'ipad';
    var dlBtn = document.querySelector('[data-pick-group="dl-dev"][data-pick-value="' + dlTarget + '"]');
    if (dlBtn) dlBtn.click();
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

  // 4. Generic tabbed/picker switcher (used on Home, Download, Switch, Sync, Articles)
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

  // 6. Security page: interactive "What leaves your tablet" switches
  function updatePrivacySummary() {
    var switches = Array.from(document.querySelectorAll('[data-leave-switch]'));
    if (!switches.length) return;
    var active = [];
    switches.forEach(function (sw) {
      var on = sw.getAttribute('aria-checked') === 'true';
      var lane = sw.closest('[data-leave-lane]');
      if (lane) {
        lane.setAttribute('data-active', on ? 'true' : 'false');
      }
      if (on) active.push(sw.getAttribute('data-leave-label'));
    });
    var summary = document.getElementById('ik-leave-summary');
    if (summary) {
      summary.textContent = active.length ? active.join(' + ') : 'Nothing at all';
      summary.style.color = active.length ? 'var(--ik-accent)' : 'var(--ik-success)';
    }
  }

  document.addEventListener('click', function (e) {
    var sw = e.target.closest('[data-leave-switch]');
    if (!sw) return;
    var on = sw.getAttribute('aria-checked') === 'true';
    sw.setAttribute('aria-checked', on ? 'false' : 'true');
    updatePrivacySummary();
  });

  // Security page: recovery code reveal toggle
  document.addEventListener('click', function (e) {
    var btn = e.target.closest('[data-toggle-code]');
    if (!btn) return;
    var grid = document.getElementById('ik-recovery-grid');
    if (!grid) return;
    var shown = btn.getAttribute('aria-pressed') === 'true';
    btn.setAttribute('aria-pressed', shown ? 'false' : 'true');
    btn.textContent = shown ? 'Show example' : 'Hide example';
    grid.querySelectorAll('[data-code-word]').forEach(function (cell) {
      cell.textContent = shown ? '••••' : cell.getAttribute('data-code-word');
    });
  });

  // Security page: crash report preview toggle
  document.addEventListener('click', function (e) {
    var btn = e.target.closest('[data-toggle-report]');
    if (!btn) return;
    var pre = document.getElementById('ik-crash-report');
    if (!pre) return;
    var open = !pre.hidden;
    pre.hidden = open;
    btn.setAttribute('aria-expanded', open ? 'false' : 'true');
    btn.textContent = open ? 'Read report' : 'Hide report';
  });

  // 7. Docs search palette (Cmd/Ctrl+K) and inline filter
  var DOC_INDEX = [
    { title: 'Getting started', coll: 'Start here', href: '/docs/getting-started/' },
    { title: 'Install Inkstead & release status', coll: 'Start here', href: '/download/' },
    { title: 'Platforms: iPad, Android, e-ink & Huawei', coll: 'Start here', href: '/docs/platforms/' },
    { title: 'Pen, ink, and the floating toolbar', coll: 'Write and read', href: '/docs/pen-and-ink/' },
    { title: 'Markdown, wikilinks, and Obsidian vaults', coll: 'Write and read', href: '/docs/markdown/' },
    { title: 'Pair a tablet with a QR code', coll: 'Sync and backup', href: '/docs/pair-a-tablet/' },
    { title: 'Sync options, encryption, and recovery codes', coll: 'Sync and backup', href: '/docs/sync-and-encryption/' },
    { title: 'Moving from Goodnotes, Notability, Obsidian & OneNote', coll: 'Sync and switch', href: '/docs/switching/' },
    { title: 'Plain-file library & open formats (.md, .inkj, .pdf.ink)', coll: 'Reference', href: '/docs/file-formats/' },
    { title: 'Privacy and security overview', coll: 'Privacy', href: '/security/' },
    { title: 'Privacy Policy (legal)', coll: 'Legal', href: '/privacy/' },
    { title: 'Terms of Service', coll: 'Legal', href: '/terms/' }
  ];

  function renderPaletteResults(query) {
    var list = document.getElementById('ik-palette-results');
    var note = document.getElementById('ik-palette-note');
    if (!list) return;
    var q = (query || '').trim().toLowerCase();
    var words = q.split(/\s+/).filter(Boolean);
    var hits = q
      ? DOC_INDEX.filter(function (item) {
          var hay = (item.title + ' ' + item.coll).toLowerCase();
          return words.every(function (w) { return hay.indexOf(w) >= 0; });
        })
      : DOC_INDEX.slice(0, 7);
    if (note) {
      note.textContent = q
        ? (hits.length ? hits.length + ' matching guide' + (hits.length === 1 ? '' : 's') : 'No guides match "' + query + '".')
        : 'Popular guides';
    }
    list.innerHTML = hits.map(function (item, i) {
      return '<a href="' + item.href + '" style="display:flex;justify-content:space-between;align-items:center;gap:12px;min-height:44px;padding:6px 12px;border-radius:10px;color:var(--ik-ink);text-decoration:none;background:' + (i === 0 ? 'var(--ik-surface)' : 'transparent') + '"><span style="font-size:15px;font-weight:600">' + item.title + '</span><span style="font-size:12px;color:var(--ik-muted);flex-shrink:0">' + item.coll + '</span></a>';
    }).join('');
  }

  function setPaletteOpen(open) {
    var modal = document.getElementById('ik-search-modal');
    if (!modal) return;
    modal.setAttribute('data-open', open ? 'true' : 'false');
    if (open) {
      var input = document.getElementById('ik-palette-input');
      if (input) {
        input.value = '';
        renderPaletteResults('');
        setTimeout(function () { input.focus(); }, 20);
      }
    }
  }

  document.addEventListener('click', function (e) {
    if (e.target.closest('[data-open-palette]')) {
      setPaletteOpen(true);
    } else if (e.target.id === 'ik-search-modal' || e.target.closest('[data-close-palette]')) {
      setPaletteOpen(false);
    }
  });

  document.addEventListener('keydown', function (e) {
    if ((e.metaKey || e.ctrlKey) && (e.key === 'k' || e.key === 'K')) {
      if (document.getElementById('ik-search-modal')) {
        e.preventDefault();
        setPaletteOpen(true);
      }
    } else if (e.key === 'Escape') {
      setPaletteOpen(false);
    }
  });

  var paletteInput = document.getElementById('ik-palette-input');
  if (paletteInput) {
    paletteInput.addEventListener('input', function () {
      renderPaletteResults(paletteInput.value);
    });
  }

  // Docs home inline filter
  var filterInput = document.getElementById('ik-docs-filter');
  if (filterInput) {
    filterInput.addEventListener('input', function () {
      var q = filterInput.value.trim().toLowerCase();
      var words = q.split(/\s+/).filter(Boolean);
      var shownCount = 0;
      document.querySelectorAll('[data-doc-card]').forEach(function (card) {
        var hay = (card.textContent || '').toLowerCase();
        var match = !words.length || words.every(function (w) { return hay.indexOf(w) >= 0; });
        card.hidden = !match;
        if (match) shownCount++;
      });
      var note = document.getElementById('ik-docs-filter-note');
      if (note) {
        note.textContent = q ? (shownCount ? shownCount + ' section' + (shownCount === 1 ? '' : 's') + ' match' : 'No guides match "' + filterInput.value + '".') : '';
      }
    });
  }

  // 8. Article copy-link & copy-markdown buttons
  document.addEventListener('click', function (e) {
    var copyLinkBtn = e.target.closest('[data-copy-link]');
    if (copyLinkBtn && navigator.clipboard) {
      navigator.clipboard.writeText(window.location.href).then(function () {
        var orig = copyLinkBtn.textContent;
        copyLinkBtn.textContent = 'Copied';
        setTimeout(function () { copyLinkBtn.textContent = orig; }, 1600);
      });
    }
    var copyMdBtn = e.target.closest('[data-copy-md]');
    if (copyMdBtn && navigator.clipboard) {
      var main = document.querySelector('main');
      var text = main ? main.innerText.trim() : document.title;
      navigator.clipboard.writeText('# ' + document.title + '\n\n' + text).then(function () {
        var orig = copyMdBtn.textContent;
        copyMdBtn.textContent = 'Copied';
        setTimeout(function () { copyMdBtn.textContent = orig; }, 1600);
      });
    }
  });

  // 9. QR pairing 4-step walkthrough on /docs/pair-a-tablet/
  var qrSteps = document.querySelectorAll('[data-qr-step]');
  if (qrSteps.length) {
    var currentStep = 0;
    function setQrStep(idx) {
      currentStep = Math.max(0, Math.min(qrSteps.length - 1, idx));
      qrSteps.forEach(function (btn, i) {
        var on = i === currentStep;
        btn.setAttribute('aria-current', on ? 'step' : 'false');
        btn.style.background = on ? 'var(--ik-raised)' : 'transparent';
        btn.style.boxShadow = on ? '0 8px 24px rgba(16,32,34,.08), inset 0 0 0 1px var(--ik-line)' : 'none';
      });
      var badge = document.getElementById('ik-qr-step-label');
      if (badge) badge.textContent = 'Step ' + (currentStep + 1) + ' of ' + qrSteps.length;
      document.querySelectorAll('[data-qr-visual]').forEach(function (v) {
        v.hidden = parseInt(v.getAttribute('data-qr-visual'), 10) !== currentStep;
      });
    }
    document.addEventListener('click', function (e) {
      var stepBtn = e.target.closest('[data-qr-step]');
      if (stepBtn) setQrStep(parseInt(stepBtn.getAttribute('data-qr-step'), 10));
      if (e.target.closest('[data-qr-prev]')) setQrStep(currentStep - 1);
      if (e.target.closest('[data-qr-next]')) setQrStep(currentStep + 1);
    });
    setQrStep(0);
  }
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
      status.textContent = 'Check your email and click the link to confirm.';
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
  const cards = '.ik-bento > .ik-card, #compare article, main:not(.ik-art) .ik-card-surface';
  const surfaces = document.querySelectorAll('.ik-hero, #get, ' + cards);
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
    document.querySelectorAll(cards + ', #screens img, main:not(.ik-art) h1:not(.ik-rise)').forEach(el => observer.observe(el));
  }
})();
