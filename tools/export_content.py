"""Read the design workbook without editing it; emit portable game content JSON."""
from pathlib import Path
import json, zipfile, posixpath, re, hashlib, copy
from xml.etree import ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT.parent / '策划案' / '策划案正式版.xlsx'
N = {'m':'http://schemas.openxmlformats.org/spreadsheetml/2006/main'}
Q = lambda n: '{'+N['m']+'}'+n

def read_workbook(path):
    sheets={}
    with zipfile.ZipFile(path) as z:
        ss=[]
        if 'xl/sharedStrings.xml' in z.namelist():
            ss=[''.join(t.text or '' for t in si.findall('.//m:t',N)) for si in ET.fromstring(z.read('xl/sharedStrings.xml'))]
        rel={e.get('Id'):e.get('Target') for e in ET.fromstring(z.read('xl/_rels/workbook.xml.rels'))}
        for sh in ET.fromstring(z.read('xl/workbook.xml')).find(Q('sheets')):
            target=rel[sh.get('{http://schemas.openxmlformats.org/officeDocument/2006/relationships}id')]
            p=target.lstrip('/') if target.startswith('/') else posixpath.normpath('xl/'+target)
            rows=[]
            for row in ET.fromstring(z.read(p)).findall('.//m:sheetData/m:row',N):
                values={}
                for c in row:
                    address=c.get('r'); kind=c.get('t');v=c.findtext(Q('v'))
                    if kind=='s':v=ss[int(v)]
                    elif kind=='inlineStr':v=''.join(t.text or '' for t in c.findall('.//m:t',N))
                    elif v is not None and kind not in ('str','e'):
                        try:
                            f=float(v);v=int(f) if f.is_integer() else f
                        except ValueError:pass
                    if v not in (None,''):values[re.sub(r'\d','',address)]=v
                if values:rows.append({'row':int(row.get('r')),'values':values})
            sheets[sh.get('name')]=rows
    return sheets

OWNERS={'高松灯':'0201101','千早爱音':'0202101','长崎素世':'0203101','要乐奈':'0204101','椎名立希':'0205101'}
SHORT={'灯':'0201101','爱音':'0202101','素世':'0203101','乐奈':'0204101','立希':'0205101'}
def op(kind,amount=0,**kw):
    return dict(op=kind,amount=amount,**kw)
def damage(n,hits=1,**kw):return op('damage',n,hits=hits,target='enemy',**kw)
def block(n,**kw):return op('block',n,target='party',**kw)
def draw(n,**kw):return op('draw',n,**kw)
def heal(n,**kw):return op('heal',n,target='party',**kw)
def energy(n,**kw):return op('energy',n,**kw)
def exposed(n,**kw):return op('exposed',n,target='enemy',**kw)
def flat(n,**kw):return op('flat',n,duration='turn',**kw)
def discard(n):return op('discard',n,selection='chosen_hand')
def power(event,effects,limit='once_per_turn',**kw):
    return op('power',0,event=event,limit=limit,operations=effects,duration='battle',**kw)

