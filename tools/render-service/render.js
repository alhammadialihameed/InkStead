// SPDX-License-Identifier: GPL-3.0-or-later
//
// The render service's side of the bridge. The app calls
//
//   inkRender.render(jobs)        -> Promise<results>
//   inkRender.renderJson(string)  -> Promise<string>   (the same, as JSON)
//
// with jobs like
//
//   { key, kind: 'inline' | 'display' | 'mermaid', source,
//     theme: 'light' | 'dark' | 'contrast', macros: '{"\\RR":"\\mathbb{R}"}' }
//
// where `key` comes from InkLibrary.renderKey and `macros` from
// InkLibrary.katexMacros. Each result is { key, ok, output, error }: KaTeX
// HTML with MathML for formulas, an SVG string for diagrams. The app stores
// `output` with InkLibrary.renderCachePut(key, output); on an error it keeps
// showing the source.
//
// Results are also posted to the native side when a channel exists, for web
// views that cannot wait on a promise from evaluateJavascript:
//   iOS        window.webkit.messageHandlers.inkRender.postMessage(json)
//   Android    window.InkRenderHost.postResults(json)   (@JavascriptInterface)
//   HarmonyOS  window.inkRenderHost.postResults(json)   (javaScriptProxy)
// together with the `batch` id the app passed to renderJson.

(function () {
  'use strict';

  // No network, ever: the page's policy already says so; this covers web
  // views that ignore a meta policy.
  function blocked() {
    throw new Error('network access is disabled in the render service');
  }
  window.fetch = function () { return Promise.reject(new Error('network access is disabled')); };
  window.XMLHttpRequest = blocked;
  window.WebSocket = blocked;
  window.EventSource = blocked;
  window.Worker = blocked;
  window.SharedWorker = blocked;
  if (navigator.sendBeacon) navigator.sendBeacon = function () { return false; };

  var stage = document.getElementById('stage');
  var mermaidTheme = null;
  var counter = 0;

  // Mermaid themes for the app's three looks. 'contrast' keeps black on
  // white with strong lines.
  function mermaidConfig(theme) {
    var config = {
      startOnLoad: false,
      securityLevel: 'strict',
      htmlLabels: false,
      flowchart: { htmlLabels: false },
      fontFamily: 'system-ui, sans-serif',
      theme: 'default'
    };
    if (theme === 'dark') {
      config.theme = 'dark';
    } else if (theme === 'contrast') {
      config.theme = 'base';
      config.themeVariables = {
        background: '#ffffff',
        primaryColor: '#ffffff',
        primaryTextColor: '#000000',
        primaryBorderColor: '#000000',
        secondaryColor: '#f0f0f0',
        tertiaryColor: '#ffffff',
        lineColor: '#000000',
        textColor: '#000000',
        noteBkgColor: '#ffffff',
        noteTextColor: '#000000',
        noteBorderColor: '#000000'
      };
    }
    return config;
  }

  function parseMacros(macros) {
    if (!macros) return {};
    if (typeof macros === 'object') return Object.assign({}, macros);
    try {
      var parsed = JSON.parse(macros);
      return parsed && typeof parsed === 'object' ? parsed : {};
    } catch (e) {
      return {};
    }
  }

  function renderMath(job) {
    // A fresh copy each time: \gdef in one formula must not leak into the next.
    var html = window.katex.renderToString(job.source, {
      displayMode: job.kind === 'display',
      output: 'htmlAndMathml',
      throwOnError: true,
      trust: false,
      strict: 'ignore',
      macros: parseMacros(job.macros)
    });
    return html;
  }

  async function renderDiagram(job) {
    var theme = job.theme || 'light';
    if (theme !== mermaidTheme) {
      window.mermaid.initialize(mermaidConfig(theme));
      mermaidTheme = theme;
    }
    counter += 1;
    var id = 'ink-mermaid-' + counter;
    try {
      var result = await window.mermaid.render(id, job.source, stage);
      return result.svg;
    } finally {
      // Mermaid leaves its scratch element behind on errors.
      var left = document.getElementById(id) || document.getElementById('d' + id);
      if (left && left.parentNode) left.parentNode.removeChild(left);
      stage.textContent = '';
    }
  }

  async function renderOne(job) {
    var out = { key: job.key || '', ok: false, output: '', error: null };
    try {
      if (job.kind === 'mermaid') {
        out.output = await renderDiagram(job);
      } else if (job.kind === 'inline' || job.kind === 'display') {
        out.output = renderMath(job);
      } else {
        throw new Error('unknown kind ' + job.kind);
      }
      out.ok = true;
    } catch (e) {
      out.error = (e && e.message) ? String(e.message) : String(e);
    }
    return out;
  }

  // Jobs run one after another: Mermaid shares global state.
  var queue = Promise.resolve();

  function render(jobs) {
    var list = Array.isArray(jobs) ? jobs : [jobs];
    var run = queue.then(async function () {
      var results = [];
      for (var i = 0; i < list.length; i++) {
        results.push(await renderOne(list[i] || {}));
      }
      return results;
    });
    queue = run.catch(function () {});
    return run;
  }

  function post(json) {
    try {
      var w = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.inkRender;
      if (w) { w.postMessage(json); return; }
      if (window.InkRenderHost && window.InkRenderHost.postResults) {
        window.InkRenderHost.postResults(json);
        return;
      }
      if (window.inkRenderHost && window.inkRenderHost.postResults) {
        window.inkRenderHost.postResults(json);
      }
    } catch (e) {
      // The promise still carries the results.
    }
  }

  async function renderJson(text, batch) {
    var jobs;
    try {
      jobs = JSON.parse(text);
    } catch (e) {
      jobs = [];
    }
    var results = await render(jobs);
    var json = JSON.stringify({ batch: batch == null ? null : batch, results: results });
    post(json);
    return json;
  }

  window.inkRender = {
    version: '1',
    katex: window.katex ? window.katex.version : null,
    mermaid: window.mermaid ? '12.2.0' : null,
    render: render,
    renderJson: renderJson
  };

  post(JSON.stringify({ ready: true, version: '1' }));
})();
