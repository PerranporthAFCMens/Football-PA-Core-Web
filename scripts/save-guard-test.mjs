// Tests match-save-guard.js without a browser: a fake Match Centre and a fake phone.
// Checks that a goal which could not save (no signal) is kept on the phone and is sent
// when Match Centre opens again after the page was closed.
import fs from 'node:fs';
import vm from 'node:vm';

const guard = fs.readFileSync(new URL('../match-save-guard.js', import.meta.url), 'utf8');
let failures = 0;
const check = (ok, msg) => { if (!ok) { failures++; console.error('FAIL save-guard: ' + msg); } };

function phone(storage) {
  // One open Match Centre page. `server` is what the database holds; `online` is the signal.
  const page = { online: false, server: storage.server };
  const el = () => ({ classList: { add() {}, remove() {}, contains() { return false; } }, textContent: '', style: {}, insertAdjacentHTML() {} });
  const ctx = {
    console, setInterval: () => 0, alert() {},
    localStorage: { getItem: k => storage.local[k] ?? null, setItem: (k, v) => { storage.local[k] = String(v); } },
    document: { getElementById: () => el(), createElement: el, querySelector: () => null },
    window: null, addEventListener() {},
    esc: s => String(s), $: () => el(),
    fixture: { id: 'match-1' }, state: null,
  };
  ctx.window = ctx;
  vm.createContext(ctx);
  vm.runInContext(`
    var page = null;
    async function persistMatchEvent(ev) { if (!page.online) throw new Error('Failed to fetch'); page.server.events[ev.id] = { ...ev }; return { id: ev.id }; }
    async function persistSubstitutions(subs) { if (!page.online) throw new Error('Failed to fetch'); for (const s of subs) page.server.subs[s.id] = { ...s }; return {}; }
    async function deletePersistedEvent(ev) { if (!page.online) throw new Error('Failed to fetch'); delete page.server.events[ev.id]; return {}; }
    async function deletePersistedSubstitution(s) { if (!page.online) throw new Error('Failed to fetch'); delete page.server.subs[s.id]; return {}; }
    function requestSave() { return Promise.resolve(); }
    async function syncRemoteState() {}
    async function loadMatch() { state = { events: Object.values(page.server.events) }; }
    async function saveLineupPositions() {}
    function render() {}
    function eventGoalDelta() {}
  `, ctx);
  ctx.page = page;
  vm.runInContext(guard, ctx);
  return { ctx, page };
}

const storage = { local: {}, server: { events: {}, subs: {} } };

// 1. No signal: a goal and a sub fail to save. They are kept on the phone.
{
  const { ctx } = phone(storage);
  await ctx.window.loadMatch();
  await ctx.window.persistMatchEvent({ id: 'goal-1', type: 'goal', minute: 12, text: 'Goal' });
  await ctx.window.persistSubstitutions([{ id: 'sub-1', player_off_id: 'a', player_on_id: 'b', minute: 30 }]);
  const kept = JSON.parse(storage.local['fpa-unsaved-v1'] || '{}')['match-1'] || {};
  check(kept.events?.['goal-1'], 'unsaved goal is not kept on the phone');
  check(kept.subs?.['sub-1'], 'unsaved sub is not kept on the phone');
  check(!storage.server.events['goal-1'], 'goal reached the server with no signal (test set-up is wrong)');
}

// 2. The phone closed the page. Signal is back and Match Centre opens again: both are sent.
{
  const { ctx, page } = phone(storage);
  page.online = true;
  await ctx.window.loadMatch();
  check(storage.server.events['goal-1'], 'goal kept on the phone was not sent when Match Centre opened again');
  check(storage.server.subs['sub-1'], 'sub kept on the phone was not sent when Match Centre opened again');
  check(!storage.local['fpa-unsaved-v1'] || storage.local['fpa-unsaved-v1'] === '{}', 'phone still holds changes that have now saved');
}

// 3. A goal that never saved is deleted: it must not come back on the next retry or reopen.
{
  const { ctx, page } = phone(storage);
  await ctx.window.loadMatch();
  const ev = { id: 'goal-2', type: 'goal', minute: 50, text: 'Goal' };
  await ctx.window.persistMatchEvent(ev);   // no signal, so it is unsaved
  await ctx.window.deletePersistedEvent(ev); // manager removes it
  page.online = true;
  const again = phone(storage);
  again.page.online = true;
  await again.ctx.window.loadMatch();
  check(!storage.server.events['goal-2'], 'a deleted unsaved goal came back after reopening');
}

if (failures) process.exit(1);
console.log('Match Centre save guard tests passed (3 scenarios).');