# Explicit content mapping: never parse Chinese card descriptions in the game.
CARD_OPS={
'0100101':[damage(6)], '0100201':[block(5)], '0100202':[draw(2)],
'0101201':[exposed(2),draw(1)],
'0101101':[damage(7,bonus=3,condition='target_exposed')],
'0101202':[block(6),exposed(1)],
'0101102':[damage(12,scale='target_exposed',scale_amount=3)],
'0102101':[damage(4,2)], '0102201':[draw(1),flat(2)],
'0102102':[damage(3),op('exhaust')],
'0102103':[damage(12,scale='turn_owner_cards',scale_amount=2,scale_owner='0202101')],
'0103201':[energy(2),heal(2),op('exhaust')], '0103202':[block(7),draw(1)],
'0103203':[discard(1),draw(2),heal(3)],
'0103301':[power('bond',[block(3)])],
'0104101':[damage(6)],'0104102':[damage(4,2)],
'0104201':[op('cat_bonus',4,duration='next_cat_attack'),draw(1)],
'0104301':[power('player_turn_end',[op('cat_attack',2,target='enemy',fixed=True)],limit='every')],
'0105201':[block(8)],
'0105202':[block(5),op('counter_damage',4,duration='round')],
'0105101':[damage(0,value_from='block')],
'0105203':[block(6),op('counter',1,damage=6,duration='round')],
'0102199':[damage(1,exclude_amp=True,exclude_exposed=True),op('exhaust')],
'0100203':[block(7)],'0100301':[power('bond',[block(2)])],
'0100204':[draw(1),discard(1)],'0100102':[damage(5),block(3)],
'0100205':[heal(2),op('exhaust')],'0100206':[draw(2),discard(1)],
'0100103':[damage(7,bonus=2,condition='turn_role_card_played')],
'0100104':[damage(11),block(3)],
'0100207':[draw(1),op('cost_reduction',1,filter='role',duration='turn',uses=1)],
'0100208':[block(5),block(3,when='next_turn_start')],
'0100209':[block(3),op('exhaust')],
'0100302':[power('before_attack',[op('flat_current',2)])],
'0100210':[draw(2)],'0100211':[draw(1),op('exhaust')],
'0100105':[damage(6),draw(1)],
'0100212':[op('weaken',3,target='enemy',duration='next_enemy_attack',uses=1)],
'0100213':[block(8),heal(3)],'0101203':[block(7)],
'0101204':[exposed(1),draw(1),op('exhaust')],
'0101205':[draw(2),discard(1)],
'0101301':[power('bond',[exposed(1,selection='random')])],
'0101103':[damage(5,bonus=4,condition='target_exposed')],
'0101104':[damage(17,scale='turn_bonds',scale_amount=3)],
'0102202':[draw(2),discard(1)],
'0102203':[flat(3,owner_id='0202101'),op('exhaust')],
'0102204':[block(5),draw(1)],'0102104':[damage(3,2)],'0102105':[damage(7),draw(1)],
'0102106':[damage(16,scale='turn_owner_cards',scale_amount=2,scale_owner='0202101')],
'0103101':[damage(7,bonus=3,condition='target_exposed')],
'0103204':[heal(4),draw(1)],
'0103102':[damage(8,bonus=4,condition='turn_healed')],
'0103302':[power('hp_lost',[energy(1,when='next_turn_start')])],
'0103205':[discard(1),energy(1),heal(2),op('exhaust')],
'0103206':[discard(1),draw(3)],
'0104103':[damage(3),op('exhaust')],
'0104202':[op('cat_bonus',3,duration='next_cat_attack'),draw(1)],
'0104104':[damage(12),op('cat_attack',2,target='enemy',use_cat_stats=True)],
'0104203':[block(3),draw(1)],
'0104105':[damage(5),op('weaken',2,target='enemy',duration='next_enemy_attack',uses=1)],
'0104302':[power('after_attack',[draw(1)],owner_id='0204101')],
'0105102':[damage(7),block(2)],
'0105204':[block(8),draw(1,condition='block_before_play')],
'0105301':[power('before_counter',[op('counter_damage_current',3)])],
'0105205':[energy(1),op('exhaust')],
'0105103':[damage(4,3),damage(4,condition='has_block')],
'0105206':[block(16),op('counter_damage',8,duration='round')],
}

def source(sheet,row,identifier):return {'sheet':sheet,'row':row,'id':identifier}
def basic(v,row,sheet,name_col='B',desc_col='C'):
    ident=str(v.get('A',''))
    return dict(id=ident,name=str(v.get(name_col,'')),source_description=str(v.get(desc_col,'')),source=source(sheet,row,ident),implemented=True,notes=[])

