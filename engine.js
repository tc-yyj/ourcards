(function(root) {
  'use strict';
  const copy = value => JSON.parse(JSON.stringify(value));
  const owner = card => (card.owner_ids || []).includes('0203101') ? 'soyo' : (card.owner_ids || []).includes('0205101') ? 'taki' : 'neutral';

  class BattleEngine {
    constructor(options = {}) {
      if (!root.OURCARDS_DATA) throw new Error('Missing original card data');
      this.data = root.OURCARDS_DATA;
      this.cards = new Map(this.data.cards.map(card => [card.id, card]));
      this.options = {mode: 'duo', seed: 7, ...options};
      this.reset(this.options);
    }

    reset(options = {}) {
      this.options = {...this.options, ...options};
      this.rng = Number(this.options.seed) >>> 0 || 7;
      this.nextUid = 1;
      const f = this.data.fixture;
      this.state = {
        turn: 1, phase: 'player', hp: f.hp, maxHp: f.maxHp,
        block: 0, energy: f.baseEnergy + f.firstTurnEnergyBonus, baseEnergy: f.baseEnergy,
        hand: [], drawPile: [], discardPile: [], exhaustPile: [],
        enemies: this.data.enemies.slice(0, this.options.mode === 'trio' ? 3 : 2).map((enemy, index) => ({
          uid: `enemy-${index}`, id: enemy.id, name: enemy.name,
          hp: enemy.max_hp, maxHp: enemy.max_hp, block: 0,
          intent: {}, actionIndex: 0
        })),
        roles: {soyo: {strength: 0}, taki: {strength: 0}},
        chain: null, counterCharges: 0, counterBonus: 0,
        nextAttackFlat: 0, soyoActive: false, healed: false,
        scheduledEnergy: 0, scheduledDraw: 0,
        _passiveCounters: 0, _specialCounters: [],
        cardsPlayed: 0
      };
      // This is a curated presentation encounter, not a normal journey opening.
      this.state.drawPile = f.deck.map(id => ({uid: `card-${this.nextUid++}`, id}));
      this._draw(f.drawPerTurn, []);
      this._updateIntents();
      return this.snapshot();
    }

    snapshot() { return copy(this.state); }

    card(uid) {
      const all = [...this.state.hand, ...this.state.drawPile, ...this.state.discardPile, ...this.state.exhaustPile];
      const instance = all.find(card => card.uid === uid);
      if (!instance) return null;
      return {...copy(this.cards.get(instance.id)), uid: instance.uid, instance: copy(instance)};
    }

    _random() {
      this.rng = (Math.imul(this.rng, 1664525) + 1013904223) >>> 0;
      return this.rng / 4294967296;
    }

    _shuffle(pile) {
      for (let i = pile.length - 1; i > 0; i--) {
        const j = Math.floor(this._random() * (i + 1));
        [pile[i], pile[j]] = [pile[j], pile[i]];
      }
    }

    _draw(amount, events) {
      let actual = 0;
      for (let n = 0; n < amount; n++) {
        if (!this.state.drawPile.length && this.state.discardPile.length) {
          this.state.drawPile = this.state.discardPile.splice(0);
          this._shuffle(this.state.drawPile);
        }
        if (!this.state.drawPile.length) break;
        this.state.hand.push(this.state.drawPile.shift());
        actual++;
      }
      if (actual) events.push({type: 'draw', amount: actual});
      return actual;
    }

    _alive() { return this.state.enemies.filter(enemy => enemy.hp > 0); }

    _validate(uid, targetIndex) {
      if (this.state.phase !== 'player') return '当前不是可以出牌的阶段';
      const instance = this.state.hand.find(card => card.uid === uid);
      if (!instance) return '这张牌已不在手牌中';
      const card = this.cards.get(instance.id);
      if (!card) return '这张牌不在本次排练的牌池中';
      if (this.state.energy < card.cost) return `能量不足，需要 ${card.cost} 点能量`;
      const lifeCost = card.operations.filter(op => op.op === 'lose_hp').reduce((sum, op) => sum + op.amount, 0);
      if (this.state.hp <= lifeCost) return `生命必须高于 ${lifeCost}，才能支付这张牌的代价`;
      if (card.operations.some(op => op.op === 'damage' && op.target === 'enemy')) {
        const enemy = this.state.enemies[targetIndex];
        if (!enemy || enemy.hp <= 0) return '请选择一个仍在场的敌人';
      }
      return '';
    }

    preview(uid, targetIndex = 0) {
      const reason = this._validate(uid, targetIndex);
      const card = this.card(uid);
      const result = {ok: !reason, reason, cost: card?.cost ?? 0, damage: [], block: 0, heal: 0, energy: 0, bond: false, summary: ''};
      if (reason) return result;
      const simulation = Object.create(BattleEngine.prototype);
      Object.assign(simulation, {data: this.data, cards: this.cards, options: copy(this.options), state: this.snapshot(), rng: this.rng, nextUid: this.nextUid});
      const played = simulation.play(uid, targetIndex);
      for (const event of played.events) {
        if (event.type === 'damage' && event.target !== 'party') {
          let item = result.damage.find(entry => entry.target === event.target);
          if (!item) {
            item = {target: event.target, amount: event.raw, hits: 0, total: 0, hpLoss: 0, blocked: 0};
            result.damage.push(item);
          }
          item.hits++; item.total += event.raw; item.hpLoss += event.amount; item.blocked += event.blocked;
        } else if (event.type === 'block') result.block += event.amount;
        else if (event.type === 'heal') result.heal += event.amount;
        else if (event.type === 'energy' && event.amount > 0) result.energy += event.amount;
        else if (event.type === 'bond') result.bond = true;
      }
      const parts = [];
      if (result.damage.length) {
        parts.push(result.damage.map(entry => {
          const enemy = this.state.enemies.find(e => e.uid === entry.target);
          return `${enemy.name}：${entry.hits > 1 ? `${entry.amount} × ${entry.hits}` : entry.total} 伤害${entry.blocked ? `（格挡吸收 ${entry.blocked}）` : ''}`;
        }).join('；'));
      }
      if (result.block) parts.push(`格挡 +${result.block}`);
      if (result.heal) parts.push(`实际治疗 +${result.heal}`);
      if (result.energy) parts.push(`获得 ${result.energy} 能量`);
      const lifeCost = card.operations.filter(op => op.op === 'lose_hp').reduce((sum, op) => sum + op.amount, 0);
      if (lifeCost) parts.push(`支付 ${lifeCost} 生命（绕过格挡）`);
      if (result.bond) parts.push('衔接「稳定拍点」，下次攻击 +2');
      if (card.operations.some(op => op.when === 'next_turn_start')) parts.push('下回合额外 2 能量、抽 2 张牌');
      result.summary = parts.join(' · ') || card.description;
      return result;
    }

    play(uid, targetIndex = 0) {
      const before = this.snapshot();
      const reason = this._validate(uid, targetIndex);
      if (reason) return {ok: false, reason, events: [], before, after: before};
      const events = [];
      const index = this.state.hand.findIndex(card => card.uid === uid);
      const instance = this.state.hand.splice(index, 1)[0];
      const card = this.cards.get(instance.id);
      const role = owner(card);
      const context = {
        role, card, targetIndex,
        blockBefore: this.state.block,
        flat: this.state.nextAttackFlat,
        flatConsumed: false
      };
      events.push({type: 'card', role, cardId: card.id, cardName: card.name, cost: card.cost});
      this.state.energy -= card.cost;
      if (card.cost) events.push({type: 'energy', role, amount: -card.cost, total: this.state.energy, payment: true});
      this.state.cardsPlayed++;
      if (role === 'soyo') this.state.soyoActive = true;
      for (const op of card.operations) {
        if (this.state.phase !== 'player') break;
        if (op.when === 'next_turn_start') {
          if (op.op === 'energy') this.state.scheduledEnergy += op.amount;
          if (op.op === 'draw') this.state.scheduledDraw += op.amount;
          continue;
        }
        if (op.condition === 'block_before_play' && context.blockBefore <= 0) continue;
        if (op.condition === 'has_block' && this.state.block <= 0) continue;
        this._operation(op, context, events);
      }
      if (this.state.phase === 'player') {
        if (role !== 'neutral') {
          const previous = this.state.chain;
          if (previous && previous !== role) this._bond(previous, role, events);
          this.state.chain = role;
        } else this.state.chain = null;
      }
      const exhausted = card.operations.some(op => op.op === 'exhaust');
      (exhausted ? this.state.exhaustPile : this.state.discardPile).push(instance);
      this._syncCounters();
      return {ok: true, reason: '', events, before, after: this.snapshot()};
    }

    _operation(op, context, events) {
      const {role, card, targetIndex} = context;
      if (op.op === 'block') this._gainBlock(op.amount, role, events);
      else if (op.op === 'heal') this._heal(op.amount, role, events);
      else if (op.op === 'energy') {
        this.state.energy += op.amount;
        events.push({type: 'energy', role, amount: op.amount, total: this.state.energy});
      } else if (op.op === 'draw') this._draw(op.amount, events);
      else if (op.op === 'lose_hp') {
        this.state.hp -= op.amount;
        events.push({type: 'payHp', role, amount: op.amount, hp: this.state.hp});
      } else if (op.op === 'counter_damage') this.state.counterBonus += op.amount;
      else if (op.op === 'counter') this.state._specialCounters.push(...Array(op.amount).fill(op.damage));
      else if (op.op === 'damage') {
        if (card.type === 'attack' && !context.flatConsumed) {
          this.state.nextAttackFlat = 0;
          context.flatConsumed = true;
        }
        let amount = op.value_from === 'block' ? this.state.block + op.amount : op.amount;
        if (op.condition === 'turn_healed' && this.state.healed) amount += op.bonus || 0;
        if (role !== 'neutral') amount += this.state.roles[role].strength;
        if (card.type === 'attack') amount += context.flat;
        const targets = op.target === 'all_enemies' ? this._alive().map(enemy => enemy.uid) : [this.state.enemies[targetIndex].uid];
        for (const target of targets) {
          for (let hit = 0; hit < (op.hits || 1); hit++) {
            if (this.state.phase !== 'player') return;
            const enemy = this.state.enemies.find(e => e.uid === target);
            if (!enemy || enemy.hp <= 0) break;
            this._enemyDamage(target, amount, role, 'damage', events);
          }
        }
      }
    }

    _gainBlock(amount, role, events) {
      if (amount <= 0) return;
      this.state.block += amount;
      this.state._passiveCounters++;
      this._syncCounters();
      events.push({type: 'block', role, amount, total: this.state.block, counterCharges: this.state.counterCharges});
    }

    _heal(amount, role, events) {
      const actual = Math.max(0, Math.min(amount, this.state.maxHp - this.state.hp));
      if (!actual) return;
      this.state.hp += actual;
      this.state.healed = true;
      events.push({type: 'heal', role, amount: actual, hp: this.state.hp});
    }

    _bond(from, to, events) {
      events.push({type: 'bond', from, to, role: to, name: this.data.bond.name});
      this.state.soyoActive = true;
      for (const op of this.data.bond.operations) {
        if (op.op === 'block') this._gainBlock(op.amount, to, events);
        else if (op.op === 'flat') this.state.nextAttackFlat += op.amount;
      }
    }

    _syncCounters() { this.state.counterCharges = this.state._passiveCounters + this.state._specialCounters.length; }

    _enemyDamage(uid, raw, role, type, events) {
      const enemy = this.state.enemies.find(e => e.uid === uid);
      if (!enemy || enemy.hp <= 0) return;
      const blocked = Math.min(enemy.block, raw);
      enemy.block -= blocked;
      const actual = Math.min(enemy.hp, Math.max(0, raw - blocked));
      enemy.hp -= actual;
      events.push({type, role, source: role, target: uid, raw, amount: actual, hp: enemy.hp, blocked, enemyBlock: enemy.block, hits: 1});
      if (!this._alive().length) {
        this.state.phase = 'victory';
        events.push({type: 'victory'});
      }
    }

    _enemyDefinition(enemy) { return this.data.enemies.find(def => def.id === enemy.id); }

    _supportTarget(enemy) {
      const candidates = this._alive().filter(other => other.uid !== enemy.uid);
      return candidates.sort((a, b) => a.hp / a.maxHp - b.hp / b.maxHp || a.uid.localeCompare(b.uid))[0] || enemy;
    }

    _updateIntents() {
      for (const enemy of this.state.enemies) {
        if (enemy.hp <= 0) continue;
        const action = this._enemyDefinition(enemy).actions[enemy.actionIndex % this._enemyDefinition(enemy).actions.length];
        const target = action.op === 'ally_block' ? this._supportTarget(enemy) : null;
        enemy.intent = {
          kind: action.op, name: action.name,
          damage: action.op === 'attack' ? action.amount : 0,
          hits: action.hits || 1,
          block: ['block', 'ally_block'].includes(action.op) ? action.amount : 0,
          target: target?.uid || (action.op === 'attack' ? 'party' : enemy.uid),
          label: action.op === 'attack' ? `攻击 ${action.amount}${action.hits > 1 ? ` × ${action.hits}` : ''}` : action.op === 'ally_block' ? `支援 ${action.amount} 格挡` : `格挡 ${action.amount}`
        };
      }
    }

    endTurn() {
      const before = this.snapshot();
      if (this.state.phase !== 'player') return {ok: false, reason: '当前不能结束回合', events: [], before, after: before};
      const events = [];
      if (this.state.soyoActive) this._heal(3, 'soyo', events);
      this.state.discardPile.push(...this.state.hand.splice(0));
      this.state.phase = 'enemy';
      for (const enemy of this.state.enemies) {
        if (enemy.hp <= 0 || this.state.phase !== 'enemy') continue;
        enemy.block = 0;
        const intent = enemy.intent;
        if (intent.kind === 'attack') {
          events.push({type: 'enemyAttack', source: enemy.uid, target: 'party', name: enemy.name, amount: intent.damage, hits: intent.hits});
          for (let hit = 0; hit < intent.hits; hit++) {
            const blocked = Math.min(this.state.block, intent.damage);
            this.state.block -= blocked;
            const actual = Math.min(this.state.hp, intent.damage - blocked);
            this.state.hp -= actual;
            events.push({type: 'damage', role: 'enemy', source: enemy.uid, target: 'party', raw: intent.damage, amount: actual, hp: this.state.hp, blocked, block: this.state.block, hits: 1});
            if (this.state.hp <= 0) {
              this.state.phase = 'defeat';
              events.push({type: 'defeat'});
              break;
            }
          }
          if (this.state.phase === 'enemy' && this.state.counterCharges > 0) {
            let amount;
            if (this.state._specialCounters.length) amount = this.state._specialCounters.shift();
            else { this.state._passiveCounters--; amount = 3; }
            amount += this.state.counterBonus;
            this._syncCounters();
            this._enemyDamage(enemy.uid, amount, 'taki', 'counter', events);
            if (this.state.phase !== 'victory') this._heal(1, 'soyo', events);
          }
        } else if (intent.kind === 'block') {
          enemy.block += intent.block;
          events.push({type: 'enemyBlock', source: enemy.uid, target: enemy.uid, amount: intent.block, total: enemy.block});
        } else if (intent.kind === 'ally_block') {
          // Public intent locks this target for the entire player turn.
          const target = this.state.enemies.find(e => e.uid === intent.target);
          if (target && target.hp > 0) {
            target.block += intent.block;
            events.push({type: 'enemyBlock', source: enemy.uid, target: target.uid, amount: intent.block, total: target.block, support: true});
          }
        }
        enemy.actionIndex++;
      }
      if (this.state.phase === 'enemy') {
        this.state.turn++;
        this.state.phase = 'player';
        this.state.block = 0;
        this.state.energy = this.state.baseEnergy + this.state.scheduledEnergy;
        this.state.scheduledEnergy = 0;
        this.state.chain = null;
        this.state.counterBonus = 0;
        this.state.nextAttackFlat = 0;
        this.state._passiveCounters = 0;
        this.state._specialCounters = [];
        this._syncCounters();
        this.state.soyoActive = false;
        this.state.healed = false;
        events.push({type: 'turn', turn: this.state.turn});
        events.push({type: 'energy', role: 'neutral', amount: this.state.energy, total: this.state.energy, reset: true});
        const draw = this.data.fixture.drawPerTurn + this.state.scheduledDraw;
        this.state.scheduledDraw = 0;
        this._draw(draw, events);
        this._updateIntents();
      }
      return {ok: true, reason: '', events, before, after: this.snapshot()};
    }
  }
  root.BattleEngine = BattleEngine;
})(typeof window !== 'undefined' ? window : globalThis);
