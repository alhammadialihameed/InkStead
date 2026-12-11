const L = require('./lib');
class X {
  componentDidMount() { this._tick = setInterval(() => this.setState({ n: (this.state.n || 0) + 1 }), 200); }
  vals() {
    const items = ['a','b','c'].map((k,i) => ({ k, cls: this.state.pick === k ? 'on' : '', pick: () => this.setState({ pick: k }) }));
    return { items, q: this.state.q, typed: (e) => this.setState({ q: e.target.value }), n: this.state.n || 0, deep: { a: { b: 'deep ok' } },
      is: this.flags(['home','deck'], this.state.scr), goDeck: this.go('deck'), back: this.back(), toastOn: !!this.state.toast, toast: this.state.toast, tt: this.toastH('Saved') };
  }
}
const body = `<div style="padding:40px">${L.each('items','it',`<button class="chip {{ it.cls }}" onClick="{{ it.pick }}">{{ it.k }}</button>`)}
<input class="input" aria-label="q" value="{{ q }}" onInput="{{ typed }}"><div>typed: {{ q }} tick {{ n }} {{ deep.a.b }}</div>
${L.when('is.home','<button onClick="{{ goDeck }}">to deck</button>')}${L.when('is.deck','<button onClick="{{ back }}">back home</button>')}<button onClick="{{ tt }}">toast</button></div>${L.toastSlot()}`;
const html = L.page.artboard({ title: 't', w: 402, h: 600, state: { scr: 'home', q: '', pick: null }, body, logic: L.logicFrom(X) });
require('fs').writeFileSync('/tmp/claude-1000/-home-aliha-Dev-InkStead/e8582b42-6bde-4b6f-b29e-474fd5f0fad9/scratchpad/t/T.dc.html', html);
