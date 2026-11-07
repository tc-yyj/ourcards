/* Meaningful selected-rule checks for the presentation slice, not Godot parity. */
'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const base = path.resolve(__dirname, '..');
require(path.join(base, 'data.js'));
require(path.join(base, 'engine.js'));
const results = [];
const check = (name, fn) => { fn(); results.push({name, passed: true}); };
const fresh = () => new BattleEngine({mode: 'duo', seed: 7});
const arrange = (engine, ids) => {
  const all = [...engine.state.hand, ...engine.state.drawPile, ...engine.state.discardPile, ...engine.state.exhaustPile];
  const selected = ids.map(id => { const at = all.findIndex(c => c.id === id); assert(at >= 0); return all.splice(at, 1)[0]; });
  Object.assign(engine.state, {hand: selected, drawPile: all, discardPile: [], exhaustPile: []});
  return selected;
};
const original = path.resolve(base, '../01_游戏_1.0/09_最新策划与配表/02_最新配表/baseline/data/generated/content.json');
check('All exported card/enemy/bond definitions are byte-equivalent JSON values to frozen source', () => {
  const bytes = fs.readFileSync(original);
  assert.equal(crypto.createHash('sha256').update(bytes).digest('hex'), OURCARDS_DATA.source_sha256);
  const source = JSON.parse(bytes.toString('utf8').replace(/^\uFEFF/, ''));
  for (const card of OURCARDS_DATA.cards) assert.deepEqual(card, source.cards.find(c => c.id === card.id));
  for (const enemy of OURCARDS_DATA.enemies) assert.deepEqual(enemy, source.enemies.find(e => e.id === enemy.id));
  assert.deepEqual(OURCARDS_DATA.bond, source.bonds.find(b => b.id === OURCARDS_DATA.bond.id));
});
check('Curated opening keeps five cards, 3 base energy plus first-turn drum, no silent value edits', () => {
  const e = fresh();
  assert.equal(e.state.energy, 4); assert.equal(e.state.baseEnergy, 3);
  assert.deepEqual(e.state.hand.map(c => c.id), OURCARDS_DATA.fixture.deck.slice(0, 5));
  assert.deepEqual(e.state.enemies.map(en => en.maxHp), [30, 48]);
});
check('Insufficient energy and exact life payment rejection leave every state field untouched', () => {
  const e = fresh();
  const [spring] = arrange(e, ['0103101']);
  e.state.energy = 1;
  let before = e.snapshot();
  assert.equal(e.play(spring.uid, 0).ok, false); assert.deepEqual(e.snapshot(), before);
  e.state.energy = 4; e.state.hp = 5; before = e.snapshot();
  assert.equal(e.play(spring.uid, 0).ok, false); assert.deepEqual(e.snapshot(), before);
});
check('Spring life payment bypasses team block, keeps original 2-cost/5-life/12-AOE/exhaust', () => {
  const e = fresh(); const [spring] = arrange(e, ['0103101']);
  e.state.block = 20; e.state.hp = 30;
  const r = e.play(spring.uid, 0);
  assert.equal(e.state.hp, 25); assert.equal(e.state.block, 20); assert.equal(e.state.energy, 2);
  assert.deepEqual(e.state.enemies.map(x => x.hp), [18, 36]);
  assert.equal(e.state.exhaustPile[0].uid, spring.uid);
  assert.equal(r.events.find(x => x.type === 'payHp').amount, 5);
});
check('Preview runs the same selected effects without changing RNG, card piles, or state', () => {
  const e = fresh(); const before = e.snapshot(), rng = e.rng;
  const card = e.state.hand[0]; const p = e.preview(card.uid, 0);
  assert(p.ok); assert.deepEqual(e.snapshot(), before); assert.equal(e.rng, rng);
  const r = e.play(card.uid, 0);
  const damage = r.events.filter(x => x.type === 'damage').reduce((s, x) => s + x.amount, 0);
  assert.equal(p.damage.reduce((s, x) => s + x.hpLoss, 0), damage);
});
check('Alternating personal cards activates exact 2-block + next-attack-2 + 4-block bond', () => {
  const e = fresh(); const [attack, guard] = arrange(e, ['0103203', '0105203']);
  e.play(attack.uid, 0); const r = e.play(guard.uid, 0);
  assert.equal(e.state.block, 12); assert.equal(e.state.nextAttackFlat, 2); assert.equal(e.state.chain, 'taki');
  assert.equal(r.events.filter(x => x.type === 'bond').length, 1);
  assert.deepEqual(r.events.filter(x => x.type === 'block').map(x => x.amount), [6, 2, 4]);
  assert.equal(e.state.counterCharges, 4); // three positive sources + one specified counter
});
check('An entire multi-hit enemy action consumes only one counter charge and counters heal one actual HP', () => {
  const e = fresh(); e.state.block = 100; e.state._passiveCounters = 30; e._syncCounters();
  const r = e.endTurn();
  const counters = r.events.filter(x => x.type === 'counter');
  assert.equal(counters.length, 2); assert.deepEqual(counters.map(x => x.amount), [3, 3]);
  assert.equal(r.events.filter(x => x.type === 'damage' && x.target === 'party').length, 3);
  assert.equal(e.state.hp, 74); assert.equal(e.state.counterCharges, 0); // charges cleared at round boundary
  assert.equal(e.state.block, 0); assert.equal(e.state.energy, 3);
});
check('Specified next counter is 6, rather than being hidden behind passive 3', () => {
  const e = fresh(); const [guard] = arrange(e, ['0105203']); e.play(guard.uid, 0);
  const r = e.endTurn(); assert.equal(r.events.find(x => x.type === 'counter').raw, 6);
});
check('Next-turn-only teacher resources apply once, then energy resets normally', () => {
  const e = fresh(); const [teacher] = arrange(e, ['0105102']);
  e.play(teacher.uid, 0); e.endTurn();
  assert.equal(e.state.turn, 2); assert.equal(e.state.energy, 5); assert.equal(e.state.hand.length, 7);
  e.endTurn(); assert.equal(e.state.energy, 3); assert.equal(e.state.hand.length, 5);
});
check('Consumed cards never return via ordinary empty-draw refill', () => {
  const e = fresh(); const [night] = arrange(e, ['0105205']);
  e.play(night.uid, 0); e._draw(30, []);
  assert.equal(e.state.exhaustPile.length, 1); assert(!e.state.hand.some(c => c.uid === night.uid));
});
check('Neutral cards break personal chains and do not trigger a new bond', () => {
  const e = fresh(); const [soyo, neutral, taki] = arrange(e, ['0103203', '0100101', '0105203']);
  e.play(soyo.uid, 0); e.play(neutral.uid, 0); const r = e.play(taki.uid, 0);
  assert.equal(r.events.filter(x => x.type === 'bond').length, 0);
});
check('Defeat stops later enemy actions and reset completely restores fixed encounter', () => {
  const e = fresh(); e.state.hp = 1;
  const r = e.endTurn();
  assert.equal(e.state.phase, 'defeat'); assert.equal(r.events.filter(x => x.type === 'enemyAttack').length, 1);
  assert.equal(e.play(e.state.drawPile[0].uid, 0).ok, false);
  e.reset(); assert.deepEqual(e.snapshot(), fresh().snapshot());
});
check('Final enemy death ends resolution immediately, with no end-turn bonus after victory', () => {
  const e = fresh(); const [spring] = arrange(e, ['0103101']); e.state.enemies.forEach(en => en.hp = 1);
  const r = e.play(spring.uid, 0);
  assert.equal(e.state.phase, 'victory'); assert.equal(r.events.at(-1).type, 'victory');
  assert.equal(e.endTurn().ok, false); assert.equal(e.state.exhaustPile[0].uid, spring.uid);
});
const priorities = ['0103204','0105203','0105205','0105101','0103203','0105202','0103101','0103201','0105103','0105102','0100101','0100201'];
for (const mode of ['duo', 'trio']) check(`Full ${mode} fixed encounter can reach victory through only public play/endTurn API`, () => {
  const e = new BattleEngine({mode, seed: 7}); let actions = 0;
  while (e.state.phase === 'player' && actions++ < 100) {
    const options = [];
    for (const c of e.state.hand) for (let target = 0; target < e.state.enemies.length; target++) {
      if (e.state.enemies[target].hp > 0 && e.preview(c.uid, target).ok) options.push({c, target});
    }
    options.sort((a,b) => priorities.indexOf(a.c.id) - priorities.indexOf(b.c.id) || e.state.enemies[a.target].hp - e.state.enemies[b.target].hp);
    if (options.length) e.play(options[0].c.uid, options[0].target); else e.endTurn();
    const instances = [...e.state.hand, ...e.state.drawPile, ...e.state.discardPile, ...e.state.exhaustPile];
    assert.equal(new Set(instances.map(c => c.uid)).size, 12); assert.equal(instances.length, 12);
  }
  assert.equal(e.state.phase, 'victory');
});
const report = {scope: 'Selected rules in a new JS presentation fixture, not native Godot parity or journey balance', source_sha256: OURCARDS_DATA.source_sha256, checks: results, passed: results.length};
fs.mkdirSync(path.join(base, 'evidence'), {recursive: true});
fs.writeFileSync(path.join(base, 'evidence/engine_checks.json'), JSON.stringify(report, null, 2));
console.log(JSON.stringify({passed: results.length, checks: results.map(x => x.name)}, null, 2));
