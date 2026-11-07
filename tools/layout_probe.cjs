const {chromium}=require('C:/Users/yeyujie/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules/playwright');
const fs=require('fs'),path=require('path'),{pathToFileURL}=require('url');
const root=path.resolve(__dirname,'..');
const raw=JSON.parse(fs.readFileSync('D:/modi/08_自制游戏/01_游戏_1.0/09_最新策划与配表/02_最新配表/baseline/data/generated/content.json','utf8'));
(async()=>{
const browser=await chromium.launch({headless:true,executablePath:'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe'});
const page=await browser.newPage({viewport:{width:1280,height:720}});
await page.addInitScript(cards=>{window.BattleEngine=class{
constructor(){this.state={turn:1,phase:'player',hp:72,maxHp:90,block:0,energy:4,baseEnergy:3,chain:null,counterCharges:0,hand:['0103203','0105203','0105205','0103204','0105101'].map((id,i)=>({id,uid:'c'+i})),drawPile:[],discardPile:[],exhaustPile:[],roles:{soyo:{strength:0},taki:{strength:0}},enemies:[{uid:'enemy-0',name:'面具服务生',hp:30,maxHp:30,block:0,intent:{kind:'attack',damage:7,hits:1,label:'攻击 7'}},{uid:'enemy-1',name:'失控扩音箱',hp:48,maxHp:48,block:0,intent:{kind:'attack',damage:5,hits:2,label:'攻击 5 × 2'}}]};}snapshot(){return JSON.parse(JSON.stringify(this.state));}card(uid){return cards.find(x=>x.id===this.state.hand.find(x=>x.uid===uid)?.id)}preview(){return{ok:true,summary:'对当前目标造成伤害，回复队伍生命。'}}};},raw.cards);
await page.goto(pathToFileURL(path.join(root,'index.html')).href);await page.waitForTimeout(1000);
await page.screenshot({path:path.join(root,'evidence/layout-work-in-progress.png')});
console.log(await page.evaluate(()=>({hasSample:!!window.sample,heroImages:[...document.querySelectorAll('.bs-sprite')].map(x=>({width:x.naturalWidth,src:x.src})),boxes:[...document.querySelectorAll('.bs-hero-name,.bs-enemy-info,.card,.battle-bottom')].map(x=>({class:x.className,rect:x.getBoundingClientRect().toJSON()}))})));
await browser.close();})().catch(e=>{console.error(e);process.exitCode=1});