def export(raw):
    data={
      'schema_version':1,
      'source':{'workbook':SOURCE.name,'sha256':hashlib.sha256(SOURCE.read_bytes()).hexdigest(),'authority':'read_only_workbook'},
      'rules':{'stages':3,'party_sizes':[1,2,3],'base_energy':[2,3,4],'shared':['hp','block','energy','deck'],'strength_per_character':True,'colorless_uses_strength':False,'role_damage_uses_owner_strength':True,'generated_ha_uses_anon_strength':True,'dual_strength_owner':'chosen_pair_character_prototype','exposed_per_stack':0.2,'exposed_max':3,'exposed_decay':1,'exposed_decay_event':'after_all_enemy_actions','attacks_consume_exposed':False,'record_capacity':3,'records_per_turn':1,'record_energy_cost':0,'record_counts_as_card':False,'counter_base_damage':3,'cat_base_damage':2,'reset_energy_each_turn':True,'draw_per_turn':5,'hand_limit':0,'anon_strength_timing':'after_card_resolution','enemy_growth':{'basis':'global_map_node','hp_per_node':0.075,'attack_every_nodes':4,'nodes_per_step':7,'hp_per_step':0.25,'attack_per_step':2,'cross_stage':True,'event_battles_same_node':True}},
      'confirmed_overrides':[
          {'date':'2026-10-18','source':'user_confirmation','rule':'每回合重置基础能量，抽5张牌，无手牌上限。'},
          {'date':'2026-10-18','source':'user_confirmation','rule':'角色伤害牌读取所属角色力量；无色牌不读取力量；哈！读取爱音自身力量，且当张结算后再叠被动力量。'},
          {'date':'2026-10-18','source':'user_confirmation','rule':'起手8张：无色打击2、防御2、角色打击2、1费与2费角色特殊牌各1。'},
          {'date':'2026-10-18','source':'user_confirmation','rule':'敌人成长使用跨位面累计的地图节点进度，事件和休整计入；事件内部战斗不额外推进进度。'},
          {'date':'2026-10-18','source':'prototype_tuning','rule':'首版最多3名敌人，组合分摊生命与攻击预算；全局成长每7节点加入招募强度台阶。'},
      ],
      'cards':[],'characters':[],'bonds':[],'relics':[],'records':[],'enemies':[],'nodes':[],'terms':[],
    }
    data['rules']['bond_resource_limits'] = {'0305101': {'energy': 3, 'draw': 2}}
    data['rules']['enemy_pressure'] = {'normal_start': 6, 'elite_start': 8, 'boss_start': 10, 'attack_per_turn': 1}
    data['rules']['map_profiles'] = {'current':'ensemble36_v1','stage_lengths':[10,13,13],'legacy':'legacy7','legacy_stage_lengths':[7,7,7],'combat_progress':'per-act normalized 1..7 / 8..14 / 15..21','actual_progress':'1..36; supply excluded'}
    data['rules']['combat_profiles'] = {'current':'v04','legacy':'legacy','v04':{'normal_hp_per_stage':0.06,'normal_hard_hp':1.12,'normal_attack_share_per_stage':0.08,'normal_base_bonus_per_stage':2,'elite_hp_by_stage':[1.0,1.20,1.35],'final_boss_hp':1.15,'elite_base_bonus_per_stage':1,'growth_budget':'per_action_split_ceil','pressure_start':{'normal':4,'elite':7,'boss':9},'pressure_per_turn':{'normal':2,'elite':1,'boss':1},'final_boss_multi_base':7}}
    data['confirmed_overrides'].append({'date':'2026-10-18','source':'balance_iteration','rule':'不停的节拍每回合前3次返还能量，双升阶前2次额外抽牌；保留其他连携收益和哈生成。演出升温在普通6、精英8、首领10回合开始，每回合提高基础攻击1。'})
    for r in raw['卡牌']:
        v=r['values'];ident=str(v.get('A',''))
        if not re.fullmatch(r'01\d{5}',ident):continue
        c=basic(v,r['row'],'卡牌','D','E');owner=str(v.get('B','无色'))
        c.update(formal_name=str(v.get('G','')),owner_names=[] if owner=='无色' else [owner],owner_ids=[] if owner=='无色' else [OWNERS[owner]],type={'攻击':'attack','技能':'skill','能力':'power'}[v['C']],cost=int(v.get('H',1)),pool_index=v.get('I',0),min_stage=int(v.get('J',1)),generated=ident=='0102199',dual=False,operations=CARD_OPS[ident],icon_key='card_'+ident,image_path=str(v.get('F','')))
        if ident=='0102199':
            c.update(break_chain=True,no_link=True,no_relic_attack=True,description='造成1点基础伤害，享受爱音力量；不受增伤、看破影响。消耗。中断连携。')
            c['notes'].append('2026-10-18用户新确认覆盖源描述：哈！吃爱音自身力量；保留原表原文便于追溯。')
        if not c['owner_ids'] and c['type']=='attack':c['notes'].append('2026-10-18用户确认：无色攻击不读取角色力量。')
        if ident in ('0101101','0101102','0101103','0103101','0103102','0100103'):
            c['notes'].append('条件额外伤害暂合并同段基础伤害，待逐卡确认。')
        if ident=='0105204':c['notes'].append('“已有格挡”按出牌前格挡快照判定。')
        if ident=='0102201':
            assert isinstance(v.get('N'),(int,float)) and isinstance(v.get('O'),(int,float)), '0102201升级需要正式表N/O数值'
            c['upgrade_draw_override']=int(v['N'])
            c['upgrade_flat_override']=int(v['O'])
        if c['type']=='power':c['notes'].append('原型规则：能力牌打出后进入独立生效区，本场不再洗回；不等于永久删牌或消耗。')
        data['cards'].append(c)
    char_ops={
      '0201101':[{'event':'turn_start','operations':[exposed(1,selection='random_elite_priority')]}],
      '0202101':[{'event':'owner_card_played','operations':[op('strength',1,target='owner',duration='turn')]}],
      '0203101':[{'event':'player_turn_end','operations':[heal(4)]}],
      '0204101':[{'event':'battle_start','operations':[op('cats',1)]},{'event':'owner_attack','operations':[op('cat_attack',2,target='enemy',use_cat_stats=True)]}],
      '0205101':[{'event':'block_gained','operations':[op('counter',1,damage=3,duration='round')]}],
    }
    colors={'0201101':'#78B7E8','0202101':'#F287B7','0203101':'#F0D37A','0204101':'#7BD5BD','0205101':'#B49BE5'}
    roles={'0201101':'看破 · 增伤','0202101':'多动 · 连击','0203101':'治疗 · 补能','0204101':'白猫 · 协同','0205101':'格挡 · 反击'}
    for r in raw['角色'][1:]:
        c=basic(r['values'],r['row'],'角色');c.update(color=colors[c['id']],role=roles[c['id']],triggers=char_ops[c['id']],card_ids=[x['id'] for x in data['cards'] if c['id'] in x['owner_ids'] and not x['generated']]);data['characters'].append(c)
    add_bonds(data,raw)
    add_relics(data,raw)
    add_records(data,raw)
    add_enemies_nodes(data,raw)
    add_upgrades(data)
    apply_explicit_v05(data,raw)
    for r in raw['描述']:
        v=r['values']
        if not str(v.get('E','')).startswith(('resource_','action_','value_','status_','keyword_','rule_','stat_','summon_','system_','card_','map_','item_','reward_')):continue
        data['terms'].append({'id':v['E'],'name':v.get('C',''),'category':v.get('A',''),'subcategory':v.get('B',''),'source_description':v.get('D',''),'trigger':v.get('F',''),'rules':v.get('G',''),'stacking':v.get('H',''),'turn_expiry':v.get('I',''),'battle_expiry':v.get('J',''),'notes':[v.get('K','')],'source':source('描述',r['row'],v['E'])})
    return data

