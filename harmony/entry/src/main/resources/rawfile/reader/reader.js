// SPDX-License-Identifier: GPL-3.0-or-later
//
// The EPUB reader inside ArkWeb (DOC-08, DOC-09): pagination through CSS columns (readium-css
// when it is packaged, reader-fallback.css otherwise), page turns by tap and swipe, the reading
// location as a Readium locator (text quote plus progression, the format all Inkstead apps
// share; an in-document CFI path is kept only to hold the spot across setting changes), text selection, and highlights drawn as a layer of
// boxes over the text (the same idea as Readium's decorations). It talks to the app through the
// `inksteadHost` object (javaScriptProxy), with JSON strings both ways, and the app calls
// `InksteadReader.*` through runJavaScript. JavaScript in the book itself stays off: ArkWeb
// only runs this file, which the app injects.

(function () {
  'use strict';

  var host = window.inksteadHost;
  var cfg = { paginated: true, rtl: false, style: '', highlights: [] };
  var page = 0;
  var layer = null;
  var flashTimer = 0;
  var selectionTimer = 0;
  var touchStart = null;
  var textMap = null;

  function send(name, value) {
    try {
      if (host && typeof host[name] === 'function') {
        host[name](typeof value === 'string' ? value : JSON.stringify(value));
      }
    } catch (e) {
      // The app is gone (closing); nothing to do.
    }
  }

  function scroller() {
    return document.scrollingElement || document.documentElement;
  }

  function pageWidth() {
    return window.innerWidth;
  }

  function pageCount() {
    if (!cfg.paginated) {
      var h = window.innerHeight;
      return Math.max(1, Math.ceil(scroller().scrollHeight / h));
    }
    return Math.max(1, Math.round(scroller().scrollWidth / pageWidth()));
  }

  function currentPage() {
    if (!cfg.paginated) {
      return Math.round(scroller().scrollTop / window.innerHeight);
    }
    return Math.round(Math.abs(scroller().scrollLeft) / pageWidth());
  }

  function showPage(n) {
    page = Math.max(0, Math.min(pageCount() - 1, n));
    if (cfg.paginated) {
      // In a right-to-left book the columns run to the left: scrollLeft is negative.
      scroller().scrollLeft = (cfg.rtl ? -1 : 1) * page * pageWidth();
    } else {
      scroller().scrollTop = page * window.innerHeight;
    }
    reportLocation();
  }

  function next() {
    if (currentPage() + 1 < pageCount()) {
      showPage(currentPage() + 1);
    } else {
      send('onEdge', 'next');
    }
  }

  function previous() {
    if (currentPage() > 0) {
      showPage(currentPage() - 1);
    } else {
      send('onEdge', 'previous');
    }
  }

  // CFI (EPUB Canonical Fragment Identifier), the part after "!". Element children count 2, 4,
  // 6, ...; text between them counts 1, 3, 5, ...; offsets are characters in that text.

  function stepsTo(node) {
    var steps = [];
    var current = node;
    while (current && current !== document.documentElement) {
      var parent = current.parentNode;
      if (!parent) {
        break;
      }
      var elementIndex = 0;
      var step = 0;
      for (var i = 0; i < parent.childNodes.length; i++) {
        var child = parent.childNodes[i];
        if (child.nodeType === 1) {
          elementIndex++;
        }
        if (child === current) {
          step = child.nodeType === 1 ? elementIndex * 2 : elementIndex * 2 + 1;
          break;
        }
      }
      steps.unshift(step);
      current = parent;
    }
    return steps;
  }

  function pointPath(node, offset) {
    var steps = stepsTo(node);
    var out = steps.map(function (s) { return '/' + s; }).join('');
    // A text offset counts from the start of the run of text nodes this node is in.
    if (node.nodeType === 3) {
      var before = 0;
      var prev = node.previousSibling;
      while (prev && prev.nodeType === 3) {
        before += prev.nodeValue.length;
        prev = prev.previousSibling;
      }
      out += ':' + (before + offset);
    }
    return { steps: steps, text: out };
  }

  function rangeCfi(range) {
    var a = pointPath(range.startContainer, range.startOffset);
    var b = pointPath(range.endContainer, range.endOffset);
    var common = 0;
    while (common < a.steps.length - 1 && common < b.steps.length - 1 && a.steps[common] === b.steps[common]) {
      common++;
    }
    var prefix = a.steps.slice(0, common).map(function (s) { return '/' + s; }).join('');
    var restA = a.text.substring(prefix.length);
    var restB = b.text.substring(prefix.length);
    return prefix + ',' + restA + ',' + restB;
  }

  function resolvePoint(path) {
    // "/4/2/1:12" -> [node, offset]
    var offset = 0;
    var colon = path.indexOf(':');
    if (colon >= 0) {
      offset = parseInt(path.substring(colon + 1), 10) || 0;
      path = path.substring(0, colon);
    }
    var steps = path.split('/').filter(function (s) { return s.length > 0; })
      .map(function (s) { return parseInt(s.replace(/\[.*\]$/, ''), 10); });
    var node = document.documentElement;
    for (var i = 0; i < steps.length; i++) {
      var step = steps[i];
      var elementIndex = 0;
      var found = null;
      var children = node.childNodes;
      for (var j = 0; j < children.length; j++) {
        var child = children[j];
        if (child.nodeType === 1) {
          elementIndex++;
          if (step === elementIndex * 2) {
            found = child;
            break;
          }
        } else if (child.nodeType === 3 && step === elementIndex * 2 + 1) {
          found = child;
          break;
        }
      }
      if (!found) {
        break;
      }
      node = found;
    }
    // Walk the run of text nodes to the one that holds the offset.
    while (node && node.nodeType === 3 && offset > node.nodeValue.length && node.nextSibling &&
      node.nextSibling.nodeType === 3) {
      offset -= node.nodeValue.length;
      node = node.nextSibling;
    }
    if (node.nodeType === 3) {
      offset = Math.min(offset, node.nodeValue.length);
    } else {
      offset = Math.min(offset, node.childNodes.length);
    }
    return [node, offset];
  }

  function resolveCfi(inner) {
    try {
      var parts = inner.split(',');
      var range = document.createRange();
      if (parts.length === 3) {
        var start = resolvePoint(parts[0] + parts[1]);
        var end = resolvePoint(parts[0] + parts[2]);
        range.setStart(start[0], start[1]);
        range.setEnd(end[0], end[1]);
      } else {
        var p = resolvePoint(inner);
        range.setStart(p[0], p[1]);
        range.collapse(true);
      }
      return range;
    } catch (e) {
      return null;
    }
  }

  function pageOfRect(rect) {
    if (!cfg.paginated) {
      return Math.floor((rect.top + scroller().scrollTop) / window.innerHeight);
    }
    var x = cfg.rtl ? pageWidth() - rect.right : rect.left;
    return Math.floor((x + Math.abs(scroller().scrollLeft)) / pageWidth());
  }

  function firstVisibleRange() {
    var x = cfg.rtl ? pageWidth() - 24 : 24;
    var y = 24;
    var r = document.caretRangeFromPoint ? document.caretRangeFromPoint(x, y) : null;
    if (!r) {
      r = document.createRange();
      r.setStart(document.body, 0);
    }
    return r;
  }

  // Readium locators: a highlight or a position is found again by its text with the words
  // before and after it, and by its progression in the chapter when the text is gone.

  function squashChar(c) {
    return /\s/.test(c);
  }

  /** The chapter's text with whitespace runs squashed to one space, and where each character is. */
  function chapterText() {
    if (textMap) {
      return textMap;
    }
    var out = [];
    var nodes = [];
    var offsets = [];
    var lastSpace = true;
    var walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT, null);
    var node = walker.nextNode();
    while (node) {
      var v = node.nodeValue || '';
      for (var i = 0; i < v.length; i++) {
        var c = v.charAt(i);
        if (squashChar(c)) {
          if (lastSpace) {
            continue;
          }
          c = ' ';
          lastSpace = true;
        } else {
          lastSpace = false;
        }
        out.push(c);
        nodes.push(node);
        offsets.push(i);
      }
      node = walker.nextNode();
    }
    textMap = { text: out.join(''), nodes: nodes, offsets: offsets };
    return textMap;
  }

  function squash(s) {
    return String(s || '').replace(/\s+/g, ' ');
  }

  function sameEnd(a, b) {
    var n = 0;
    while (n < a.length && n < b.length && a.charAt(a.length - 1 - n) === b.charAt(b.length - 1 - n)) {
      n++;
    }
    return n;
  }

  function sameStart(a, b) {
    var n = 0;
    while (n < a.length && n < b.length && a.charAt(n) === b.charAt(n)) {
      n++;
    }
    return n;
  }

  /** The range of a locator's text: the match whose context fits best, nearest its progression. */
  function resolveQuote(loc) {
    var q = squash(loc.highlight).trim();
    if (!q) {
      return null;
    }
    var map = chapterText();
    var hay = map.text;
    var needle = q;
    if (hay.indexOf(needle) < 0) {
      hay = hay.toLowerCase();
      needle = q.toLowerCase();
    }
    var before = squash(loc.before);
    var after = squash(loc.after);
    var progression = Number(loc.progression) || 0;
    var best = -1;
    var bestScore = -Infinity;
    var at = hay.indexOf(needle);
    var tries = 0;
    while (at >= 0 && tries < 1000) {
      var score = sameEnd(hay.substring(Math.max(0, at - before.length - 1), at), before) +
        sameStart(hay.substring(at + needle.length, at + needle.length + after.length + 1), after) -
        Math.abs(at / Math.max(1, hay.length) - progression) * 20;
      if (score > bestScore) {
        bestScore = score;
        best = at;
      }
      at = hay.indexOf(needle, at + 1);
      tries++;
    }
    if (best < 0) {
      return null;
    }
    var last = best + needle.length - 1;
    var range = document.createRange();
    range.setStart(map.nodes[best], map.offsets[best]);
    range.setEnd(map.nodes[last], map.offsets[last] + 1);
    return range;
  }

  /** Readium's progression: how far into the chapter the page (or range) is, 0..1. */
  function progressionOfRange(range) {
    var count = pageCount();
    var rects = range.getClientRects();
    var rect = rects.length > 0 ? rects[0] : range.getBoundingClientRect();
    return count > 0 ? Math.max(0, Math.min(1, pageOfRect(rect) / count)) : 0;
  }

  function showProgression(p) {
    var count = pageCount();
    showPage(Math.min(count - 1, Math.floor((Number(p) || 0) * count + 0.0001)));
  }

  function reportLocation() {
    var count = pageCount();
    var n = currentPage();
    var first = firstVisibleRange();
    send('onLocation', {
      cfi: pointPath(first.startContainer, first.startOffset).text,
      text: squash(textAround(first, false, 64)).trim(),
      progression: count > 0 ? n / count : 0,
      page: n,
      pages: count
    });
  }

  // Selection

  function textAround(range, before, length) {
    var n = length || 32;
    try {
      var r = document.createRange();
      if (before) {
        r.setStart(document.body, 0);
        r.setEnd(range.startContainer, range.startOffset);
        var t = r.toString();
        return t.substring(Math.max(0, t.length - n));
      }
      r.setStart(range.endContainer, range.endOffset);
      r.setEnd(document.body, document.body.childNodes.length);
      return r.toString().substring(0, n);
    } catch (e) {
      return '';
    }
  }

  function reportSelection() {
    var sel = window.getSelection();
    if (!sel || sel.rangeCount === 0 || sel.isCollapsed) {
      send('onSelection', '');
      return;
    }
    var range = sel.getRangeAt(0);
    var rect = range.getBoundingClientRect();
    send('onSelection', {
      text: sel.toString(),
      cfi: rangeCfi(range),
      before: textAround(range, true),
      after: textAround(range, false),
      progression: progressionOfRange(range),
      x: rect.left + rect.width / 2,
      y: rect.top
    });
  }

  // Highlights

  function ensureLayer() {
    if (!layer || !layer.parentNode) {
      layer = document.createElement('div');
      layer.id = 'inkstead-highlights';
      document.body.appendChild(layer);
    }
    return layer;
  }

  function drawHighlights() {
    var l = ensureLayer();
    l.innerHTML = '';
    var sx = scroller().scrollLeft;
    var sy = scroller().scrollTop;
    (cfg.highlights || []).forEach(function (h) {
      var range = resolveQuote(h);
      if (!range && h.cfi) {
        range = resolveCfi(h.cfi);
      }
      if (!range) {
        return;
      }
      var rects = range.getClientRects();
      for (var i = 0; i < rects.length; i++) {
        var r = rects[i];
        if (r.width < 1 || r.height < 1) {
          continue;
        }
        var box = document.createElement('div');
        box.className = 'inkstead-hl';
        box.dataset.id = h.id;
        box.style.left = (r.left + sx) + 'px';
        box.style.top = (r.top + sy) + 'px';
        box.style.width = r.width + 'px';
        box.style.height = r.height + 'px';
        box.style.backgroundColor = h.color;
        l.appendChild(box);
      }
      if (h.note && rects.length > 0) {
        var mark = document.createElement('div');
        mark.className = 'inkstead-note';
        mark.dataset.id = h.id;
        mark.style.left = (rects[0].left + sx - 14) + 'px';
        mark.style.top = (rects[0].top + sy) + 'px';
        l.appendChild(mark);
      }
    });
  }

  function highlightAt(x, y) {
    var boxes = document.querySelectorAll('#inkstead-highlights .inkstead-hl, #inkstead-highlights .inkstead-note');
    for (var i = 0; i < boxes.length; i++) {
      var r = boxes[i].getBoundingClientRect();
      if (x >= r.left - 2 && x <= r.right + 2 && y >= r.top - 2 && y <= r.bottom + 2) {
        return boxes[i].dataset.id;
      }
    }
    return null;
  }

  function flashRange(range) {
    var rects = range.getClientRects();
    var l = ensureLayer();
    var sx = scroller().scrollLeft;
    var sy = scroller().scrollTop;
    for (var i = 0; i < rects.length; i++) {
      var box = document.createElement('div');
      box.className = 'inkstead-flash';
      box.style.left = (rects[i].left + sx) + 'px';
      box.style.top = (rects[i].top + sy) + 'px';
      box.style.width = rects[i].width + 'px';
      box.style.height = rects[i].height + 'px';
      l.appendChild(box);
    }
    clearTimeout(flashTimer);
    flashTimer = setTimeout(drawHighlights, 1500);
  }

  function findText(query) {
    var q = query.toLowerCase();
    var walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT, null);
    var node = walker.nextNode();
    while (node) {
      var at = node.nodeValue.toLowerCase().indexOf(q);
      if (at >= 0) {
        var range = document.createRange();
        range.setStart(node, at);
        range.setEnd(node, at + query.length);
        return range;
      }
      node = walker.nextNode();
    }
    return null;
  }

  // Input: taps on the outer quarters turn pages, swipes too; a tap on a highlight opens it.

  function onTouchStart(e) {
    if (e.touches.length === 1) {
      touchStart = { x: e.touches[0].clientX, y: e.touches[0].clientY, t: Date.now() };
    } else {
      touchStart = null;
    }
  }

  function onTouchEnd(e) {
    var s = touchStart;
    touchStart = null;
    if (!s || e.changedTouches.length === 0) {
      return;
    }
    var t = e.changedTouches[0];
    var dx = t.clientX - s.x;
    var dy = t.clientY - s.y;
    var sel = window.getSelection();
    if (sel && !sel.isCollapsed) {
      clearTimeout(selectionTimer);
      selectionTimer = setTimeout(reportSelection, 250);
      return;
    }
    if (cfg.paginated && Math.abs(dx) > 50 && Math.abs(dx) > Math.abs(dy) * 1.5 && Date.now() - s.t < 600) {
      // Swipe left goes forward in a left-to-right book, backward in a right-to-left one.
      if ((dx < 0) !== cfg.rtl) {
        next();
      } else {
        previous();
      }
      e.preventDefault();
      return;
    }
    if (Math.abs(dx) < 10 && Math.abs(dy) < 10 && Date.now() - s.t < 300) {
      var id = highlightAt(t.clientX, t.clientY);
      if (id) {
        send('onHighlightTap', { id: id, x: t.clientX, y: t.clientY });
        e.preventDefault();
        return;
      }
      var link = e.target && e.target.closest ? e.target.closest('a[href]') : null;
      if (link) {
        return;
      }
      var w = pageWidth();
      if (t.clientX < w * 0.25) {
        cfg.rtl ? next() : previous();
        e.preventDefault();
      } else if (t.clientX > w * 0.75) {
        cfg.rtl ? previous() : next();
        e.preventDefault();
      } else {
        send('onTapCenter', '');
      }
    }
  }

  function onKey(e) {
    if (e.key === 'ArrowRight' || e.key === 'PageDown' || e.key === ' ') {
      cfg.rtl && e.key === 'ArrowRight' ? previous() : next();
      e.preventDefault();
    } else if (e.key === 'ArrowLeft' || e.key === 'PageUp') {
      cfg.rtl && e.key === 'ArrowLeft' ? next() : previous();
      e.preventDefault();
    }
  }

  function onLinkClick(e) {
    var link = e.target && e.target.closest ? e.target.closest('a[href]') : null;
    if (!link) {
      return;
    }
    e.preventDefault();
    send('onLink', { href: link.getAttribute('href') || '', type: link.getAttribute('epub:type') || '' });
  }

  function applySettings() {
    var root = document.documentElement;
    root.setAttribute('style', cfg.style || '');
    root.classList.toggle('inkstead-scroll', !cfg.paginated);
    root.classList.toggle('inkstead-rtl', !!cfg.rtl);
    if (cfg.rtl && !root.getAttribute('dir')) {
      root.setAttribute('dir', 'rtl');
    }
    // Variables the fallback stylesheet reads when readium-css is not packaged.
    root.style.setProperty('--inkstead-bg', cfg.background || '#ffffff');
    root.style.setProperty('--inkstead-text', cfg.text || '#121212');
    root.style.setProperty('--inkstead-font-scale', String(cfg.fontScale || 1));
    root.style.setProperty('--inkstead-columns', String(cfg.columns || 1));
    if (cfg.font) {
      root.style.setProperty('--inkstead-font', cfg.font);
    }
    if (cfg.lineHeight) {
      root.style.setProperty('--inkstead-line-height', String(cfg.lineHeight));
    }
  }

  function goToTarget(target) {
    if (!target) {
      showPage(0);
      return;
    }
    if (target.kind === 'end') {
      showPage(pageCount() - 1);
    } else if (target.kind === 'cfi') {
      var range = resolveCfi(target.value);
      if (range) {
        var rects = range.getClientRects();
        var rect = rects.length > 0 ? rects[0] : range.getBoundingClientRect();
        showPage(pageOfRect(rect));
        if (target.flash) {
          flashRange(range);
        }
        return;
      }
      showPage(0);
    } else if (target.kind === 'locator') {
      var loc = JSON.parse(target.value);
      var quoted = resolveQuote(loc);
      if (quoted) {
        showPage(pageOfRect(quoted.getClientRects().length > 0 ? quoted.getClientRects()[0] :
          quoted.getBoundingClientRect()));
        if (target.flash) {
          flashRange(quoted);
        }
        return;
      }
      showProgression(loc.progression);
    } else if (target.kind === 'progression') {
      showProgression(target.value);
    } else if (target.kind === 'fragment') {
      var el = document.getElementById(target.value);
      showPage(el ? pageOfRect(el.getBoundingClientRect()) : 0);
    } else if (target.kind === 'find') {
      var found = findText(target.value);
      if (found) {
        showPage(pageOfRect(found.getBoundingClientRect()));
        flashRange(found);
        return;
      }
      showPage(0);
    } else {
      showPage(0);
    }
  }

  window.InksteadReader = {
    /** First call after the chapter loaded: settings, highlights and where to go. */
    init: function (json) {
      var c = typeof json === 'string' ? JSON.parse(json) : json;
      cfg = c;
      textMap = null;
      applySettings();
      if (!window.__inksteadListening) {
        window.__inksteadListening = true;
        document.addEventListener('touchstart', onTouchStart, { passive: true });
        document.addEventListener('touchend', onTouchEnd, { passive: false });
        document.addEventListener('keydown', onKey);
        document.addEventListener('click', onLinkClick, true);
        document.addEventListener('selectionchange', function () {
          clearTimeout(selectionTimer);
          selectionTimer = setTimeout(reportSelection, 600);
        });
        window.addEventListener('resize', function () {
          var p = currentPage();
          setTimeout(function () {
            showPage(p);
            drawHighlights();
          }, 50);
        });
      }
      // Let the layout settle (fonts, images) before measuring pages.
      setTimeout(function () {
        goToTarget(c.target);
        drawHighlights();
        send('onReady', { pages: pageCount() });
      }, 60);
    },
    /** New settings keep the reading spot: the first visible text before and after. */
    settings: function (json) {
      var c = JSON.parse(json);
      var keep = pointPath(firstVisibleRange().startContainer, firstVisibleRange().startOffset).text;
      cfg.style = c.style;
      cfg.paginated = c.paginated;
      cfg.background = c.background;
      cfg.text = c.text;
      cfg.fontScale = c.fontScale;
      cfg.font = c.font;
      cfg.lineHeight = c.lineHeight;
      cfg.columns = c.columns;
      applySettings();
      setTimeout(function () {
        goToTarget({ kind: 'cfi', value: keep });
        drawHighlights();
      }, 80);
    },
    highlights: function (json) {
      cfg.highlights = JSON.parse(json);
      drawHighlights();
    },
    goTo: function (json) {
      goToTarget(JSON.parse(json));
    },
    next: next,
    previous: previous,
    clearSelection: function () {
      var sel = window.getSelection();
      if (sel) {
        sel.removeAllRanges();
      }
    }
  };
}());
