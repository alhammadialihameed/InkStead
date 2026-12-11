const L = require('./lib');
class X {
  vals() {
    return { q: this.state.q, typed: (e) => this.setState({ q: e.target.value }), kd: (e) => { if (e.key === 'Enter') this.setState({ got: (this.state.got || '') + '[' + this.state.q + ']', q: '' }); }, got: this.state.got || '-', x2: this.state.q ? 300 : 50, gst: this.state.q ? 'opacity:1;transition:opacity .3s' : 'opacity:.2;transition:opacity .3s' };
  }
}
const body = `<div style="padding:40px"><input class="input" aria-label="q" value="{{ q }}" onInput="{{ typed }}" onKeyDown="{{ kd }}"><div id="got">got {{ got }}</div><svg width="400" height="100"><g style="{{ gst }}"><line x1="10" y1="10" x2="{{ x2 }}" y2="50" stroke="red" stroke-width="4"/></g></svg></div>`;
const html = L.page.artboard({ title: 't', w: 402, h: 600, state: { q: '' }, body, logic: L.logicFrom(X) });
require('fs').mkdirSync('/tmp/claude-1000/-home-aliha-Dev-InkStead/e8582b42-6bde-4b6f-b29e-474fd5f0fad9/scratchpad/t', {recursive:true});
require('fs').writeFileSync('/tmp/claude-1000/-home-aliha-Dev-InkStead/e8582b42-6bde-4b6f-b29e-474fd5f0fad9/scratchpad/t/T2.dc.html', html);