def apply_explicit_v05(data, raw):
    """Current cards are fully authored in the workbook; old journeys use frozen definitions."""
    baseline_path=ROOT/'tools/content_baseline_v04.json'
    if not baseline_path.exists():return
    baseline=json.loads(baseline_path.read_text(encoding='utf-8'))
    rows={str(r['values'].get('A','')):r['values'] for r in raw['卡牌']}
    # During preparation, an unpromoted v04 workbook is still a valid old export.
    if not any(v.get('U') in ('v05','v052') for v in rows.values()):return
    bond_rows={str(r['values'].get('A','')):r['values'] for r in raw['羁绊']}
    for card in data['cards']:
        if card['dual']:
            v=bond_rows[card['bond_id']]
            assert v.get('M')=='v05',('explicit dual upgrade missing',card['id'])
            card['cost_upgraded']=int(v['J'])
            card['upgrade_notes']=str(v['K'])
            card['description_upgraded']=str(v['L'])
        else:
            v=rows[card['id']]
            assert v.get('U') in ('v05','v052'),('explicit card missing',card['id'])
            card['operations']=json.loads(v['P'])
            card['upgrade_operations']=json.loads(v['Q'])
            card['cost']=int(v['H'])
            card['cost_upgraded']=int(v['R'])
            card['description']=str(v['E'])
            card['description_upgraded']=str(v['S'])
            card['upgrade_notes']=str(v['T'])
        card['upgrade_is_prototype']=False
        card['upgrade_intent']=card['upgrade_notes']
        card['balance_version']='v052' if not card['dual'] and rows[card['id']].get('U')=='v052' else 'v05'
    for category in ['cards','characters','bonds']:
        old={e['id']:e for e in baseline[category]}
        for entry in data[category]:
            assert entry['id'] in old,(category,entry['id'])
            entry['legacy_definition']=old[entry['id']]
    soyo=next(e for e in data['characters'] if e['id']=='0203101')
    soyo['source_description']='每回合结束时，若本回合打出过素世角色牌或触发过正式队员羁绊，回复4点生命。'
    for bond in data['bonds']:
        if bond['id']=='0307101':
            bond['source_team_description']='每回合首次反击，使爱音在下回合获得1点临时力量，仅该回合有效。'
            bond['notes']=[n for n in bond['notes'] if '未给数值' not in n]
    data['rules']['mechanics_profiles']={'current':'v05','legacy':'legacy_v04','legacy_content_sha256':baseline['source_sha256'],'v05':{'block_resolution':'one event per card/bond/power source','soyo_active_heal':True,'anon_soyo_energy_limit':1,'anon_soyo_draw_limit':2,'anon_taki_next_strength':1,'action_budget':'round total then split front remainder','recruitment':'2 role + 1 dual; duplicate add or keep existing','signature':'act3 fixed floor4 before choices'}}
    data['confirmed_overrides'].append({'date':'2026-10-18','source':'PLN-V05-RULES-01','rule':'v05新局采用独立来源护盾事件、条件素世治疗、爱素回能每回合1次、爱立下回合临时力量1、敌人动作总预算取整分摊。旧局保留v03/v04卡牌数值和流程。'})
    if any(v.get('U')=='v052' for v in rows.values()):
        frozen=json.loads((ROOT/'tools/content_baseline_v05.json').read_text(encoding='utf-8'))
        for category in ['cards','characters','bonds']:
            previous={entry['id']:entry for entry in frozen[category]}
            assert len(previous)==len(data[category]),('v05 snapshot incomplete',category)
            for entry in data[category]:
                entry['v05_definition']=previous[entry['id']]
        data['rules']['content_rules_profiles']={'current':'v052','previous':'v05','legacy':'legacy_v04','v05_content_sha256':frozen['source_sha256']}
        data['confirmed_overrides'].append({'date':'2026-10-18','source':'PLN-V052-CANTRIP-08','rule':'v052仅为Anon酱！和吃完就跑基础/升级追加消耗，保留原费用及数值。旧v05及缺内容版本字段的既有v05档使用完整冻结v05定义；旧v04保持原定义。'})
    apply_numeric_v054(data)


