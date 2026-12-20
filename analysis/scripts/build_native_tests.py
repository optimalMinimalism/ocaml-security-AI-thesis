#!/usr/bin/env python3
"""Render Semgrep's native annotations from frozen-policy development controls."""
import copy
import json
from pathlib import Path
import study

root=Path(__file__).resolve().parents[1]
manifest=study.read_json(root/'validation/cases.json')
folder=root/'validation/native'
folder.mkdir(exist_ok=True)
mapping={}
for index,original in enumerate(study.semgrep_config(study.policy_at(root))['rules'],1):
    rule=copy.deepcopy(original)
    family=rule['id'].removeprefix('study.')
    control=next(case for case in manifest['cases'] if case['id']=='api-'+family)
    source=next((root/control['directory']).glob('*.ml')).read_text().strip()
    name='code-'+family
    # Some real rule IDs contain words matched by their own pattern. Test-only aliases
    # prevent the annotation text from being mistaken for source code by raw regexes.
    alias=f'contract.n{index:02d}'
    mapping[alias]=rule['id']
    rule['metadata']['research_rule_id']=rule['id']
    rule['id']=alias
    rule['paths']={'include':[name+'.txt']}
    (folder/(name+'.yaml')).write_text(json.dumps({'rules':[rule]},indent=2)+'\n')
    (folder/(name+'.txt')).write_text('# ruleid: '+alias+'\n'+source+'\n# ok: '+alias+'\nlet total = 42\n')
study.write_json(folder/'rule-map.json',mapping)
print(f'Rendered {len(mapping)} positive/non-match native rule contracts.')
