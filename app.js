(() => {
  'use strict';
  const $ = id => document.getElementById(id);
  const clone = value => JSON.parse(JSON.stringify(value));
  const esc = value => String(value ?? '').replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
  const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
  const icons = {
    shield:'<path d="M42 5 65 14v16c0 13-11 20-23 26C30 50 19 43 19 30V14Z"/><path d="m30 29 8 8 17-18"/>',
    strike:'<path d="m27 49 28-37 5 5-26 39Z"/><path d="m22 40 19 14M28 49l-9 12M48 9l7-5M63 24l9-1M57 36l9 6"/>',
    heart:'<path d="M42 52 20 30C2 8 29 0 42 19 55 0 82 8 64 30Z"/><path d="M42 24v18M33 33h18"/>',
    cup:'<path d="M23 21h37v11c0 12-8 17-18 17s-19-5-19-17Z"/><path d="M60 23c20-5 20 18 0 16M16 54h54M32 15c-9-7 9-8 0-15M47 15c-9-7 9-8 0-15"/>',
    energy:'<path d="m46 3-23 31h17l-5 25 28-34H46Z"/><path d="M15 8 9 4M70 50l6 7M12 45l-7 3M70 11l7-4"/>',
    pressure:'<path d="M42 4 18 52h48Z"/><path d="M21 48h42M42 42 57 19M36 15h12M32 24h7M28 33h7"/><circle cx="42" cy="42" r="4"/>',
    spring:'<path d="M8 32c8 0 8-20 16-20s8 40 16 40S48 5 56 5s8 27 20 27"/><path d="M13 22v20M69 15v34"/><path d="m34 7 3 6m13 39 3 7"/>',
    bond:'<path d="M15 36c-18-18 5-38 21-21l13 14c17 17-7 38-23 21l-5-5M63 25c18 18-5 38-21 21L29 32C12 15 36-6 52 11l5 5"/>',
    moon:'<path d="M53 6c-15 19-10 35 9 41C33 68 5 30 28 10c-4 18 14 31 25-4Z"/><path d="m68 7 2 6 6 2-6 2-2 6-2-6-6-2 6-2Z"/>'
  };
  let engine, stage, visual, busy=false, selectedTarget=0, hovered=null, speed=1, muted=false, demoRunning=false, logs=[], totalCards=0, modalOpen=false, sceneMode='duo', generation=0, toastTimer, audio;
  const owner = card => (card.owner_ids || []).includes('0203101') ? 'soyo' : (card.owner_ids || []).includes('0205101') ? 'taki' : 'neutral';
  const ownerName = role => role==='soyo'?'素世':role==='taki'?'立希':'无色';
  function definition(instance) {
    const c = engine.card(instance.uid);
    return c?.definition || c?.card || c || window.OURCARDS_DATA?.cards?.find(x=>x.id===instance.id) || instance;
  }
  function cardIcon(card) {
    let key=card.type==='attack'?'strike':'shield';
    if(card.id==='0103101')key='spring';
    else if(card.id==='0105101')key='pressure';
    else if(card.id==='0105205')key='moon';
    else if(card.id==='0103202')key='cup';
    else if(card.operations?.some(o=>o.op==='bond'))key='bond';
    else if(card.type!=='attack'&&card.operations?.some(o=>o.op==='heal'))key='heart';
    else if(card.operations?.some(o=>o.op==='energy'))key='energy';
    const secondary=card.type==='attack'&&card.operations?.some(o=>o.op==='heal')?`<g transform="translate(51 39) scale(.29)">${icons.heart}</g>`:'';
    return `<svg viewBox="0 0 84 64" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${icons[key]}${secondary}</svg>`;
  }
  function sound(type) {
    if(muted)return;
    try {
      audio ||= new (window.AudioContext || window.webkitAudioContext)();
      if(audio.state==='suspended')audio.resume();
      const at=audio.currentTime, osc=audio.createOscillator(), gain=audio.createGain();
      const tones={card:[392,261],block:[293,440],damage:[145,72],counter:[330,180],heal:[523,784],energy:[659,988],bond:[440,880],victory:[523,1046],enemyAttack:[130,86],turn:[330,392]};
      const f=tones[type]||[240,200];
      osc.type=type==='damage'?'triangle':'sine';osc.frequency.setValueAtTime(f[0],at);osc.frequency.exponentialRampToValueAtTime(f[1],at+.14);
      gain.gain.setValueAtTime(.0001,at);gain.gain.exponentialRampToValueAtTime(type==='damage'?.07:.035,at+.012);gain.gain.exponentialRampToValueAtTime(.0001,at+.2);
      osc.connect(gain);gain.connect(audio.destination);osc.start(at);osc.stop(at+.22);
    }catch(_){}
  }
  function resize(){const scale=Math.min(innerWidth/1280,innerHeight/720);$('game').style.transform=`translate(-50%,-50%) scale(${scale})`;$('game').dataset.small=scale<.86?'true':'false';}
  function toast(message){clearTimeout(toastTimer);$('toast').textContent=message;$('toast').classList.add('show');toastTimer=setTimeout(()=>$('toast').classList.remove('show'),2200);}
  function bump(id){const el=$(id);el.classList.remove('hud-bump');void el.offsetWidth;el.classList.add('hud-bump');}
  function renderHUD(s){
    $('hp-value').innerHTML=`${Math.max(0,s.hp)} <small>/ ${s.maxHp}</small>`;$('hp-fill').style.width=`${Math.max(0,s.hp)/s.maxHp*100}%`;
    $('block-value').textContent=s.block;$('energy-value').textContent=s.energy;$('energy-recovery').textContent=`每回合恢复 ${s.baseEnergy ?? 3}`;
    $('turn-value').textContent=String(s.turn).padStart(2,'0');$('phase-label').textContent=busy&&s.phase==='enemy'?'敌方行动':s.phase==='victory'?'合奏完成':s.phase==='defeat'?'排练结束':'你的回合';
    $('draw-count').textContent=s.drawPile?.length??0;$('discard-count').textContent=s.discardPile?.length??0;$('exhaust-count').textContent=s.exhaustPile?.length??0;
    $('hand-count').textContent=`${s.hand?.length??0} 张手牌`;$('counter-chip').innerHTML=`反击待命 <b>${s.counterCharges??0}</b>`;
    $('chain-soyo').classList.toggle('active',s.chain==='soyo');$('chain-taki').classList.toggle('active',s.chain==='taki');$('chain-soyo').classList.toggle('next',s.chain==='taki');$('chain-taki').classList.toggle('next',s.chain==='soyo');
    $('chain-link').textContent=s.chain?'→':'──';
    $('bond-description').textContent=s.chain?`下一张${s.chain==='soyo'?'立希':'素世'}个人牌，可衔接「稳定拍点」`:'交替打出个人牌，衔接「稳定拍点」';
    $('end-turn').disabled=busy||modalOpen||s.phase!=='player';
  }
  function renderHand(s){
    const count=s.hand.length, overlap=count>5?Math.min(38,(count-5)*13):0;
    $('hand').innerHTML=s.hand.map((inst,i)=>{
      const card=definition(inst), role=owner(card), pre=engine.preview(inst.uid,selectedTarget), angle=(i-(count-1)/2)*1.8,y=Math.abs(i-(count-1)/2)*3;
      const rules=esc(card.description||'').replace(/(\d+)/g,'<strong>$1</strong>');
      return `<button class="card ${!pre.ok?'unavailable':''}" data-uid="${esc(inst.uid)}" data-owner="${role}" aria-label="${esc(card.name)}，${card.cost}能量。${esc(card.description)}" style="--card-r:${angle}deg;--card-y:${y}px;--card-z:${i+1};margin-left:${i?-overlap+4:4}px"><div class="card-cost">${card.cost}</div><div class="card-header"><span class="card-title ${card.name.length>8?'long':''}">${esc(card.name)}</span></div><div class="card-art">${cardIcon(card)}</div><div class="card-rules">${rules}</div><div class="card-bottom"><span>${ownerName(role)} · ${card.type==='attack'?'攻击':card.type==='power'?'能力':'技能'}</span><span class="card-shortcut">${i<9?i+1:''}</span></div></button>`;
    }).join('');
    $('hand').querySelectorAll('.card').forEach(el=>{
      el.addEventListener('mouseenter',()=>showPreview(el.dataset.uid,el));el.addEventListener('focus',()=>showPreview(el.dataset.uid,el));
      el.addEventListener('mouseleave',clearPreview);el.addEventListener('blur',clearPreview);el.addEventListener('click',()=>play(el.dataset.uid));
    });
  }
  function render(s=engine.snapshot()){visual=clone(s);renderHUD(s);stage.setState(s);stage.setTarget(selectedTarget);renderHand(s);}
  function showPreview(uid,element){
    if(busy||modalOpen)return;hovered=uid;const p=engine.preview(uid,selectedTarget),card=definition({uid});
    stage.setPreview(p);let text=p.summary || '';
    if(!text){const bits=[];if(p.damage?.length)bits.push(p.damage.map(x=>`${engine.state.enemies[x.target]?.name||'目标'}：${x.amount}伤害${x.hits>1?` × ${x.hits}`:''}`).join(' · '));if(p.block)bits.push(`格挡 +${p.block}`);if(p.heal)bits.push(`治疗 +${p.heal}`);if(p.energy)bits.push(`能量 +${p.energy}`);if(p.bond)bits.push('衔接稳定拍点');text=bits.join(' · ')||card.description;}
    $('preview').innerHTML=`<div class="preview-title">${esc(card.name)} · 消耗 ${p.cost??card.cost} 能量</div><div class="${p.ok?'':'preview-warning'}">${esc(p.ok?text:p.reason)}</div>`;
    $('preview').hidden=false;
    const targetLeft=element?Number(element.offsetLeft)+157:400;$('preview').style.left=`${Math.min(790,Math.max(170,targetLeft-60))}px`;
  }
  function clearPreview(){hovered=null;$('preview').hidden=true;stage?.setPreview(null);}
  function setTarget(index){if(busy||modalOpen)return;const enemy=engine.state.enemies[index];if(!enemy||enemy.hp<=0)return;selectedTarget=index;stage.setTarget(index);if(hovered)showPreview(hovered);renderHand(engine.state);}
  function messageFor(e){
    if(e.type==='card')return `${ownerName(e.role)} · ${e.cardName}`;
    if(e.type==='damage')return e.target==='party'?`受到 ${e.amount} 点伤害${e.blocked?`，格挡吸收 ${e.blocked}`:''}`:`${engine.state.enemies.find(x=>x.uid===e.target)?.name||'敌人'} 受到 ${e.amount} 点伤害`;
    if(e.type==='counter')return `立希反击 · ${e.amount} 点伤害`;
    if(e.type==='block')return `获得 ${e.amount} 点格挡`;
    if(e.type==='heal')return `恢复 ${e.amount} 点生命`;
    if(e.type==='energy')return `能量 ${e.amount>=0?'+':''}${e.amount}`;
    if(e.type==='bond')return `素世 × 立希 · 稳定拍点`;
    if(e.type==='enemyAttack')return `${e.name||'敌人'} 发起攻击`;
    if(e.type==='turn')return `第 ${e.turn} 回合`;
    if(e.type==='victory')return '合奏完成';if(e.type==='defeat')return '排练结束';return '';
  }
  function applyVisual(e){
    if(e.type==='energy'){visual.energy=e.total??visual.energy+e.amount;bump('energy-value');}
    if(e.type==='block'){visual.block=e.total??visual.block+e.amount;bump('block-value');}
    if(e.type==='heal'){visual.hp=e.hp??Math.min(visual.maxHp,visual.hp+e.amount);bump('hp-value');}
    if(e.type==='loseHp'||e.type==='lose_hp'||e.type==='payHp'){visual.hp=e.hp??visual.hp-e.amount;bump('hp-value');}
    if((e.type==='damage'||e.type==='counter')&&e.target==='party'){visual.hp=e.hp??Math.max(0,visual.hp-e.amount);if(e.block!==undefined)visual.block=e.block;else if(e.blocked)visual.block=Math.max(0,visual.block-e.blocked);bump('hp-value');}
    else if(e.type==='damage'||e.type==='counter'){const enemy=visual.enemies.find(x=>x.uid===e.target);if(enemy)enemy.hp=e.hp??Math.max(0,enemy.hp-e.amount);}
    if(e.type==='bond')visual.chain=e.to;
    renderHUD(visual);stage.setState(visual);stage.setTarget(selectedTarget);
  }
  async function present(result,token){
    visual=clone(result.before||visual);
    for(const e of result.events||[]){
      if(token!==generation)return;
      const text=messageFor(e);if(text){logs.push({turn:visual.turn,text});if(logs.length>180)logs.shift();}
      if(e.type==='card'&&e.cardId==='0103101')$('action-caption').classList.remove('visible');
      else if(e.type==='card'||e.type==='bond'||e.type==='counter'){ $('action-caption').textContent=text;$('action-caption').classList.add('visible');}
      if(e.type==='turn'){const ann=$('turn-announcement');ann.textContent=`第 ${e.turn} 回合`;ann.classList.remove('show');void ann.offsetWidth;ann.classList.add('show');}
      sound(e.type);
      try{await stage.animate(e,{speed,muted});}catch(err){console.error('Animation error',err);}
      if(token!==generation)return;applyVisual(e);
    }
    if(token!==generation)return;
    if(stage.settle)await stage.settle({speed});
    if(token!==generation)return;
    $('action-caption').classList.remove('visible');
    if(!engine.state.enemies[selectedTarget]||engine.state.enemies[selectedTarget].hp<=0)selectedTarget=Math.max(0,engine.state.enemies.findIndex(e=>e.hp>0));
    busy=false;render(result.after||engine.snapshot());
    if(engine.state.phase==='victory'||engine.state.phase==='defeat'){demoRunning=false;$('demo-button').textContent='▶ 演示';await sleep(350/speed);if(token===generation)showResult();}
  }
  async function play(uid){
    if(busy||modalOpen||engine.state.phase!=='player')return false;
    const result=engine.play(uid,selectedTarget);if(!result.ok){toast(result.reason||'当前无法打出');return false;}
    busy=true;totalCards++;clearPreview();$('hand').querySelector(`[data-uid="${uid}"]`)?.classList.add('casting');renderHUD(visual);await present(result,generation);return true;
  }
  async function endTurn(){if(busy||modalOpen||engine.state.phase!=='player')return false;clearPreview();const result=engine.endTurn();if(!result.ok){toast(result.reason);return false;}busy=true;visual.phase='enemy';renderHUD(visual);$('instruction').textContent='敌方正在行动…';await present(result,generation);$('instruction').textContent='悬停查看 · 点击出牌 · 点击敌人切换目标';return true;}
  function modal(html,kind=''){demoRunning=false;$('demo-button').textContent='▶ 演示';clearPreview();modalOpen=true;$('dialog').className=`dialog ${kind}`;$('dialog').innerHTML=html;$('overlay').hidden=false;renderHUD(engine.state);$('dialog').querySelector('.close-dialog')?.addEventListener('click',closeModal);$('dialog').querySelector('button')?.focus();}
  function closeModal(){modalOpen=false;$('overlay').hidden=true;renderHUD(engine.state);}
  function titleHtml(eyebrow,title){return `<button class="close-dialog" aria-label="关闭">×</button><span class="eyebrow">${eyebrow}</span><h2>${title}</h2>`;}
  function showResult(){const win=engine.state.phase==='victory';sound(win?'victory':'damage');modal(`${titleHtml('REHEARSAL COMPLETE',win?'这一次，接住了彼此。':'稍作休息，再来一次。')}<div class="result-mark">${win?'♪':'↺'}</div><p>${win?'甲板上的合奏告一段落。':'每次出牌，都是下一次合奏的准备。'}</p><div class="result-stats"><div><b>${engine.state.turn}</b><span>战斗回合</span></div><div><b>${totalCards}</b><span>打出卡牌</span></div><div><b>${Math.max(0,engine.state.hp)}</b><span>剩余生命</span></div></div><button id="retry-result" class="action-button">再排练一次</button><button id="trio-result" class="secondary-button">切换${sceneMode==='duo'?'三敌':'双敌'}排练</button>`,'result');$('retry-result').onclick=()=>restart();$('trio-result').onclick=()=>restart(sceneMode==='duo'?'trio':'duo');}
  function showPile(kind){const list=engine.state[kind]||[];const label={drawPile:'抽牌堆',discardPile:'弃牌堆',exhaustPile:'消耗区'}[kind];modal(`${titleHtml('CARD COLLECTION',label)}<p>${kind==='drawPile'?'以下展示当前牌池，不显示抽取次序。':kind==='exhaustPile'?'这些牌在本场排练中不会再被普通洗牌抽回。':'抽牌堆用尽后，这些牌会洗回。'}</p><div class="card-list">${[...list].sort((a,b)=>a.id.localeCompare(b.id)).map(inst=>{const c=definition(inst);return `<div>${esc(c.name)}<small>${c.cost} 能量 · ${ownerName(owner(c))}</small></div>`}).join('')||'<p>这里暂时没有卡牌。</p>'}</div>`);}
  function showSettings(){modal(`${titleHtml('REHEARSAL SETTINGS','排练设置')}<div class="setting-row"><span>遭遇</span><select id="mode-setting"><option value="duo">两名敌人</option><option value="trio">三名敌人</option></select></div><div class="setting-row"><span>演出速度</span><select id="speed-setting"><option value="1">标准</option><option value="1.5">快速</option></select></div><div class="setting-row"><span>短音效</span><select id="sound-setting"><option value="on">开启</option><option value="off">关闭</option></select></div><button id="apply-settings" class="action-button">应用并重新排练</button><p>更换遭遇会重新开始本场排练。</p>`);$('mode-setting').value=sceneMode;$('speed-setting').value=String(speed);$('sound-setting').value=muted?'off':'on';$('apply-settings').onclick=()=>{speed=Number($('speed-setting').value);muted=$('sound-setting').value==='off';$('sound-button').textContent=muted?'♪̸':'♫';restart($('mode-setting').value);};}
  function restart(mode=sceneMode){generation++;demoRunning=false;busy=false;sceneMode=mode;selectedTarget=0;totalCards=0;logs=[];closeModal();stage.reset();engine.reset({mode,seed:7});render();$('demo-button').textContent='▶ 演示';$('action-caption').classList.remove('visible');$('instruction').textContent='悬停查看 · 点击出牌 · 点击敌人切换目标';}
  async function demo(){
    if(demoRunning){demoRunning=false;$('demo-button').textContent='▶ 演示';return;}
    if(busy)return;if(engine.state.phase!=='player'||modalOpen)restart();demoRunning=true;$('demo-button').textContent='■ 停止';
    const token=generation;
    const priorities=['0103204','0105203','0105205','0105101','0103203','0105202','0103101','0103201','0105103','0105102','0100101','0100201'];
    let safety=0;
    while(demoRunning&&token===generation&&engine.state.phase==='player'&&safety++<100){
      await sleep(500/speed);if(!demoRunning||token!==generation)break;
      let options=[];
      for(const inst of engine.state.hand){for(let target=0;target<engine.state.enemies.length;target++){if(engine.state.enemies[target].hp<=0)continue;const p=engine.preview(inst.uid,target);if(p.ok)options.push({inst,target,p});}}
      options.sort((a,b)=>{const ai=priorities.indexOf(a.inst.id),bi=priorities.indexOf(b.inst.id);return (ai<0?99:ai)-(bi<0?99:bi)||engine.state.enemies[a.target].hp-engine.state.enemies[b.target].hp;});
      const option=options[0];if(option){setTarget(option.target);const el=$('hand').querySelector(`[data-uid="${option.inst.uid}"]`);showPreview(option.inst.uid,el);await sleep(550/speed);if(!demoRunning)break;await play(option.inst.uid);}else await endTurn();
    }
    demoRunning=false;$('demo-button').textContent='▶ 演示';
  }
  function init(){
    if(!window.BattleEngine||!window.BattleStage)throw new Error('战斗模块未能加载');
    engine=new window.BattleEngine({mode:sceneMode,seed:7});stage=new window.BattleStage($('stage'),{onTarget:setTarget});
    $('end-turn').onclick=endTurn;$('demo-button').onclick=demo;
    $('sound-button').onclick=()=>{muted=!muted;$('sound-button').textContent=muted?'♪̸':'♫';$('sound-button').setAttribute('aria-label',muted?'开启音效':'关闭音效');if(!muted)sound('energy');};
    $('settings-button').onclick=()=>{if(!busy)showSettings();};
    $('help-button').onclick=()=>modal(`${titleHtml('HOW TO PLAY','把出牌，变成彼此的回应。')}<p>悬停卡牌查看本次效果，点击敌人切换目标，再点击卡牌打出。数字键 1—9 可直接出牌，空格结束回合，Esc 关闭说明。</p><p>素世与立希交替打出个人牌，会衔接「稳定拍点」。格挡归全队共享，立希从正格挡来源获得反击次数；敌人的一次完整攻击最多触发一次反击。</p><p>素世擅长回复与支援，立希可以将积累的格挡通过「压力怪」转成伤害。敌方意图会提前展示，留意多段攻击。</p><button class="action-button" id="help-close">开始排练</button>`);
    $('help-button').addEventListener('click',()=>{if($('help-close'))$('help-close').onclick=closeModal;});
    $('draw-button').onclick=()=>{if(!busy)showPile('drawPile');};$('discard-button').onclick=()=>{if(!busy)showPile('discardPile');};$('exhaust-button').onclick=()=>{if(!busy)showPile('exhaustPile');};
    $('log-button').onclick=()=>modal(`${titleHtml('BATTLE RECORD','战斗记录')}<div>${logs.slice().reverse().map(x=>`<div class="log-item"><small>第 ${x.turn} 回合</small>　${esc(x.text)}</div>`).join('')||'<p>排练刚刚开始。</p>'}</div>`);
    $('overlay').addEventListener('click',e=>{if(e.target===$('overlay'))closeModal();});
    addEventListener('keydown',e=>{if(e.key==='Escape'){closeModal();clearPreview();return;}if(modalOpen||busy||e.repeat||e.target.matches('select,input,textarea'))return;if(e.code==='Space'){e.preventDefault();endTurn();}else if(/^[1-9]$/.test(e.key)){const inst=engine.state.hand[Number(e.key)-1];if(inst)play(inst.uid);}});
    addEventListener('resize',resize);resize();render();$('loading').hidden=true;
    window.sample={engine,stage,get busy(){return busy;},get mode(){return sceneMode;},get logs(){return logs;},play,endTurn,restart,demo,setTarget,setSpeed(value){speed=value;},closeModal};
  }
  try{init();}catch(error){console.error(error);$('loading').innerHTML='<span>OUR CARDS</span><p>加载未完成，请重新打开样板。</p>';}
})();
