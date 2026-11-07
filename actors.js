(function () {
  'use strict';

  const escapeHTML = value => String(value == null ? '' : value).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const roles = { soyo: { name: '长崎素世', short: '素世', color: '#b58f70', hair: '#aa7e64', dark: '#785648', eye: '#809cad', uniform: '#213b52' }, taki: { name: '椎名立希', short: '立希', color: '#9e86af', hair: '#51404e', dark: '#392b3c', eye: '#b98cbd', uniform: '#d4ba9b' } };

  // This editable vector rig is an explicit loading fallback, not a generated sprite.
  function heroSVG(role) {
    const r = roles[role];
    const sailor = role === 'soyo';
    return `<svg class="bs-paper-actor" viewBox="0 0 220 300" aria-hidden="true" xmlns="http://www.w3.org/2000/svg">
      <g stroke="#332d35" stroke-width="3" stroke-linecap="round" stroke-linejoin="round">
        <g class="bs-rig-hair-back"><path d="M55 72 C36 111 39 181 31 224 Q40 242 60 222 L70 187 L160 187 Q172 222 183 222 C197 197 181 167 182 109 Q180 42 113 34Z" fill="${r.dark}"/><path d="M56 97 Q30 164 45 222 M174 98 Q194 165 181 216" fill="none" stroke="${r.hair}" stroke-width="10"/></g>
        <g class="bs-rig-leg left"><path d="M82 225 L78 264 L92 270 L102 225" fill="#fae7d9"/><path d="M78 252 L77 276 L94 276 L97 253" fill="#343748"/><path d="M76 274 Q58 286 65 292 L99 291 L97 277" fill="#6d554b"/></g>
        <g class="bs-rig-leg right"><path d="M120 225 L126 267 L140 270 L141 225" fill="#fae7d9"/><path d="M124 253 L127 278 L145 277 L143 252" fill="#343748"/><path d="M125 276 L125 292 L160 292 Q165 283 145 276" fill="#6d554b"/></g>
        <g class="bs-rig-torso"><path d="M79 157 Q109 145 140 156 L154 228 Q112 244 65 227Z" fill="${r.uniform}"/>
          ${sailor ? '<path d="M78 157 L110 175 L140 156 L133 151 L110 161 L85 151Z" fill="#f1eee5"/><path d="M109 173 L94 191 L110 188 L124 194 L117 173" fill="#8c9ba6"/><path d="M72 218 Q111 230 148 218 M70 226 Q111 239 151 226" fill="none" stroke="#e5e9e8" stroke-width="3"/><path d="M91 198 L86 226 M111 198 L112 230 M130 198 L139 226" fill="none" stroke="#142b40" stroke-width="2"/>' : '<path d="M77 156 L108 174 L139 155 L131 148 L108 160 L86 148Z" fill="#f8f7ef"/><path d="M107 169 L89 174 L98 185 L108 176 L121 187 L128 175 L110 169" fill="#bd6369"/><path d="M82 200 L96 200 M127 200 L142 200" stroke="#846d60"/><circle cx="110" cy="194" r="2" fill="#806555"/><circle cx="112" cy="216" r="2" fill="#806555"/>'}
        </g>
        <g class="bs-rig-arm left"><path d="M79 161 Q58 169 52 197 L67 204 L90 175" fill="${r.uniform}"/><path d="M52 195 L49 216 Q55 228 64 217 L69 202" fill="#fae7d9"/><path d="M52 194 L69 201" stroke="#eeeae5" stroke-width="6"/></g>
        <g class="bs-rig-arm right"><path d="M136 160 Q157 167 166 195 L151 202 L128 174" fill="${r.uniform}"/><path d="M151 199 L155 218 Q167 227 174 213 L166 194" fill="#fae7d9"/><path d="M150 200 L167 194" stroke="#eeeae5" stroke-width="6"/></g>
        <g class="bs-rig-head"><path d="M58 74 Q48 23 110 16 Q178 20 180 75 L171 124 Q160 156 114 158 Q70 156 57 121Z" fill="${r.hair}"/><path d="M64 81 Q75 50 110 54 Q156 51 172 86 L170 116 Q163 151 114 154 Q70 151 62 119Z" fill="#fae9dd"/>
          <path d="M57 102 Q43 92 49 119 Q54 129 66 124 M171 102 Q186 93 181 117 Q176 129 168 124" fill="#fae9dd"/>
          <g class="bs-eye-open"><path d="M77 103 Q91 96 103 101 M126 100 Q140 95 152 101" fill="none" stroke-width="4"/><ellipse cx="91" cy="114" rx="9" ry="15" fill="${r.eye}"/><ellipse cx="139" cy="112" rx="9" ry="15" fill="${r.eye}"/><ellipse cx="94" cy="112" rx="3" ry="8" fill="#3b3441" stroke="none"/><ellipse cx="142" cy="110" rx="3" ry="8" fill="#3b3441" stroke="none"/><circle cx="88" cy="106" r="3" fill="#fff" stroke="none"/><circle cx="136" cy="104" r="3" fill="#fff" stroke="none"/></g>
          <g class="bs-eye-hit"><path d="M79 110 L99 115 M131 111 L149 105" fill="none" stroke-width="4"/></g>
          <path class="bs-mouth-calm" d="M109 137 Q118 ${sailor ? '140' : '135'} 125 134" fill="none" stroke-width="2"/><path class="bs-mouth-burst" d="M106 132 L129 130 Q126 149 114 148Z" fill="#a65c66"/>
          <path class="bs-angry-brow" d="M76 93 L103 99 M126 98 L153 90" fill="none" stroke-width="3"/>
          <path d="M58 92 Q48 41 95 24 Q132 11 159 43 Q180 55 176 98 Q151 82 144 57 L137 93 Q116 82 109 47 Q98 83 64 100 L71 73Z" fill="${r.hair}"/>
          <path d="M81 32 Q67 49 66 69 M121 27 Q148 29 158 49" fill="none" stroke="${r.dark}" stroke-width="2"/>
        </g>
      </g>
    </svg>`;
  }

  function enemySVGBase(kind) {
    if (kind === 'stand') return `<svg viewBox="0 0 180 230" class="bs-enemy-art" aria-hidden="true"><g stroke="#2d4654" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"><path d="M90 112 L89 191 M89 178 L51 218 M89 180 L131 218 M89 189 L88 225" fill="none"/><path d="M49 30 L145 36 L139 128 L36 121Z" fill="#395764"/><path d="M56 38 L136 43 L130 117 L45 111Z" fill="#f0e6cb"/><path d="M51 63 L129 68 M50 72 L128 77 M49 81 L127 86 M48 90 L126 95" fill="none" stroke="#9eaa9c" stroke-width="1.5"/><path d="M74 89 L77 53 L98 58 L95 91 M118 75 L120 55" fill="none" stroke-width="3"/><ellipse cx="68" cy="91" rx="8" ry="5" fill="#395764" transform="rotate(-12 68 91)"/><ellipse cx="89" cy="94" rx="8" ry="5" fill="#395764" transform="rotate(-12 89 94)"/><ellipse cx="113" cy="78" rx="7" ry="5" fill="#395764"/><path d="M39 121 L139 128 L145 135 L36 128Z" fill="#b5bca9"/><path class="bs-stand-wave" d="M27 58 Q8 77 21 97 M16 43 Q-8 76 8 111 M151 61 Q168 80 155 103 M162 45 Q187 81 170 117" fill="none" stroke="#77a3a2" stroke-width="3"/><circle cx="89" cy="178" r="5" fill="#c4b68d"/></g></svg>`;
    if (kind === 'speaker') return `<svg viewBox="0 0 180 230" class="bs-enemy-art" aria-hidden="true"><g stroke="#263b48" stroke-width="4" stroke-linejoin="round"><path class="bs-enemy-cable" d="M32 177 Q6 159 19 144 M145 178 Q171 146 160 137" fill="none" stroke="#677986"/><path d="M43 31 L141 26 L149 201 L31 201Z" fill="#405967"/><path d="M45 42 L129 39 L135 187 L43 188Z" fill="#1d303d"/><circle cx="89" cy="84" r="33" fill="#7f9b9e"/><circle cx="89" cy="84" r="22" fill="#314b5a"/><circle cx="89" cy="84" r="10" fill="#ddbb79"/><circle cx="89" cy="153" r="27" fill="#728e93"/><circle cx="89" cy="153" r="16" fill="#294454"/><path d="M51 201 L46 216 M132 201 L137 216"/><path d="M72 18 L90 4 L106 17 M73 114 L104 114" fill="none" stroke="#d7bd87"/></g></svg>`;
    if (kind === 'mirror') return `<svg viewBox="0 0 180 230" class="bs-enemy-art" aria-hidden="true"><g stroke="#354354" stroke-width="4" stroke-linejoin="round"><path d="M40 33 Q90 5 141 34 L147 174 Q123 202 91 210 Q56 198 32 176Z" fill="#bdb7a6"/><path d="M49 43 Q90 23 132 44 L136 165 Q109 189 91 195 Q64 183 43 164Z" fill="#76939c"/><path d="M53 45 L120 178 M75 35 L138 147" stroke="#b7d0cd" stroke-width="7" opacity=".35"/><path d="M70 74 Q93 62 110 76 L117 120 L133 156 Q92 174 51 156 L69 120Z" fill="#415568" opacity=".9"/><path d="M76 88 L89 92 M101 91 L111 86" stroke="#f4dd9f"/><path d="M69 201 L62 220 M116 203 L125 220" fill="none"/></g></svg>`;
    return `<svg viewBox="0 0 180 230" class="bs-enemy-art" aria-hidden="true"><g stroke="#2c3f4c" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"><path d="M64 170 L59 213 L76 217 L88 172 M96 172 L106 215 L125 214 L116 166" fill="#253c4b"/><path d="M56 91 Q89 80 121 91 L128 174 Q89 187 47 174Z" fill="#eef0df"/><path d="M77 91 L91 130 L105 90 M83 132 L100 132" fill="#294556"/><path d="M76 93 L88 102 L101 94 L89 111Z" fill="#bb6e6b"/><path d="M58 94 L29 128 L40 139 L76 111 M117 93 L141 113 L151 101 L128 82" fill="#e6e7d7"/><path d="M142 104 L154 102 L162 92 M153 97 L136 88" fill="none"/><ellipse cx="148" cy="84" rx="27" ry="6" fill="#b2bdb9"/><path d="M55 48 Q58 17 88 20 Q122 18 127 49 L119 78 Q89 94 64 76Z" fill="#45606d"/><path d="M64 48 Q88 37 117 48 L111 68 Q90 81 70 66Z" fill="#e8dcbf"/><path d="M72 53 L81 57 M99 56 L110 51" stroke="#314650"/><path d="M59 214 L42 221 M107 216 L127 222"/></g></svg>`;
  }

  function enemySVG(kind) {
    const shades = {
      waiter: '<g stroke="none"><path d="M111 95 L121 96 L126 171 Q113 177 101 178 L105 145Z" fill="#b3c3ba"/><path d="M59 104 L49 118 L34 132 L40 137 L69 112Z" fill="#c8d4c7"/><path d="M113 47 L117 49 L111 67 L104 70 L108 61Z" fill="#b6ae94"/><path d="M66 173 L75 175 L66 212 L60 211Z" fill="#172d3d"/><path d="M111 173 L117 170 L124 211 L115 211Z" fill="#172d3d"/></g><path d="M58 92 Q78 86 91 89" fill="none" stroke="#fff6d8" stroke-width="2" opacity=".7"/>',
      speaker: '<g stroke="none"><path d="M128 30 L140 28 L147 198 L135 199Z" fill="#263e4b"/><path d="M46 33 L127 29 L130 40 L45 44Z" fill="#718d95"/><path d="M91 63 A22 22 0 0 1 91 106 Q104 89 91 63Z" fill="#213b4a"/><path d="M91 138 A16 16 0 0 1 91 168 Q100 153 91 138Z" fill="#193443"/><path d="M39 191 L135 190 L136 199 L34 199Z" fill="#294450"/></g><path d="M46 45 L44 181" fill="none" stroke="#a2b9ad" stroke-width="2" opacity=".55"/>',
      stand: '<g stroke="none"><path d="M125 37 L144 38 L138 127 L122 125Z" fill="#203d4b"/><path d="M116 43 L135 44 L129 117 L109 115Z" fill="#d0c7ac" opacity=".75"/><path d="M37 123 L140 130 L144 134 L38 129Z" fill="#7f948f"/><path d="M91 137 L93 176 L89 177 L88 139Z" fill="#192f3d"/></g><path d="M52 32 L122 36" fill="none" stroke="#bbcbbb" stroke-width="2" opacity=".65"/>',
      mirror: '<g stroke="none"><path d="M133 34 L141 36 L145 172 Q131 189 116 198 L113 188 L135 165Z" fill="#8a978f"/><path d="M105 86 L111 78 L117 120 L130 154 L116 160 L102 120Z" fill="#2c4254"/></g><path d="M49 35 Q86 18 119 31" fill="none" stroke="#e5e1c5" stroke-width="2" opacity=".7"/>'
    };
    return enemySVGBase(kind).replace('</g></svg>', `${shades[kind] || shades.waiter}</g></svg>`);
  }

  class BattleStage {
    constructor(container, options) {
      if (!container) throw new Error('BattleStage requires a container');
      this.container = container;
      this.onTarget = options && options.onTarget || function () {};
      this.target = 0;
      this.state = null;
      this.generation = 0;
      this.timers = new Set();
      this.animations = new Set();
      this.spriteFailed = new Set();
      this.pendingCaster = null;
      this.pendingBurst = false;
      this.container.classList.add('battle-stage');
      this.container.innerHTML = `<div class="bs-floor-line" aria-hidden="true"></div><div class="bs-team-mark" aria-hidden="true">MyGO!!!!! <span>DECK SESSION</span></div><div class="bs-actors"></div><div class="bs-enemies"></div><div class="bs-fx" aria-hidden="true"></div><div class="bs-cutin" aria-hidden="true"><div class="bs-cutin-line"></div><div class="bs-cutin-face"></div><div class="bs-cutin-copy"><span>長崎そよ</span><strong>为什么要演奏<br>春日影！</strong><i>长崎素世</i></div></div>`;
      this.actorsLayer = container.querySelector('.bs-actors');
      this.enemiesLayer = container.querySelector('.bs-enemies');
      this.fxLayer = container.querySelector('.bs-fx');
      this.cutin = container.querySelector('.bs-cutin');
      this.heroes = {};
      this.enemyNodes = new Map();
      ['soyo', 'taki'].forEach(role => this._mountHero(role));
      this.container.querySelector('.bs-cutin-face').innerHTML = heroSVG('soyo');
      this._motionQuery = typeof matchMedia === 'function' ? matchMedia('(prefers-reduced-motion: reduce)') : { matches: false };
    }

    _mountHero(role) {
      const r = roles[role];
      const element = document.createElement('div');
      element.className = `bs-actor bs-role-${role}`;
      element.dataset.role = role;
      element.dataset.pose = 'idle';
      element.innerHTML = `<div class="bs-shadow"></div><div class="bs-body"><div class="bs-fallback">${heroSVG(role)}</div><img class="bs-sprite" alt="${r.name}" draggable="false"><div class="bs-guard-sign"><svg viewBox="0 0 120 145"><path d="M60 8 L108 27 L100 87 Q88 118 60 135 Q30 117 20 87 L12 27Z"/></svg></div></div><div class="bs-hero-name"><span>${r.name}</span><small class="bs-role-status">力量 0</small></div><div class="bs-role-cue" aria-live="off"></div>`;
      this.actorsLayer.appendChild(element);
      this.heroes[role] = { element, body: element.querySelector('.bs-body'), image: element.querySelector('.bs-sprite'), pose: 'idle' };
      element.querySelector('.bs-sprite').addEventListener('error', () => {
        const item = this.heroes[role];
        this.spriteFailed.add(item.image.getAttribute('src'));
        element.classList.remove('has-sprite');
      });
      element.querySelector('.bs-sprite').addEventListener('load', () => element.classList.add('has-sprite'));
      this._pose(role, 'idle');
    }

    _pose(role, pose) {
      const hero = this.heroes[role];
      if (!hero) return;
      hero.pose = pose;
      hero.element.dataset.pose = pose;
      const manifest = window.ART_SPRITES && window.ART_SPRITES[role];
      const source = manifest && (manifest[pose] || manifest.idle);
      if (source && !this.spriteFailed.has(source)) {
        if (hero.image.getAttribute('src') !== source) hero.image.src = source;
        if (hero.image.complete && hero.image.naturalWidth) hero.element.classList.add('has-sprite');
      } else hero.element.classList.remove('has-sprite');
    }

    refreshAssets() {
      Object.keys(this.heroes).forEach(role => this._pose(role, this.heroes[role].pose));
    }

    _mountEnemy(enemy, index) {
      const button = document.createElement('button');
      button.type = 'button';
      button.className = 'bs-enemy';
      button.dataset.uid = enemy.uid || `enemy-${index}`;
      const kind = /谱架|和声|stand/i.test(enemy.name || enemy.id || '') ? 'stand' : /扩音|音箱|speaker/i.test(enemy.name || enemy.id || '') ? 'speaker' : /镜|伴奏|支援|mirror/i.test(enemy.name || enemy.id || '') ? 'mirror' : index === 1 ? 'speaker' : index === 2 ? 'mirror' : 'waiter';
      button.dataset.kind = kind;
      button.innerHTML = `<div class="bs-enemy-intent"><span class="bs-intent-symbol">↗</span><span class="bs-intent-label"></span></div><div class="bs-enemy-preview"></div><div class="bs-enemy-shadow"></div><div class="bs-enemy-body">${enemySVG(kind)}</div><div class="bs-target-ring"></div><div class="bs-enemy-info"><strong class="bs-enemy-name"></strong><div class="bs-enemy-health"><i></i><span></span></div><span class="bs-enemy-block"></span></div><span class="bs-target-label">当前目标</span>`;
      button.addEventListener('click', () => {
        if (!this.state || !this.state.enemies[index] || this.state.enemies[index].hp <= 0) return;
        this.setTarget(index);
        this.onTarget(index);
      });
      this.enemiesLayer.appendChild(button);
      this.enemyNodes.set(button.dataset.uid, button);
      return button;
    }

    setState(state) {
      if (!state) return;
      this.state = state;
      const enemies = state.enemies || [];
      const ids = enemies.map((e, i) => e.uid || `enemy-${i}`);
      for (const [uid, node] of this.enemyNodes) {
        if (!ids.includes(uid)) { node.remove(); this.enemyNodes.delete(uid); }
      }
      this.container.dataset.enemies = String(enemies.length);
      enemies.forEach((enemy, index) => {
        const uid = enemy.uid || `enemy-${index}`;
        const node = this.enemyNodes.get(uid) || this._mountEnemy(enemy, index);
        node.style.setProperty('--slot', index);
        node.style.left = enemies.length >= 3 ? `${62 + index * 15}%` : `${66 + index * 18}%`;
        node.classList.toggle('is-dead', enemy.hp <= 0);
        node.disabled = enemy.hp <= 0;
        node.setAttribute('aria-label', `${enemy.name}，生命${enemy.hp}/${enemy.maxHp}，${this._intentText(enemy.intent)}`);
        node.querySelector('.bs-enemy-name').textContent = enemy.name || '敌人';
        node.querySelector('.bs-intent-label').textContent = enemy.hp > 0 ? this._intentText(enemy.intent) : '已退场';
        const supportive = enemy.intent && /shield|block|support|buff|guard/.test(enemy.intent.kind);
        node.querySelector('.bs-intent-symbol').textContent = supportive ? '◇' : '↗';
        node.querySelector('.bs-enemy-intent').classList.toggle('is-support', !!supportive);
        node.querySelector('.bs-enemy-health i').style.width = `${Math.max(0, Math.min(100, enemy.hp / Math.max(1, enemy.maxHp) * 100))}%`;
        node.querySelector('.bs-enemy-health span').textContent = `${Math.max(0, enemy.hp)} / ${enemy.maxHp}`;
        node.querySelector('.bs-enemy-block').textContent = enemy.block > 0 ? `◇ 格挡 ${enemy.block}` : '';
      });
      if (!enemies[this.target] || enemies[this.target].hp <= 0) this.target = Math.max(0, enemies.findIndex(e => e.hp > 0));
      this.setTarget(this.target);
      for (const role of ['soyo', 'taki']) {
        const value = state.roles && state.roles[role] || {};
        this.heroes[role].element.querySelector('.bs-role-status').textContent = `力量 ${value.strength || 0}${role === 'taki' && state.counterCharges ? ` · 反击 ${state.counterCharges}` : ''}`;
      }
      this.container.classList.toggle('is-terminal', state.phase === 'victory' || state.phase === 'defeat');
      this.refreshAssets();
    }

    _intentText(intent) {
      if (!intent) return '准备行动';
      if (intent.label) return intent.label;
      if (/block|shield|guard|support/.test(intent.kind || '')) return `支援 · 格挡 ${intent.block || intent.amount || 0}`;
      return `攻击 ${intent.damage || intent.amount || 0}${intent.hits > 1 ? ` × ${intent.hits}` : ''}`;
    }

    setTarget(index) {
      this.target = index;
      if (!this.state) return;
      this.state.enemies.forEach((enemy, i) => {
        const node = this.enemyNodes.get(enemy.uid || `enemy-${i}`);
        if (!node) return;
        const selected = i === index && enemy.hp > 0;
        node.classList.toggle('is-targeted', selected);
        node.setAttribute('aria-pressed', String(selected));
      });
    }

    setPreview(preview) {
      this.preview = preview;
      this.container.classList.toggle('has-preview', !!preview && preview.ok !== false);
      this.enemyNodes.forEach(node => {
        node.classList.remove('is-preview-target');
        node.querySelector('.bs-enemy-preview').textContent = '';
      });
      if (!preview || preview.ok === false || !Array.isArray(preview.damage)) return;
      preview.damage.forEach(item => {
        const index = typeof item.target === 'number' ? item.target : this.state.enemies.findIndex(e => e.uid === item.target);
        const enemy = this.state && this.state.enemies[index];
        const node = enemy && this.enemyNodes.get(enemy.uid || `enemy-${index}`);
        if (!node) return;
        const damage = item.total != null ? item.total : (item.amount || 0) * (item.hits || 1);
        node.classList.add('is-preview-target');
        node.querySelector('.bs-enemy-preview').textContent = `预计 −${damage}${item.hits > 1 ? ` · ${item.hits}段` : ''}`;
      });
    }

    _delay(ms, generation) {
      if (generation !== this.generation) return Promise.resolve(false);
      return new Promise(resolve => {
        const record = { id: 0, resolve };
        record.id = setTimeout(() => { this.timers.delete(record); resolve(generation === this.generation); }, Math.max(0, ms));
        this.timers.add(record);
      });
    }

    async _waapi(element, keyframes, options, generation) {
      if (!element || generation !== this.generation) return false;
      if (!element.animate || this._motionQuery.matches) return this._delay(Math.min(80, options.duration || 80), generation);
      const animation = element.animate(keyframes, Object.assign({ easing: 'cubic-bezier(.2,.7,.3,1)', fill: 'none' }, options));
      this.animations.add(animation);
      try { await animation.finished; } catch (_) {} finally { this.animations.delete(animation); }
      return generation === this.generation;
    }

    _point(target) {
      let node;
      if (target === 'party' || target === 'player') return { x: 28, y: 50 };
      if (this.heroes[target]) return { x: target === 'soyo' ? 18 : 35, y: 48 };
      node = this.enemyNodes.get(target);
      if (!node && typeof target === 'number' && this.state && this.state.enemies[target]) node = this.enemyNodes.get(this.state.enemies[target].uid);
      if (!node) return { x: 66, y: 45 };
      const parentRect = this.container.getBoundingClientRect(), rect = node.getBoundingClientRect();
      return { x: (rect.left + rect.width / 2 - parentRect.left) / parentRect.width * 100, y: (rect.top + rect.height * .52 - parentRect.top) / parentRect.height * 100 };
    }

    _float(text, target, type) {
      const point = this._point(target);
      const node = document.createElement('div');
      node.className = `bs-float bs-float-${type || 'damage'}`;
      node.style.left = `${point.x}%`;
      node.style.top = `${point.y}%`;
      node.textContent = text;
      this.fxLayer.appendChild(node);
      this._delay(850, this.generation).then(() => node.remove());
    }

    _pulse(target, type) {
      const point = this._point(target);
      const node = document.createElement('div');
      node.className = `bs-impact bs-impact-${type || 'hit'}`;
      node.style.left = `${point.x}%`;
      node.style.top = `${point.y}%`;
      node.innerHTML = type === 'heal' ? '<span>+</span>' : '<i></i><i></i><i></i><i></i>';
      this.fxLayer.appendChild(node);
      this._delay(500, this.generation).then(() => node.remove());
    }

    _cue(role, text) {
      const hero = this.heroes[role];
      if (!hero) return;
      const cue = hero.element.querySelector('.bs-role-cue');
      cue.textContent = text;
      cue.classList.remove('is-visible');
      void cue.offsetWidth;
      cue.classList.add('is-visible');
      this._delay(700, this.generation).then(() => cue.classList.remove('is-visible'));
    }

    _finishCaster() {
      if (!this.pendingCaster || this.pendingBurst) return;
      this._pose(this.pendingCaster, 'idle');
      this.pendingCaster = null;
    }

    async settle(options) {
      const generation = this.generation;
      const speed = Math.max(.15, Number(options && options.speed) || 1);
      const caster = this.pendingCaster;
      if (caster && this.heroes[caster]) {
        await this._waapi(this.heroes[caster].body, [{ transform: 'translateX(3px) rotate(1deg)' }, { transform: 'translateX(0) rotate(0)' }], { duration: 100 / speed }, generation);
      }
      if (generation !== this.generation) return;
      this.pendingCaster = null;
      this.pendingBurst = false;
      this.cutin.classList.remove('is-visible');
      this.container.classList.remove('is-burst');
      this._pose('soyo', 'idle');
      this._pose('taki', 'idle');
    }

    async animate(event, options) {
      if (!event) return;
      options = options || {};
      const generation = this.generation;
      const speed = Math.max(.15, Number(options.speed) || 1);
      const duration = value => value / speed;
      let role = event.role || event.owner || 'soyo';
      if (role === '0203101') role = 'soyo';
      if (role === '0205101') role = 'taki';
      const hero = this.heroes[role];

      if (event.type === 'card') {
        if (!hero) { await this._delay(duration(100), generation); return; }
        this.pendingCaster = role;
        this.pendingBurst = event.cardId === '0103101';
        if (event.cardId === '0103101') {
          this._pose('soyo', 'prepare');
          this.container.classList.add('is-burst');
          this.cutin.classList.add('is-visible');
          const source = window.ART_SPRITES && window.ART_SPRITES.soyo && window.ART_SPRITES.soyo.burst;
          const cutinFace = this.container.querySelector('.bs-cutin-face');
          cutinFace.classList.remove('has-portrait');
          cutinFace.innerHTML = heroSVG('soyo');
          if (source && !this.spriteFailed.has(source)) {
            const portrait = document.createElement('img');
            portrait.alt = '';
            portrait.src = source;
            portrait.addEventListener('load', () => cutinFace.classList.add('has-portrait'), { once: true });
            portrait.addEventListener('error', () => { portrait.remove(); cutinFace.classList.remove('has-portrait'); }, { once: true });
            cutinFace.classList.remove('has-portrait');
            cutinFace.appendChild(portrait);
            if (portrait.complete && portrait.naturalWidth) cutinFace.classList.add('has-portrait');
          }
          await this._delay(duration(280), generation);
          if (generation !== this.generation) return;
          this._pose('soyo', 'burst');
          await this._waapi(hero.body, [{ transform: 'translateX(-8px) rotate(-3deg)' }, { transform: 'translateX(16px) rotate(3deg)', offset: .45 }, { transform: 'translateX(0) rotate(0)' }], { duration: duration(720) }, generation);
          if (generation !== this.generation) return;
          this.cutin.classList.remove('is-visible');
          await this._delay(duration(160), generation);
          if (generation !== this.generation) return;
          return;
        }
        this._pose(role, 'prepare');
        this._cue(role, event.cardName || '行动');
        await this._delay(duration(role === 'taki' ? 65 : 95), generation);
        if (generation !== this.generation) return;
        this._pose(role, 'action');
        await this._waapi(hero.body, role === 'taki' ? [{ transform: 'translateX(-5px) rotate(-2deg)' }, { transform: 'translateX(17px) rotate(3deg)', offset: .45 }, { transform: 'translateX(0)' }] : [{ transform: 'translateX(-2px)' }, { transform: 'translateX(8px) rotate(1deg)', offset: .55 }, { transform: 'translateX(0)' }], { duration: duration(180) }, generation);
        return;
      }

      if (event.type === 'damage' || event.type === 'counter') {
        const target = event.target == null ? 'party' : event.target;
        const isParty = target === 'party' || target === 'player';
        const targetNode = isParty ? this.heroes.taki.body : this.enemyNodes.get(target);
        if (event.type === 'counter') { this._pose('taki', 'action'); this._cue('taki', '反击'); }
        else if (isParty) this._pose('taki', event.blocked > 0 && !event.amount ? 'guard' : 'hit');
        if (event.blocked > 0) this._float(`◇ ${event.blocked}`, isParty ? 'taki' : target, 'block');
        if (event.amount > 0) this._float(`−${event.amount}`, isParty ? 'taki' : target, event.type === 'counter' ? 'counter' : 'damage');
        this._pulse(isParty ? 'taki' : target, event.blocked && !event.amount ? 'guard' : event.type === 'counter' ? 'counter' : 'hit');
        await this._waapi(targetNode, [{ transform: 'translateX(0)' }, { transform: `translateX(${isParty ? -9 : 9}px) rotate(${isParty ? -2 : 3}deg)`, filter: 'brightness(1.5)', offset: .3 }, { transform: 'translateX(0)', filter: 'brightness(1)' }], { duration: duration(170) }, generation);
        if (generation === this.generation) {
          if (isParty || event.type === 'counter') this._pose('taki', 'idle');
          if (!isParty) this._finishCaster();
        }
        return;
      }

      if (event.type === 'block') {
        role = hero ? role : 'taki';
        const heldBurst = this.pendingBurst && role === 'soyo';
        if (!heldBurst) this._pose(role, 'guard');
        this._float(`◇ +${event.amount || 0}`, role, 'block');
        this._pulse(role, 'guard');
        await this._delay(duration(150), generation);
        if (generation === this.generation) {
          if (!heldBurst) this._pose(role, 'idle');
          this._finishCaster();
        }
        return;
      }

      if (event.type === 'heal') {
        if (!(event.amount > 0)) return;
        const healRole = hero ? role : 'soyo';
        const heldBurst = this.pendingBurst && healRole === 'soyo';
        if (!heldBurst) this._pose(healRole, 'action');
        this._float(`+${event.amount}`, 'soyo', 'heal');
        this._pulse('soyo', 'heal');
        await this._delay(duration(120), generation);
        if (generation === this.generation) {
          if (!heldBurst) this._pose(healRole, 'idle');
          this._finishCaster();
        }
        return;
      }

      if (event.type === 'energy') {
        if (!(event.amount > 0)) return;
        this._float(`+${event.amount} 能量`, hero ? role : 'soyo', 'energy');
        await this._delay(duration(100), generation);
        return;
      }

      if (event.type === 'bond') {
        this.container.classList.add('is-bond');
        this._cue('soyo', event.name || '稳定拍点');
        this._cue('taki', '羁绊响应');
        await this._delay(duration(260), generation);
        if (generation === this.generation) this.container.classList.remove('is-bond');
        return;
      }

      if (event.type === 'enemyAttack') {
        const uid = event.source || event.enemyUid || event.enemy || 'enemy-0';
        const enemy = this.enemyNodes.get(uid);
        if (enemy) {
          enemy.classList.add('is-attacking');
          await this._waapi(enemy.querySelector('.bs-enemy-body'), [{ transform: 'translateX(0) rotate(0)' }, { transform: 'translateX(6px) rotate(3deg)', offset: .25 }, { transform: 'translateX(-24px) rotate(-6deg)', offset: .6 }, { transform: 'translateX(0)' }], { duration: duration(270) }, generation);
          if (generation === this.generation) enemy.classList.remove('is-attacking');
        } else await this._delay(duration(130), generation);
        return;
      }

      if (event.type === 'lose_hp' || event.type === 'payHp' || event.type === 'hpCost') {
        this._float(`−${event.amount} 生命支付`, hero ? role : 'soyo', 'payment');
        await this._delay(duration(120), generation);
        return;
      }

      if (event.type === 'victory') {
        this._pose('soyo', 'action'); this._pose('taki', 'guard');
        this._cue('soyo', '演出继续');
        await this._delay(duration(200), generation);
      } else if (event.type === 'defeat') {
        this._pose('soyo', 'hit'); this._pose('taki', 'hit');
        await this._delay(duration(200), generation);
      } else if (event.type === 'turn') {
        this._pose('soyo', 'idle'); this._pose('taki', 'idle');
        await this._delay(duration(70), generation);
      }
    }

    reset() {
      this.generation += 1;
      this.pendingCaster = null;
      this.pendingBurst = false;
      this.timers.forEach(record => { clearTimeout(record.id); record.resolve(false); });
      this.timers.clear();
      this.animations.forEach(animation => animation.cancel());
      this.animations.clear();
      this.fxLayer.innerHTML = '';
      this.cutin.classList.remove('is-visible');
      this.container.classList.remove('is-burst', 'is-bond', 'has-preview');
      this.container.querySelectorAll('.is-attacking,.is-visible').forEach(node => node.classList.remove('is-attacking', 'is-visible'));
      this._pose('soyo', 'idle'); this._pose('taki', 'idle');
      this.setPreview(null);
    }

    destroy() { this.reset(); this.container.innerHTML = ''; this.container.classList.remove('battle-stage'); }
  }

  window.BattleStage = BattleStage;
})();
