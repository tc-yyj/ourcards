'use strict';

// Portable checkout check: no external baseline, packages, browser, or network.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const root = path.resolve(__dirname, '..');
const checked = new Set();
const external = new Set();
const pngHeader = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);

function resource(reference, parent) {
  if (!reference || reference.startsWith('#') || reference.startsWith('data:')) return;
  if (/^(?:[a-z][a-z\d+.-]*:|\/\/)/i.test(reference)) {
    external.add(reference);
    return;
  }
  const name = decodeURIComponent(reference.split(/[?#]/)[0]);
  const target = path.resolve(path.dirname(parent), name);
  const relative = path.relative(root, target);
  assert(relative && !relative.startsWith('..') && !path.isAbsolute(relative), `Reference escapes checkout: ${reference}`);
  assert(fs.existsSync(target) && fs.statSync(target).isFile(), `Missing resource: ${relative}`);
  if (checked.has(target)) return;
  checked.add(target);
  const bytes = fs.readFileSync(target);
  assert(!bytes.subarray(0, 100).toString('utf8').startsWith('version https://git-lfs.github.com/spec/v1'), `LFS content not downloaded: ${relative}`);
  if (path.extname(target).toLowerCase() === '.png') {
    assert(bytes.subarray(0, 8).equals(pngHeader), `Invalid PNG: ${relative}`);
  }
  if (path.extname(target).toLowerCase() === '.css') {
    const text = bytes.toString('utf8');
    for (const match of text.matchAll(/url\(\s*(?:"([^"]*)"|'([^']*)'|([^)]*))\s*\)/g)) {
      resource((match[1] ?? match[2] ?? match[3]).trim(), target);
    }
  }
}

const entry = path.join(root, 'index.html');
for (const match of fs.readFileSync(entry, 'utf8').matchAll(/\b(?:src|href)\s*=\s*["']([^"']+)["']/gi)) resource(match[1], entry);
const sandbox = {window: {}};
vm.runInNewContext(fs.readFileSync(path.join(root, 'assets/sprite-manifest.js'), 'utf8'), sandbox);
assert(sandbox.window.ART_SPRITES, 'Sprite manifest did not load');
for (const poses of Object.values(sandbox.window.ART_SPRITES)) for (const reference of Object.values(poses)) resource(reference, entry);

// Check source artwork too, not only images currently rendered by the scene.
function artwork(directory) {
  for (const item of fs.readdirSync(directory, {withFileTypes: true})) {
    const file = path.join(directory, item.name);
    if (item.isDirectory()) artwork(file);
    else if (item.name.toLowerCase().endsWith('.png')) resource(path.relative(root, file), entry);
  }
}
artwork(path.join(root, 'assets'));

require(path.join(root, 'data.js'));
require(path.join(root, 'engine.js'));
const priorities = ['0103204', '0105203', '0105205', '0105101', '0103203', '0105202', '0103101', '0103201', '0105103', '0105102', '0100101', '0100201'];
const encounters = [];
for (const mode of ['duo', 'trio']) {
  const engine = new globalThis.BattleEngine({mode, seed: 7});
  let actions = 0;
  while (engine.state.phase === 'player' && actions < 100) {
    const choices = [];
    for (const card of engine.state.hand) {
      for (let target = 0; target < engine.state.enemies.length; target++) {
        if (engine.state.enemies[target].hp > 0 && engine.preview(card.uid, target).ok) choices.push({card, target});
      }
    }
    choices.sort((a, b) => priorities.indexOf(a.card.id) - priorities.indexOf(b.card.id) || engine.state.enemies[a.target].hp - engine.state.enemies[b.target].hp);
    const outcome = choices.length ? engine.play(choices[0].card.uid, choices[0].target) : engine.endTurn();
    assert(outcome.ok, `Rejected public action in ${mode}`);
    actions++;
  }
  assert.equal(engine.state.phase, 'victory', `${mode} encounter did not finish successfully`);
  encounters.push({mode, actions, turn: engine.state.turn, phase: engine.state.phase});
}
console.log(JSON.stringify({passed: true, scope: 'checkout resources and independent JS battle smoke check; no browser or Godot parity check', resources: checked.size, externalReferences: [...external], encounters}, null, 2));