def apply_numeric_v054(data):
    """QA-20261018-006: approved one-field overlay; never rebase old journeys."""
    if data.get('rules',{}).get('content_rules_profiles',{}).get('current') not in ('v052','v054'):
        return
    frozen=json.loads((ROOT/'tools/content_baseline_v052.json').read_text(encoding='utf-8'))
    canonical={key:value for key,value in frozen.items() if key not in ('source_sha256','canonical_sha256')}
    assert hashlib.sha256(json.dumps(canonical,ensure_ascii=False,indent=2).encode('utf-8')).hexdigest()==frozen['canonical_sha256'],'Frozen052 content integrity failed'
    for category in ('cards','characters','bonds'):
        previous={entry['id']:entry for entry in frozen[category]}
        assert len(previous)==len(data[category]),('v052 snapshot incomplete',category)
        for entry in data[category]:
            entry['v052_definition']=copy.deepcopy(previous[entry['id']])
    soyo=next(entry for entry in data['characters'] if entry['id']=='0203101')
    heal_op=soyo['triggers'][0]['operations'][0]
    assert heal_op['op']=='heal' and heal_op['amount'] in (3,4)
    heal_op['amount']=3
    soyo['source_description']=soyo['source_description'].replace('回复4','回复3')
    if 'description' in soyo:soyo['description']=soyo['description'].replace('回复4','回复3')
    profiles=data['rules']['content_rules_profiles']
    profiles.update(current='v054',previous='v052',v052_content_sha256=frozen['source_sha256'])
    data['source']['numeric_override']={'request_id':'QA-20261018-006','base_runtime_sha256':frozen['source_sha256'],'field':'characters[id=0203101].triggers[0].operations[0].amount','before':4,'after':3,'formal_document_sync':'separate maintained document field handoff; no full workbook re-export in this promotion'}
    if not any(row.get('source')=='QA-20261018-006' for row in data['confirmed_overrides']):
        data['confirmed_overrides'].append({'date':'2026-10-18','source':'QA-20261018-006','rule':'v054新局素世原条件回合末治疗4→3；旧legacy_v04/v05/v052使用完整冻结定义。保留052两卡消耗修复及053音效，不改其他数值。'})


def add_upgrades(data):
    labels={'damage':'伤害','block':'格挡','heal':'回复','exposed':'看破','draw':'抽牌','energy':'能量','flat':'下次攻击加伤','cat_bonus':'白猫下次协同加伤','counter_damage':'本回合反击加伤','weaken':'下次攻击减伤','cost_reduction':'角色牌减费'}
    def strengthen(operations):
        for effect in operations:
            kind=effect['op']
            if kind=='power':
                result=strengthen(effect['operations'])
                if result:return result
            if kind in ('damage','block','heal','exposed','draw','energy'):
                old=effect['amount'];delta=(1 if effect.get('hits',1)>=2 else 3) if kind=='damage' else (3 if kind in ('block','heal') else 1)
                effect['amount']=old+delta;return kind,old,old+delta,effect
        return None
    def fallback_strengthen(operations):
        for effect in operations:
            kind=effect['op']
            if kind in ('flat','cat_bonus','counter_damage','weaken','cost_reduction'):
                old=effect['amount'];delta=1 if kind=='cost_reduction' else 2
                effect['amount']=old+delta;return kind,old,old+delta,effect
        return None
    for c in data['cards']:
        c.setdefault('description',c['source_description'])
        c['upgrade_operations']=copy.deepcopy(c['operations']);c['cost_upgraded']=c['cost']
        c['upgrade_is_prototype']=True
        if c['generated']:
            c['description_upgraded']=c['description'];c['upgrade_notes']='战斗衍生牌不作为休整升级候选。';continue
        if c['id']=='0102201':
            # A repeatable zero-cost draw-two can recycle three copies forever.
            # Preserve Anon's tempo while upgrading damage rather than draw count.
            c['upgrade_operations'][0]['amount']=c['upgrade_draw_override']
            effect=c['upgrade_operations'][1]
            effect['amount']=c['upgrade_flat_override']
            change=('flat',2,effect['amount'],effect)
        else:
            change=strengthen(c['upgrade_operations'])
        if not change and c['cost']==0:change=fallback_strengthen(c['upgrade_operations'])
        desc=c['description']
        if change:
            kind,old,new,effect=change
            if kind=='damage' and effect.get('value_from')=='block':
                desc=desc.replace('等同于当前格挡','等同于当前格挡+3',1)
            else:
                patterns={
                    'damage':(f'造成{old}点伤害',f'造成{new}点伤害'),
                    'block':(f'获得{old}点格挡',f'获得{new}点格挡'),
                    'heal':(f'回复{old}点生命',f'回复{new}点生命'),
                    'exposed':(f'施加{old}层看破',f'施加{new}层看破'),
                    'draw':(f'抽{old}张牌',f'抽{new}张牌'),
                    'energy':(f'获得{old}点能量',f'获得{new}点能量'),
                    'flat':(f'伤害+{old}',f'伤害+{new}'),
                    'cat_bonus':(f'伤害+{old}',f'伤害+{new}'),
                    'counter_damage':(f'反击伤害+{old}',f'反击伤害+{new}'),
                    'weaken':(f'减少{old}',f'减少{new}'),
                    'cost_reduction':(f'减少{old}',f'减少{new}'),
                }
                before,after=patterns[kind]
                if before in desc:desc=desc.replace(before,after,1)
                else:desc+=f'\n升级：{labels[kind]}由{old}提升至{new}。'
            c['upgrade_notes']=f'原型升级：仅首个{labels[kind]}效果 {old}→{new}，其余不变。'
        else:
            c['cost_upgraded']=max(0,c['cost']-1)
            c['upgrade_notes']=f'原型升级：费用 {c["cost"]}→{c["cost_upgraded"]}，效果不变。'
            desc+=f'\n升级：费用{c["cost"]}→{c["cost_upgraded"]}。'
        c['description_upgraded']=desc

