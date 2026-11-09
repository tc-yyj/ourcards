"""Promote only the approved numeric field from frozen052; do not export newer prose."""
from pathlib import Path
import json,hashlib,copy
from export_content import ROOT,apply_numeric_v054,validate,write_json
if __name__=='__main__':
    frozen=json.loads((ROOT/'tools/content_baseline_v052.json').read_text(encoding='utf-8'))
    declared=frozen.pop('source_sha256')
    canonical_expected=frozen.pop('canonical_sha256')
    canonical=json.dumps(frozen,ensure_ascii=False,indent=2).encode('utf-8')
    assert hashlib.sha256(canonical).hexdigest()==canonical_expected,'Frozen052 content integrity failed'
    data=copy.deepcopy(frozen)
    apply_numeric_v054(data)
    counts=validate(data)
    write_json(ROOT/'data/generated/content.json',data)
    defaults=json.loads((ROOT/'data/run_defaults.json').read_text(encoding='utf-8-sig'))
    defaults['content_rules_profile']='v054'
    write_json(ROOT/'data/run_defaults.json',defaults)
    print(json.dumps({'profile':'v054','soyo_heal':3,'baseline':declared,'counts':counts},ensure_ascii=False))
