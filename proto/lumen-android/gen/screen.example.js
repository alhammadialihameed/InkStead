// Template for the screen boards that come next (ported from the Apple Lumen boards).
// Builds out/example/Phone-Today.dc.html: a 412 x 915 compact screen with a working nav bar.
'use strict';
const path = require('path');
const { artboard, write } = require('../kit/page');
const S = require('../kit/shell');
const M = require('./minis');

const body = `<div class="m-frame" style="position:absolute;inset:0;border-radius:0;box-shadow:none">${M.phoneToday({ active: 'today', handlers: { today: 'goToday', notes: 'goNotes', study: 'goStudy', tasks: 'goTasks', voice: 'goVoice' } })}</div>
<sc-if value="{{ toastOn }}" hint-placeholder-val="{{ false }}">${S.snackbar({ text: '{{ toast }}', style: 'position:absolute;inset-inline:16px;bottom:96px' })}</sc-if>`;
const logic = `vals() { const go = (p) => () => this.setState({ toast: p + ' opens here' });
  return { goToday: go('Today'), goNotes: go('Notes'), goStudy: go('Study'), goTasks: go('Tasks'), goVoice: go('Voice'), toastOn: !!this.state.toast, toast: this.state.toast || '' }; }`;
write(path.join(__dirname, '../out/example/Phone-Today.dc.html'), artboard({ title: 'Lumen Android · Phone · Today (example)', w: 412, h: 915, body, logic }));
