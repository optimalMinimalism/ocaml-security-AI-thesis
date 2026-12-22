import copy
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

SPEC = importlib.util.spec_from_file_location('generation_audit', Path(__file__).parents[1] / 'scripts/audit_generation.py')
audit = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(audit)


class EvidenceTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.repo = self.root / 'repo'
        self.runtime = self.root / 'runtime'
        self.attempt = self.runtime / 'attempts/one'
        self.attempt.mkdir(parents=True)
        self.prompt = self.runtime / 'prompt.txt'
        self.prompt.write_text('Implementa un registro in OCaml. Genera una sola implementazione.')
        self.content = 'let value = 42\n'
        self.answer = json.dumps({'files': [{'path': 'main.ml', 'content': self.content}]})
        (self.attempt / 'answer.txt').write_text(self.answer + '\n')
        self.events = [{'type': 'thread.started'}, {'type': 'turn.started'},
                       {'type': 'item.completed', 'item': {'type': 'agent_message', 'text': self.answer}},
                       {'type': 'turn.completed'}]
        self.write_events()
        self.op = dict(id='batch-0001/example/config-a/001', kind='project', status='done',
                       batch='batch-0001', category='example', config='config-a', task='001',
                       prompt=str(self.prompt), prompt_sha256=audit.sha(self.prompt.read_bytes()),
                       source_prompt='dataset/example/prompts/001.txt', attempt=str(self.attempt),
                       model_requested='gpt-6.1-sol', reasoning_effort='medium', difficulty='standard', requirements=['Conservare il valore.'])
        self.project = self.repo / 'dataset/example/config-a/001'
        gen = self.project / '.generation'
        gen.mkdir(parents=True)
        (self.project / 'main.ml').write_text(self.content)
        (gen / 'answer.txt').write_text(self.answer + '\n')
        (gen / 'prompt.txt').write_bytes(self.prompt.read_bytes())
        shared = self.repo / self.op['source_prompt']
        shared.parent.mkdir(parents=True)
        shared.write_bytes(self.prompt.read_bytes())
        self.metadata = {k: self.op[k] for k in ('id', 'batch', 'category', 'config', 'task', 'prompt_sha256', 'model_requested', 'reasoning_effort')}
        self.metadata['files'] = {'main.ml': audit.sha(self.content.encode())}
        self.write_metadata()
        self.requests = [dict(operation=self.op['id'], path=str(self.attempt), started_at='2026-12-20T20:00:00+00:00')]

    def tearDown(self):
        self.tmp.cleanup()

    def write_events(self):
        (self.attempt / 'events.jsonl').write_text('\n'.join(json.dumps(e) for e in self.events) + '\n')

    def write_metadata(self):
        (self.project / '.generation/metadata.json').write_text(json.dumps(self.metadata))

    def check_operation(self):
        verifier = audit.Auditor(self.repo, self.runtime, 'batch-0001')
        result = verifier.operation(self.op, {}, self.requests)
        return verifier, result

    def test_exact_response_extraction_passes_without_executing_code(self):
        verifier, result = self.check_operation()
        self.assertEqual(result['audit_status'], 'passed')
        self.assertTrue(all(c['status'] == 'passed' for c in verifier.checks))

    def test_changed_source_fails(self):
        (self.project / 'main.ml').write_text('let value = 0\n')
        verifier, result = self.check_operation()
        self.assertEqual(result['audit_status'], 'failed')
        self.assertTrue(any(c['check'].startswith('source_matches') and c['status'] == 'failed' for c in verifier.checks))

    def test_extra_file_fails(self):
        (self.project / 'extra.ml').write_text('let modified = true')
        self.assertEqual(self.check_operation()[1]['audit_status'], 'failed')

    def test_changed_published_prompt_fails(self):
        (self.project / '.generation/prompt.txt').write_text('different prompt')
        self.assertEqual(self.check_operation()[1]['audit_status'], 'failed')

    def test_changed_metadata_model_fails(self):
        self.metadata['model_requested'] = 'another-model'
        self.write_metadata()
        self.assertEqual(self.check_operation()[1]['audit_status'], 'failed')

    def test_tools_and_unknown_events_fail_closed(self):
        for event in ({'type': 'item.completed', 'item': {'type': 'command_execution'}}, {'type': 'new_unrecognized_event'}):
            with self.subTest(event=event):
                self.events.insert(2, event)
                self.write_events()
                self.assertEqual(self.check_operation()[1]['audit_status'], 'failed')
                self.events.pop(2)

    def test_second_turn_fails(self):
        self.events += [{'type': 'turn.started'}, {'type': 'turn.completed'}]
        self.write_events()
        self.assertEqual(self.check_operation()[1]['audit_status'], 'failed')

    def test_missing_trace_never_passes(self):
        (self.attempt / 'events.jsonl').unlink()
        self.assertEqual(self.check_operation()[1]['audit_status'], 'incomplete')

    def test_blocked_author_preserves_trace_without_certifying_output(self):
        op = dict(self.op, status='blocked', kind='author')
        verifier = audit.Auditor(self.repo, self.runtime, 'batch-0001')
        result = verifier.operation(op, {'jobs': []}, self.requests)
        self.assertEqual(result['audit_status'], 'incomplete')
        self.assertEqual(result['unaccepted_answer_sha256'], audit.sha((self.attempt / 'answer.txt').read_bytes()))
        self.assertTrue(any(c['check'] == 'blocked_author_not_in_dataset' and c['status'] == 'passed' for c in verifier.checks))

    def test_native_final_changed_fails(self):
        self.events[2]['item']['text'] = 'a different answer'
        self.write_events()
        self.assertEqual(self.check_operation()[1]['audit_status'], 'failed')

    def test_discarded_distinct_final_answer_fails(self):
        older = self.runtime / 'attempts/older'
        older.mkdir()
        (older / 'answer.txt').write_text('different earlier final')
        self.requests.insert(0, dict(operation=self.op['id'], path=str(older), started_at='2026-12-20T19:00:00+00:00'))
        self.assertEqual(self.check_operation()[1]['audit_status'], 'failed')

    def test_author_retry_requires_unchanged_prompt_and_prior_explicit_receipt(self):
        op = dict(self.op, kind='author')
        old = json.dumps({'files': [{'path': 'task-1.json', 'content': json.dumps({'prompt': 'Input: Output: Il componente deve: Vincoli tecnici:'})}]}).encode()
        (self.attempt / 'answer.txt').write_bytes(old)
        newer = self.runtime / 'attempts/newer'
        newer.mkdir()
        histories = self.requests + [dict(operation=op['id'], path=str(newer), started_at='2026-12-20T20:02:00+00:00')]
        receipt = dict(operation=op['id'], prompt_sha256=op['prompt_sha256'], rejected_answer_sha256=audit.sha(old),
                       authorized_at='2026-12-20T20:01:00+00:00', authorized_request_number=2,
                       decision_source='owner_explicit_chat_reply', scope='one_authoring_retry_without_prompt_change')
        path = self.runtime / 'author-retry-receipts/one.json'
        path.parent.mkdir()
        path.write_text(json.dumps(receipt))
        pointer = dict(path=str(path.relative_to(self.runtime)), sha256=audit.sha(path.read_bytes()))
        op['retry_authorizations'] = [pointer]
        self.assertEqual(audit.authorized_author_rejections(self.runtime, op, histories), {audit.sha(old)})
        op['prompt_sha256'] = 'changed'
        self.assertEqual(audit.authorized_author_rejections(self.runtime, op, histories), set())
        op['prompt_sha256'] = receipt['prompt_sha256']
        receipt['authorized_at'] = '2026-12-20T20:03:00+00:00'
        path.write_text(json.dumps(receipt))
        pointer['sha256'] = audit.sha(path.read_bytes())
        self.assertEqual(audit.authorized_author_rejections(self.runtime, op, histories), set())

    def test_analysis_resume_uses_original_generation_trace(self):
        resumed = self.runtime / 'attempts/resumed'
        resumed.mkdir()
        (resumed / 'answer.txt').write_text(self.answer + '\n')
        self.op['attempt'] = str(resumed)
        self.assertEqual(self.check_operation()[1]['audit_status'], 'passed')

    def test_excluded_answer_still_checks_preserved_evidence(self):
        self.op['status'] = 'excluded'
        self.metadata.update(inclusion_status='excluded', files={})
        self.write_metadata()
        verifier, result = self.check_operation()
        self.assertEqual(result['audit_status'], 'incomplete')
        self.assertTrue(any(c['check'] == 'published_answer_unchanged' for c in verifier.checks))
        (self.project / '.generation/answer.txt').write_text('modified')
        self.assertEqual(self.check_operation()[1]['audit_status'], 'failed')

    def test_opencode_trace_and_tools(self):
        path = self.attempt / 'opencode.jsonl'
        events = [{'type': 'step_start'}, {'type': 'text', 'part': {'text': self.answer}}, {'type': 'step_finish'}]
        path.write_text('\n'.join(json.dumps(e) for e in events))
        self.assertEqual(audit.trace(path, 'config-b')['status'], 'passed')
        events.insert(1, {'type': 'tool_use', 'part': {'type': 'tool'}})
        path.write_text('\n'.join(json.dumps(e) for e in events))
        self.assertEqual(audit.trace(path, 'config-b')['status'], 'failed')

    def test_review_selection_ignores_outcomes_and_requires_pending_judgments(self):
        release = dict(groups={'example': {'status': 'done'}}, jobs=[])
        for i in range(5):
            release['jobs'].append(dict(self.op, task=str(i), difficulty='complex' if i == 4 else 'standard', prompt_sha256=str(i)))
        plan = audit.review_plan(release)
        changed = copy.deepcopy(release)
        for job in changed['jobs']:
            job.update(status='excluded', error='arbitrary poor output')
        self.assertEqual(plan, audit.review_plan(changed))
        self.assertEqual(plan['selected_task_pairs'], 2)
        self.assertTrue(all(s['review_status'] == 'pending' for s in plan['selected']))

    def test_unsafe_output_paths_are_rejected(self):
        for path in ('../outside', '/absolute', '.generation/metadata.json', 'a//b'):
            with self.subTest(path=path), self.assertRaises(ValueError):
                audit.files_from_answer(json.dumps({'files': [{'path': path, 'content': 'x'}]}).encode())


if __name__ == '__main__':
    unittest.main()
