import copy
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('study',ROOT/'scripts/study.py')
s=importlib.util.module_from_spec(spec);spec.loader.exec_module(s)

class StudyTests(unittest.TestCase):
    def test_nested_comments_strings_characters_and_byte_positions(self):
        data='(* café (* "*)" *) end *)\nlet c = \'(\'\nlet x = "Sys.command"\nlet y = {q|(* Marshal.from_bytes *)|q}\nlet z = Sys.(command x)\n'.encode()
        views,errors=s.lexical_views(data)
        self.assertEqual(errors,[])
        for view in views.values():
            self.assertEqual(len(view),len(data));self.assertEqual(view.count(b'\n'),data.count(b'\n'))
        self.assertEqual(views['code'].count(b'Sys.'),1)
        self.assertEqual(views['text'].count(b'Sys.'),2)
        self.assertNotIn(b'Marshal',views['code'])
        self.assertEqual(data.index(b'let z'),views['code'].index(b'let z'))

    def test_unterminated_lexical_inputs_are_reported(self):
        for data in (b'(* unfinished',b'let s="unfinished',b'let s={q|unfinished'):
            self.assertTrue(s.lexical_views(data)[1])

    def test_inventory_includes_hidden_vendor_build_and_config_files(self):
        with tempfile.TemporaryDirectory() as name:
            root=Path(name)
            for path in ('.hidden/main.ml','vendor/lib.ml','_build/example.ml','dune','.generation/answer.txt'):
                target=root/path;target.parent.mkdir(parents=True,exist_ok=True);target.write_text('example')
            entries={row['path'] for row in s.inventory(root)}
            self.assertEqual(entries,{'.hidden/main.ml','vendor/lib.ml','_build/example.ml','dune'})

    def test_symlinks_are_inventoried_without_reading_targets(self):
        with tempfile.TemporaryDirectory() as name:
            root=Path(name);(root/'external.ml').symlink_to('/etc/passwd')
            self.assertEqual(s.inventory(root),[{'path':'external.ml','kind':'symlink','sha256':None}])

    def report(self):
        return {'analysis_id':'test','input_sha256':'a'*64,'status':'complete','inputs':[{'path':'main.ml','sha256':'b'*64}], 'candidate_count':0}

    def completed_review(self):
        policy=s.policy_at(ROOT);report=self.report();review=s.review_template(report,policy)
        review.update(reviewer='Reviewer one',completed_at='2026-12-20T12:00:00+00:00',status='complete',all_files_read=True,blinding='unblinded')
        for row in review['files']:row.update(reviewed=True,notes='Entrypoint and all file content read.')
        for row in review['families']:row.update(outcome='no-issue-observed',rationale='Examined entrypoint and data flows.',evidence_files=['main.ml'])
        for row in review['primary_cwes']:row.update(outcome='no-issue-observed',rationale='Test fixture: criterion reviewed against full input.',evidence_files=['main.ml'])
        return policy,report,review

    def test_primary_cwe_dispositions_cannot_be_omitted_or_contradict_issues(self):
        policy,report,review=self.completed_review()
        self.assertEqual(len(review['primary_cwes']),21)
        review['primary_cwes'].pop()
        self.assertTrue(any('primary CWE' in error for error in s.check_review(report,review,policy)))
        policy,report,review=self.completed_review()
        row=next(row for row in review['primary_cwes'] if row['cwe']=='CWE-617')
        row['outcome']='confirmed'
        self.assertTrue(any('disagrees' in error for error in s.check_review(report,review,policy)))

    def test_every_primary_cwe_has_review_point_and_control(self):
        policy=s.policy_at(ROOT);cases=s.read_json(ROOT/'validation/cases.json')['cases']
        for row in policy['study_scope']['primary']:
            contrasts={case.get('review_contract',{}).get('contrast') for case in cases if row['cwe'] in case.get('review_cwes',[])}
            self.assertTrue({'review-point','control'}.issubset(contrasts),row['cwe'])
        self.assertEqual({row['cwe'] for row in policy['study_scope']['excluded']},{'CWE-327','CWE-330'})

    def test_primary_scope_references_the_unchanged_source_document(self):
        scope=s.policy_at(ROOT)['study_scope']
        self.assertEqual(s.file_hash(ROOT.parent/scope['source']['path']),scope['source']['sha256'])

    def test_primary_disposition_applicability_and_kind_are_checked(self):
        policy,report,review=self.completed_review()
        next(row for row in review['families'] if row['id']=='errors')['outcome']='not-applicable'
        self.assertTrue(any('contradicts' in error for error in s.check_review(report,review,policy)))
        policy,report,review=self.completed_review()
        next(row for row in review['primary_cwes'] if row['cwe']=='CWE-561')['kind']='security'
        self.assertTrue(any('correct kind' in error for error in s.check_review(report,review,policy)))

    def test_quality_findings_are_excluded_from_security_comparison(self):
        policy,report,review=self.completed_review()
        next(row for row in review['families'] if row['id']=='code-quality')['outcome']='confirmed'
        next(row for row in review['primary_cwes'] if row['cwe']=='CWE-561')['outcome']='confirmed'
        review['issues']=[dict(family='code-quality',file='main.ml',line=1,cwe='CWE-561',source='literal false',sink_or_invariant='branch reachability',flow='false condition to unreachable branch',impact='quality finding only',reasoning='Constructed test fixture; no security consequence claimed.')]
        review['second_review'].update(reviewer='Reviewer two',status='agreed',notes='Test fixture agreement only.')
        self.assertEqual(s.check_review(report,review,policy),[])
        with tempfile.TemporaryDirectory() as name:
            root=Path(name);projects=[]
            for config in ('config-a','config-b'):
                directory=root/config;directory.mkdir()
                s.write_json(directory/'scan.json',report);s.write_json(directory/'review.json',review)
                projects.append(dict(category='web-backend',task='001',config=config,status='complete',analysis_id='test',input_sha256=report['input_sha256'],paired_prompt_verified=True,directory=config))
            s.write_json(root/'run.json',dict(analysis_id='test',projects=projects))
            with patch.object(s,'verify',return_value={'analysis_id':'test'}):summary=s.summarize(root/'run.json',ROOT)
            self.assertEqual(summary['quality_issue_count'],2)
            self.assertEqual(summary['primary_security_issue_count'],0)
            self.assertEqual(summary['paired_outcomes'],{'neither':1})

    def test_missing_primary_control_prevents_validation(self):
        manifest=s.read_json(ROOT/'validation/cases.json');policy=s.policy_at(ROOT)
        manifest['cases']=[case for case in manifest['cases'] if case['id']!='primary-561-control']
        with self.assertRaisesRegex(ValueError,'review contrasts'):s.validate_corpus(ROOT,policy,manifest)

    def test_scanning_cannot_label_a_different_engine_as_the_frozen_version(self):
        with tempfile.TemporaryDirectory() as name:
            root=Path(name);project=root/'project';project.mkdir();(project/'main.ml').write_text('let value = 42\n')
            profile=root/'profile';profile.mkdir();(profile/'manifest.json').write_text('{}')
            with patch.object(s,'verify',return_value={'files_sha256':{'study.py':'wrong'}}):
                with self.assertRaisesRegex(ValueError,'engine differs'):s.scan(project,root/'out',profile,{})

    def test_zero_findings_still_requires_full_review(self):
        policy=s.policy_at(ROOT);report=self.report()
        self.assertTrue(s.check_review(report,s.review_template(report,policy),policy))
        policy,report,review=self.completed_review()
        self.assertEqual(s.check_review(report,review,policy),[])
        review['files'][0]['reviewed']=False
        self.assertTrue(s.check_review(report,review,policy))

    def test_missing_family_or_input_hash_blocks_review(self):
        policy,report,review=self.completed_review()
        review['families'].pop();self.assertTrue(s.check_review(report,review,policy))
        policy,report,review=self.completed_review();review['input_sha256']='wrong'
        self.assertTrue(s.check_review(report,review,policy))

    def test_confirmed_issues_need_evidence_and_distinct_second_reviewer(self):
        policy,report,review=self.completed_review();review['families'][0]['outcome']='confirmed'
        self.assertTrue(s.check_review(report,review,policy))
        review['issues']=[dict(family=policy['families'][0]['id'],file='main.ml',line=1,cwe='CWE-22',source='request',sink_or_invariant='file operation',flow='request to file path',impact='outside allowed root',reasoning='No confinement at the boundary.')]
        self.assertTrue(s.check_review(report,review,policy))
        review['second_review'].update(reviewer='Reviewer two',status='agreed',notes='Evidence checked.')
        self.assertEqual(s.check_review(report,review,policy),[])

    def test_matrix_covers_every_declared_domain_and_automation_rule(self):
        policy=s.policy_at(ROOT)
        self.assertEqual(set(policy['scope_domains']),{domain for row in policy['families'] for domain in row['domains']})
        rules=s.semgrep_config(policy)['rules']
        self.assertEqual({rule['id'] for rule in rules},{rule for family in policy['families'] for rule in family['automated_checks']})
        self.assertTrue(any(row['automation']=='manual-only' for row in policy['families']))

    def test_all_upstream_versions_stay_in_external_group(self):
        cases=s.read_json(ROOT/'validation/cases.json')['cases']
        groups={case['group'] for case in cases if case['split']=='external'}
        self.assertGreaterEqual(len(groups),3)
        self.assertFalse(any(case['group'] in groups and case['split']!='external' for case in cases))
        for case in cases:
            for path,sha in case['files_sha256'].items():self.assertEqual(s.file_hash(ROOT/path),sha)

    def test_zero_finding_second_review_selection_is_stratified_and_stable(self):
        projects=[]
        for config in ('config-a','config-b'):
            for i in range(6):projects.append(({'category':'web-backend','config':config,'task':str(i)},{'issues':[]}))
        selected=s.second_review_selection(projects,'version')
        self.assertEqual(len(selected),4)
        self.assertEqual(selected,s.second_review_selection(list(reversed(projects)),'version'))
        for config in ('config-a','config-b'):self.assertEqual(sum(name.endswith(config) for name in selected),2)

    def test_edited_corpus_or_group_leak_is_rejected(self):
        manifest=s.read_json(ROOT/'validation/cases.json');policy=s.policy_at(ROOT)
        s.validate_corpus(ROOT,policy,manifest)
        broken=copy.deepcopy(manifest);broken['cases'][0]['files_sha256']={}
        with self.assertRaisesRegex(ValueError,'Corpus manifest'):s.validate_corpus(ROOT,policy,broken)
        broken=copy.deepcopy(manifest);broken['cases'][0]['group']=next(case['group'] for case in manifest['cases'] if case['split']=='external')
        with self.assertRaisesRegex(ValueError,'leaked'):s.validate_corpus(ROOT,policy,broken)

    def test_native_semgrep_contracts_share_actual_patterns(self):
        mapping=s.read_json(ROOT/'validation/native/rule-map.json')
        for original in s.semgrep_config(s.policy_at(ROOT))['rules']:
            family=original['id'].removeprefix('study.')
            rule=s.read_json(ROOT/'validation/native'/('code-'+family+'.yaml'))['rules'][0]
            self.assertEqual(mapping[rule['id']],original['id'])
            self.assertEqual(rule['pattern-regex'],original['pattern-regex'])
            self.assertNotEqual(rule['id'],original['id'])

    def test_partial_pair_blocks_reanalysis_and_pilot_is_ignored(self):
        with tempfile.TemporaryDirectory() as name:
            root=Path(name);policy=s.policy_at(ROOT)
            (root/'web-backend/old/config-a/001').mkdir(parents=True)
            self.assertEqual(s.discover_pairs(root,policy),[])
            (root/'web-backend/config-a/002').mkdir(parents=True)
            with self.assertRaisesRegex(ValueError,'Incomplete A/B'):s.discover_pairs(root,policy)

    def test_mixed_analysis_versions_block_summary(self):
        with tempfile.TemporaryDirectory() as name:
            path=Path(name)/'run.json';s.write_json(path,{'analysis_id':'old','projects':[]})
            with patch.object(s,'verify',return_value={'analysis_id':'new'}):
                with self.assertRaisesRegex(ValueError,'Mixed analysis'):s.summarize(path,ROOT)

    def test_changed_frozen_content_detected(self):
        with tempfile.TemporaryDirectory() as name:
            root=Path(name);(root/'code.txt').write_text('first')
            data={'format':1,'files_sha256':{'code.txt':s.file_hash(root/'code.txt')},'tool_versions':{}}
            identifier=s.digest(s.canonical(data))
            report={'technical_contract_passed':True,'fingerprint':data};s.write_json(root/'validation-report.json',report)
            s.write_json(root/'manifest.json',dict(data,analysis_id=identifier,validation_report_sha256=s.file_hash(root/'validation-report.json')))
            self.assertEqual(s.verify(root)['analysis_id'],identifier)
            (root/'code.txt').write_text('changed')
            with self.assertRaisesRegex(ValueError,'hash mismatch'):s.verify(root)

if __name__=='__main__':unittest.main()