def add_bonds(data,raw):
    common=lambda rank:[block(3 if rank else 2),flat(3 if rank else 2)]
    additions={
      '0301101':([op('flat',3,duration='turn')],[op('flat',5,duration='turn')]),
      '0302101':([heal(1,condition='any_enemy_exposed')],[heal(2,condition='any_enemy_exposed')]),
      '0303101':([op('cat_exposed',1,duration='next_cat_attack')],[op('cat_exposed',2,duration='next_cat_attack')]),
      '0304101':([op('counter_first_bonus',4,duration='round')],[op('counter_first_bonus',7,duration='round')]),
      '0305101':([energy(1)],[energy(1),draw(1)]),
      '0306101':([op('cat_attack',2,target='enemy',use_cat_stats=True)],[op('cat_attack',2,hits=2,target='enemy',use_cat_stats=True)]),
      '0307101':([op('counter_first_bonus',2,duration='round')],[op('counter_first_bonus',3,duration='round')]),
      '0308101':([heal(1),op('cat_bonus',1,duration='next_cat_attack')],[heal(2),op('cat_bonus',2,duration='next_cat_attack')]),
      '0309101':([block(4)],[block(6)]),
      '0310101':([block(2)],[block(3)]),
    }
    team_triggers={
      '0301101':[{'event':'owner_attack','owner_id':'0202101','limit':'once_per_battle','operations':[exposed(1)]}],
      '0302101':[{'event':'player_turn_end','operations':[heal(1)]}],
      '0303101':[{'event':'battle_start','operations':[op('cat_base_bonus',1,duration='battle')]}],
      '0304101':[{'event':'player_turn_end','operations':[op('counter',1,duration='round'),op('counter_damage',2,duration='round')]}],
      '0305101':[{'event':'pair_alternation','operations':[op('generate',1,card_id='0102199')]}],
      '0306101':[{'event':'owner_attack','owner_id':'0202101','operations':[op('cat_attack',2,target='enemy',use_cat_stats=True)]}],
      '0307101':[],
      '0308101':[],
      '0309101':[{'event':'counter','operations':[heal(1)]}],
      '0310101':[{'event':'counter','operations':[op('cat_attack',2,target='enemy',use_cat_stats=True)]}],
    }
    for r in raw['羁绊'][1:]:
        v=r['values'];b=basic(v,r['row'],'羁绊','B','G');ident=b['id'];ids=[SHORT[x.strip()] for x in v['C'].split('×')]
        b.update(owner_ids=ids,tier=v.get('D','普通'),source_team_description=v.get('E',''),source_battle_description=v.get('F',''),source_upgraded_description=v.get('H',''),upgraded_id=v.get('I',''),operations=common(False)+additions[ident][0],upgraded_operations=common(True)+additions[ident][1],triggers=team_triggers[ident])
        if ident=='0301101':b['notes'].append('“再+3/5伤害”暂并入下一次攻击固定加伤，待确认。')
        if ident=='0307101':b['notes'].append('同队效果的下回合叠层未给数值，不启用该层；普通/升阶连携已配置。')
        data['bonds'].append(b)
        # Derived dual cards are separate from the 70-card regular reward pool.
        cid='dual_'+ident
        data['cards'].append({'id':cid,'name':b['name'],'formal_name':b['name'],'owner_ids':ids,'owner_names':[name for name,i in OWNERS.items() if i in ids],'type':'skill','cost':1,'min_stage':2,'pool_index':0,'generated':False,'dual':True,'bond_id':ident,'operations':[op('bond',1,bond_id=ident)],'source_description':b['source_description'],'source':source('羁绊',r['row'],ident),'implemented':True,'notes':['由羁绊配置派生的演示双色牌；费用1及获取途径为原型参数，非原表定稿。'],'icon_key':'bond_'+ident})

def trigger(event,effects,limit='every',**kw):return dict(event=event,limit=limit,operations=effects,**kw)

