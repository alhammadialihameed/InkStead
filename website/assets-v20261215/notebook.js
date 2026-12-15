// SPDX-License-Identifier: GPL-3.0-or-later
(function () {
  const frame = document.getElementById('lecture');
  const mode = document.getElementById('draw-mode');
  const tools = document.getElementById('small-tools');
  const compact = matchMedia('(any-pointer: coarse), (max-width: 820px)');
  function fit() {
    frame.style.transform = 'scale(' + frame.parentElement.clientWidth / 1180 + ')';
  }
  new ResizeObserver(fit).observe(frame.parentElement);
  fit();

  function drawing(active) {
    mode.hidden = !compact.matches;
    mode.setAttribute('aria-pressed', String(active));
    mode.textContent = active ? 'Finish drawing' : 'Enable drawing';
    frame.tabIndex = active ? 0 : -1;
    tools.hidden = mode.hidden || !active;
  }
  mode.onclick = () => drawing(mode.getAttribute('aria-pressed') !== 'true');
  compact.addEventListener('change', () => drawing(!compact.matches));
  drawing(!compact.matches);

  function connect() {
    const doc = frame.contentDocument;
    if (!doc?.querySelector('.d-ink')) return;
    const actions = ['Fountain pen', 'Ballpoint', 'Pencil', 'Highlighter', 'Eraser',
      'Red', 'Royal blue', 'Teal', 'Black', 'Undo', 'Redo', 'Insert', 'Shapes', 'Bookmark this page'];
    tools.replaceChildren();
    for (const button of doc.querySelectorAll('button:not(.d-menu button)')) {
      const name = button.getAttribute('aria-label');
      if (!actions.includes(name) && !name?.startsWith('Colour:')) {
        button.style.visibility = 'hidden';
        button.disabled = true;
      }
    }
    for (const name of actions.slice(0, 12)) {
      const control = document.createElement('button');
      control.textContent = name === 'Insert' ? '+ Add' : name;
      control.onclick = () => doc.querySelector('[aria-label="' + name + '"]').click();
      tools.append(control);
    }
  }
  frame.addEventListener('load', connect);
  connect();
})();