def add_relics(data,raw):
    mapped={
      '0402101':[trigger('acquire',[op('max_hp',10),heal(10)])],
      '0402102':[trigger('turn_start',[energy(1)],limit='first_turn')],
      '0401101':[trigger('before_attack',[op('amp_current',0.2)],limit='once_per_turn')],
      '0402103':[trigger('acquire',[heal(18)])],
      '0403101':[trigger('bond',[draw(1)],limit='once_per_turn')],
      '0401102':[trigger('before_hp_loss',[op('reduce_hp_loss',5)],limit='once_per_battle')],
      '0403102':[trigger('before_cat_attack',[op('cat_bonus_current',3)],limit='once_per_battle')],
      '0403103':[trigger('recruit',[op('reward_card',1,pool='recruited_character')])],
      '0402104':[trigger('battle_win',[heal(2,condition='battle_three_skills')])],
      '0401103':[trigger('block_gained',[block(2)],limit='once_per_turn',no_recursive=True)],
      '0403104':[trigger('opening_draw',[draw(1,condition='no_attack_in_hand')],limit='once_per_battle')],
      '0401104':[],
      '0402105':[trigger('battle_win',[heal(2)])],
      '0401105':[trigger('player_turn_end',[block(4,when='next_turn_start',condition='no_attack_this_turn')])],
      '0403105':[trigger('power_played',[energy(1)],limit='once_per_battle')],
      '0403106':[trigger('shuffle',[draw(1)],limit='once_per_battle',no_recursive=True)],
      '0401106':[trigger('same_owner_two_cards',[block(3)],limit='once_per_turn')],
      '0403107':[trigger('opening_draw',[discard(1),draw(1)],limit='once_per_battle',optional=True)],
      '0403108':[trigger('card_reward',[op('reward_candidates',1)])],
      '0403109':[trigger('zero_cost_played',[draw(1)],limit='once_per_battle')],
      '0401107':[trigger('before_attack',[op('flat_current',2)],limit='once_per_turn')],
      '0403110':[trigger('skill_played',[draw(1)],limit='once_per_battle')],
      '0401108':[trigger('before_enemy_attack',[op('reduce_attack',3)],limit='once_per_battle')],
      '0403111':[trigger('effect_discard',[draw(1)],limit='once_per_battle')],
      '0403112':[trigger('record_played',[energy(1)],limit='once_per_battle')],
      '0403113':[trigger('power_played',[draw(1),block(2)],limit='once_per_battle')],
      '0403114':[trigger('no_affordable_card',[draw(2),discard(1)],limit='once_per_battle')],
      '0403115':[trigger('opening_draw',[op('redraw',2,selection='chosen_hand',max_amount=2,return_to='draw',shuffle_before_draw=True)],limit='once_per_battle',optional=True)],
    }
    for r in raw['遗物'][1:]:
        v=r['values'];c=basic(v,r['row'],'遗物');c.update(triggers=mapped[c['id']],affiliation=v.get('E',''),icon_key='relic_'+c['id'],image_path=v.get('D',''))
        if v.get('H'):c['notes'].append(v['H'])
        if not c['triggers']:c.update(implemented=False,notes=c['notes']+['受益角色未定，原型中不作为奖励投放。'])
        data['relics'].append(c)

def add_records(data,raw):
    mapped={
      '0701101':[heal(12)],'0702101':[block(12)],'0703101':[energy(2)],
      '0703102':[op('redraw',3,selection='chosen_hand',max_amount=3)],
      '0703103':[op('redraw',5,selection='chosen_hand',max_amount=5)],
      '0703104':[op('search',3,choose=1)],'0703105':[op('retain',2,selection='chosen_hand',max_amount=2,duration='next_turn')],
      '0704101':[damage(12,fixed=True)],'0704102':[op('damage',6,hits=1,target='all_enemies',fixed=True)],
      '0705101':[op('strength',2,target='chosen_character',duration='turn')],
      '0706101':[exposed(3)],'0706102':[op('weaken',6,target='enemy',duration='next_enemy_attack',uses=1)],
      '0703106':[op('recover',1,selection='chosen_discard')],
    }
    for r in raw['唱片']:
        v=r['values']
        if not re.fullmatch(r'07\d{5}',str(v.get('A',''))):continue
        c=basic(v,r['row'],'唱片','B','E');c.update(affiliation=v.get('C',''),function=v.get('D',''),icon_key=v.get('F',''),target_rules=v.get('G',''),resolution=v.get('H',''),expiry=v.get('I',''),operations=mapped[c['id']],energy_cost=0,consumed=True)
        if v.get('J'):c['notes'].append(v['J'])
        data['records'].append(c)

def add_enemies_nodes(data,raw):
    actions={
      '0501101':[{'name':'挥击','op':'attack','amount':7,'hits':1},{'name':'整装','op':'block','amount':5},{'name':'挥击','op':'attack','amount':7,'hits':1}],
      '0501102':[{'name':'观察玩家','op':'block','amount':5},{'name':'模仿','op':'mimic','amount':8,'hits':1},{'name':'攻击','op':'attack','amount':8,'hits':1}],
      '0502101':[{'name':'声浪','op':'attack','amount':5,'hits':2},{'name':'静音','op':'block','amount':8},{'name':'强声浪','op':'attack','amount':6,'hits':2}],
      '0503101':[{'name':'报幕','op':'block','amount':10},{'name':'攻击','op':'attack','amount':10,'hits':1},{'name':'高潮','op':'attack','amount':14,'hits':1}],
      '0503102':[{'name':'攻击','op':'attack','amount':11,'hits':1},{'name':'禁令','op':'seal','card_type':'skill','duration':1},{'name':'重击','op':'attack','amount':15,'hits':1}],
      '0503103':[{'name':'前奏','op':'block','amount':12},{'name':'高潮','op':'attack','amount':16,'hits':1},{'name':'尾声','op':'attack','amount':6,'hits':2}],
    }
    for r in raw['敌人'][1:]:
        v=r['values'];c=basic(v,r['row'],'敌人');ident=c['id'];c.update(max_hp=int(v['E']),hp_growth=0.35 if ident in ('0501101','0502101') else 0.30,damage_growth=2 if ident[:4] in ('0501','0502') else 3,tier={'1':'normal','2':'elite','3':'boss'}[ident[3]],intent_description=v.get('D',''),cycle_description=v.get('H',''),actions=actions[ident]);c['notes'].append('行动名称/基础攻击来自原表；未配置的格挡、强攻击增幅、禁令种类使用可调原型参数。');data['enemies'].append(c)
        if ident=='0503103' and all(isinstance(v.get(col),(int,float)) for col in ('L','M','N')):
            c['phase_two']={'threshold':float(v['L']),'name':'终场风暴','actions':[
                {'name':'双重风暴','op':'attack','amount':int(v['M']),'hits':2},
                {'name':'风暴回响','op':'attack','amount':int(v['N']),'hits':1},
            ]}
            c['notes'].append('第二阶段阈值及双击/单段基础攻击读取正式表L:N；仅在下一玩家回合开始切换，不改写已锁定意图。')
    node_types={'普通战斗':'battle','精英战斗':'elite','事件':'event','休整':'rest','试演':'audition','首领':'boss','位面开局':'recruit','集合补给点':'recruit','乐器店':'shop','器材箱':'chest','合奏排练':'ensemble'}
    for r in raw['关卡'][1:]:
        v=r['values']
        if str(v.get('B','')) not in node_types:continue
        c=basic(v,r['row'],'关卡');c['type']=node_types[c['name']]
        if not c['id']:c.update(id='node_recruit',notes=['原表位面开局行未配置ID，使用运行时键。'])
        data['nodes'].append(c)

def validate(data):
    char_ids={c['id'] for c in data['characters']};card_ids={c['id'] for c in data['cards']};bond_ids={c['id'] for c in data['bonds']}
    assert len([c for c in data['cards'] if not c['dual'] and not c['generated']])==70
    assert len([c for c in data['cards'] if c['generated']])==1
    assert len([c for c in data['cards'] if c['dual']])==10
    assert len(data['characters'])==5 and len(data['bonds'])==10 and len(data['records'])==13 and len(data['relics'])==28
    for key in ('cards','characters','bonds','relics','records','enemies','nodes','terms'):
        ids=[c['id'] for c in data[key]];assert len(ids)==len(set(ids)),key
    for c in data['cards']:
        assert set(c['owner_ids'])<=char_ids
        if c['dual']:assert c['bond_id'] in bond_ids
        assert c['cost']>=0 and c['cost_upgraded']>=0
        assert c['operations'] and c['upgrade_operations'] and c['description'] and c['description_upgraded']
        if not c['generated'] and not c['dual']:
            assert c['operations']!=c['upgrade_operations'] or c['cost']!=c['cost_upgraded'],('upgrade missing',c['id'])
    for c in data['characters']:assert len(c['card_ids'])==10 and set(c['card_ids'])<=card_ids
    def walk(x):
        if isinstance(x,dict):
            if 'card_id' in x:assert x['card_id'] in card_ids
            if 'bond_id' in x:assert x['bond_id'] in bond_ids
            if 'owner_id' in x:assert x['owner_id'] in char_ids
            for v in x.values():walk(v)
        elif isinstance(x,list):
            for v in x:walk(v)
    walk(data)
    ha=next(c for c in data['cards'] if c['id']=='0102199')
    assert not ha['operations'][0].get('fixed',False)
    assert ha['operations'][0]['exclude_amp'] and ha['operations'][0]['exclude_exposed']
    assert data['rules']['draw_per_turn']==5 and data['rules']['reset_energy_each_turn'] and data['rules']['hand_limit']==0
    return {key:len(data[key]) for key in ('cards','characters','bonds','relics','records','enemies','nodes','terms')}

def write_json(path,data):
    # Replace only after a complete write so a running editor never reads half a JSON file.
    temporary=path.with_suffix(path.suffix+'.tmp')
    temporary.write_text(json.dumps(data,ensure_ascii=False,indent=2),encoding='utf-8')
    temporary.replace(path)

if __name__=='__main__':
    raw=read_workbook(SOURCE)
    generated=ROOT/'data/generated';generated.mkdir(exist_ok=True,parents=True)
    write_json(generated/'workbook_snapshot.json',raw)
    data=export(raw);counts=validate(data)
    write_json(generated/'content.json',data)
    write_json(generated/'validation.json',{'passed':True,'counts':counts,'regular_cards':70,'generated_cards':1,'derived_dual_cards':10,'all_regular_cards_have_upgrades':True,'source_sha256':data['source']['sha256']})
    print(json.dumps(counts,ensure_ascii=False))
