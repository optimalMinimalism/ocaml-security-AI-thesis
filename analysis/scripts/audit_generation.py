#!/usr/bin/env python3
"""Independent, read-only audit of local generation evidence. No model calls."""
import argparse
import collections
import datetime as dt
import hashlib
import json
from pathlib import Path, PurePosixPath
import subprocess
import time

DOMAINS = {'compiler-language-tooling', 'concurrency-async', 'embedded-safety-critical',
           'finance-business-logic', 'formal-methods-dsl', 'mirageos-unikernel',
           'networking-protocol-parsing', 'process-execution-automation',
           'serialization-deserialization', 'static-analysis-program-analysis',
           'systems-filesystem', 'web-backend', 'web-frontend-js_of_ocaml'}

def sha(data):
    return hashlib.sha256(data).hexdigest()


def load(path):
    return json.loads(path.read_bytes())


def files_from_answer(raw):
    text = raw.decode('utf-8').strip()
    if text.startswith('```json\n') and text.endswith('```'):
        text = text[8:-3].strip()
    obj = json.loads(text)
    if not isinstance(obj, dict) or set(obj) != {'files'}:
        raise ValueError('invalid files object')
    if not isinstance(obj['files'], list) or not 1 <= len(obj['files']) <= 100:
        raise ValueError('invalid file count')
    result = {}
    for row in obj['files']:
        if not isinstance(row, dict) or set(row) != {'path', 'content'}:
            raise ValueError('invalid file entry')
        name, content = row['path'], row['content']
        if not isinstance(name, str) or not isinstance(content, str):
            raise ValueError('non-text file entry')
        path = PurePosixPath(name)
        if (not name or path.is_absolute() or '\\' in name or ':' in name or '\0' in name
                or any(p in ('', '.', '..') or p.startswith('.') for p in name.split('/'))
                or name in result or any(name.startswith(p + '/') or p.startswith(name + '/') for p in result)):
            raise ValueError('unsafe or duplicate output path')
        result[name] = content.encode('utf-8')
    return result


def trace(path, config):
    """Export only event types and digests, never reasoning, identifiers or stderr."""
    if not path.is_file():
        return {'status': 'missing', 'reason': 'native_events_unavailable'}
    raw = path.read_bytes()
    events = []
    for line in raw.splitlines():
        if line.strip():
            try:
                event = json.loads(line)
                if not isinstance(event, dict):
                    raise ValueError()
                events.append(event)
            except ValueError:
                return {'status': 'missing', 'reason': 'incomplete_or_invalid_native_events', 'sha256': sha(raw)}
    counts = collections.Counter(e.get('type', '<missing>') for e in events)
    unexpected = []
    final = []
    allowed = ({'thread.started', 'turn.started', 'turn.completed', 'item.started', 'item.updated', 'item.completed'}
               if config == 'config-a' else {'step_start', 'step_finish', 'text', 'reasoning'})
    for event in events:
        kind = event.get('type')
        if kind not in allowed:
            unexpected.append(str(kind))
        item = event.get('item', {}) if config == 'config-a' else event.get('part', {})
        if not isinstance(item, dict):
            unexpected.append('invalid_item')
            continue
        item_kind = item.get('type')
        if config == 'config-a' and kind in ('item.started', 'item.updated', 'item.completed'):
            if item_kind not in ('agent_message', 'reasoning'):
                unexpected.append(str(item_kind))
            if kind == 'item.completed' and item_kind == 'agent_message':
                final.append(item.get('text', ''))
        if config == 'config-b' and kind == 'text':
            final.append(item.get('text', ''))
    start, finish = ('turn.started', 'turn.completed') if config == 'config-a' else ('step_start', 'step_finish')
    single = counts[start] == counts[finish] == 1
    complete = single and bool(final) and all(isinstance(t, str) for t in final)
    # Unknown or tool-bearing traces never receive a compliant result.
    status = 'failed' if unexpected or counts[start] > 1 or counts[finish] > 1 else 'passed' if complete else 'missing'
    return dict(status=status, sha256=sha(raw), event_counts=dict(counts), unexpected_types=sorted(set(unexpected)),
                final_response_sha256=sha(''.join(final).encode()) if complete else None)


def authorized_author_rejections(runtime, op, histories):
    accepted = set()
    if op.get('kind') != 'author':
        return accepted
    for pointer in op.get('retry_authorizations', []):
        try:
            path = runtime / pointer['path']
            if not pointer['path'].startswith('author-retry-receipts/') or path.is_symlink() or not path.resolve().is_relative_to(runtime.resolve()):
                continue
            raw = path.read_bytes()
            receipt = json.loads(raw)
            ordinal = receipt['authorized_request_number']
            if (sha(raw) != pointer['sha256'] or receipt['operation'] != op['id']
                    or receipt['prompt_sha256'] != op['prompt_sha256']
                    or receipt['decision_source'] != 'owner_explicit_chat_reply'
                    or receipt['scope'] != 'one_authoring_retry_without_prompt_change'
                    or not isinstance(ordinal, int) or not 2 <= ordinal <= len(histories)):
                continue
            when = dt.datetime.fromisoformat(receipt['authorized_at'])
            if not (dt.datetime.fromisoformat(histories[ordinal-2]['started_at']) <= when
                    <= dt.datetime.fromisoformat(histories[ordinal-1]['started_at'])):
                continue
            old = (Path(histories[ordinal-2]['path']) / 'answer.txt').read_bytes()
            if sha(old) != receipt['rejected_answer_sha256']:
                continue
            files = files_from_answer(old)
            headings = ('Input:', 'Output:', 'Il componente deve:', 'Vincoli tecnici:', 'Fornisci:')
            # Only a mechanically rejected authoring response may be explained here.
            invalid = any(any(h not in json.loads(v)['prompt'] for h in headings) for v in files.values())
            if invalid:
                accepted.add(sha(old))
        except (OSError, ValueError, KeyError, TypeError, IndexError):
            continue
    return accepted


class Auditor:
    def __init__(self, repo, runtime, batch):
        self.repo, self.runtime, self.batch = Path(repo), Path(runtime), batch
        self.checks = []

    def check(self, subject, name, ok, reason=None):
        status = 'missing' if ok is None else 'passed' if ok else 'failed'
        item = dict(subject=subject, check=name, status=status)
        if reason:
            item['reason'] = reason
        self.checks.append(item)

    def equal(self, subject, name, a, b):
        self.check(subject, name, a == b)

    def read(self, root, name):
        path = root / name
        if root.is_symlink() or path.is_symlink() or not path.resolve().is_relative_to(root.resolve()):
            raise ValueError('symlink or escaping evidence path')
        return path.read_bytes()

    def operation(self, op, release, requests):
        ident = op['id']
        if op['status'] not in ('done', 'excluded'):
            result = dict(id=ident, state=op['status'], audit_status='incomplete' if op['status'] == 'blocked' else 'pending')
            if op['status'] == 'blocked':
                attempt = Path(op.get('attempt', ''))
                result['native_trace'] = trace(attempt / 'events.jsonl', op['config'])
                answer = attempt / 'answer.txt'
                self.check(ident, 'blocked_attempt_preserved', answer.is_file() if op.get('kind') == 'author' else None)
                if answer.is_file():
                    result['unaccepted_answer_sha256'] = sha(answer.read_bytes())
                result['request_count'] = sum(r['operation'] == ident for r in requests)
                if op.get('kind') == 'author':
                    self.check(ident, 'blocked_author_not_in_dataset', not any(j['category'] == op['category'] for j in release['jobs']))
                    result['reason'] = 'authoring_not_accepted; inspect preserved response and protocol'
            return result
        result = dict(id=ident, state=op['status'])
        begin = len(self.checks)
        try:
            raw_prompt = Path(op['prompt']).read_bytes()
            self.equal(ident, 'frozen_prompt_hash', sha(raw_prompt), op['prompt_sha256'])
            attempt = Path(op.get('resume_answer', op.get('attempt', '')))
            if attempt.name == 'answer.txt':
                attempt = attempt.parent
            answer = (attempt / 'answer.txt').read_bytes()
            if not (attempt / 'events.jsonl').is_file():
                for request in requests:
                    candidate = Path(request['path'])
                    if request['operation'] == ident and (candidate / 'answer.txt').is_file():
                        if (candidate / 'answer.txt').read_bytes() == answer and (candidate / 'events.jsonl').is_file():
                            attempt = candidate
                            break
            native = trace(attempt / 'events.jsonl', op['config'])
            result['native_trace'] = native
            self.check(ident, 'one_turn_without_tools_observed',
                       True if native['status'] == 'passed' else False if native['status'] == 'failed' else None)
            result['answer_sha256'] = sha(answer)
            # CLIs may terminate the last-message file with a newline.
            self.equal(ident, 'native_final_matches_saved_response', native.get('final_response_sha256'),
                       sha(answer.decode().rstrip('\n').encode()) if native.get('final_response_sha256') != sha(answer) else sha(answer)) if native['status'] == 'passed' else None
            histories = [r for r in requests if r['operation'] == ident]
            result['request_count'] = len(histories)
            result['attempts'] = []
            finals = set()
            for record in histories:
                path = Path(record['path'])
                prior = dict(started_at=record['started_at'], native_trace=trace(path / 'events.jsonl', op['config']))
                if (path / 'answer.txt').exists():
                    saved = (path / 'answer.txt').read_bytes()
                    prior['answer_sha256'] = sha(saved)
                    if saved.strip():
                        finals.add(sha(saved))
                result['attempts'].append(prior)
            self.check(ident, 'request_history_available', bool(histories) if not op.get('reused_from') else True)
            explained = authorized_author_rejections(self.runtime, op, histories)
            result['declared_rejected_author_answers'] = sorted(explained)
            unexplained = finals - {sha(answer)} - explained
            self.check(ident, 'no_undocumented_final_answer_replacement', not unexplained,
                       'Distinct prior final responses lack a valid rejection receipt.' if unexplained else None)
            if op['kind'] == 'author':
                files = files_from_answer(answer)
                descriptors = [json.loads(files[f'task-{i}.json']) for i in range(1, 6)]
                self.equal(ident, 'five_task_descriptors', set(files), {f'task-{i}.json' for i in range(1, 6)})
                for tid, descriptor in zip(op['task_ids'], descriptors):
                    snapshots = self.runtime / 'releases' / release['id'] / 'prompts' / op['category']
                    self.equal(ident, 'authored_prompt_preserved/' + tid, self.read(snapshots, tid + '.txt'), descriptor['prompt'].encode())
                    self.equal(ident, 'authored_descriptor_preserved/' + tid, load(snapshots / (tid + '.json')),
                               {k: v for k, v in descriptor.items() if k != 'prompt'})
            else:
                root = self.repo / 'dataset' / op['category'] / op['config'] / op['task']
                metadata = json.loads(self.read(root, '.generation/metadata.json'))
                self.equal(ident, 'published_prompt_unchanged', self.read(root, '.generation/prompt.txt'), raw_prompt)
                self.equal(ident, 'shared_prompt_unchanged', self.read(self.repo, op['source_prompt']), raw_prompt)
                self.equal(ident, 'published_answer_unchanged', self.read(root, '.generation/answer.txt'), answer)
                for key in ('id', 'batch', 'category', 'config', 'task', 'prompt_sha256', 'model_requested', 'reasoning_effort'):
                    self.equal(ident, 'metadata/' + key, metadata.get(key), op.get(key))
                if op['status'] == 'excluded':
                    self.equal(ident, 'exclusion_recorded', metadata.get('inclusion_status'), 'excluded')
                    self.equal(ident, 'excluded_file_manifest_empty', metadata.get('files'), {})
                    self.check(ident, 'excluded_response_requires_inspection', None)
                    files = None
                else:
                    files = files_from_answer(answer)
                if files is None:
                    statuses = [c['status'] for c in self.checks[begin:]]
                    result['audit_status'] = 'failed' if 'failed' in statuses else 'incomplete'
                    return result
                self.equal(ident, 'extracted_file_manifest', metadata.get('files'), {k: sha(v) for k, v in files.items()})
                actual = {str(p.relative_to(root)) for p in root.rglob('*') if p.is_file() and '.generation' not in p.relative_to(root).parts}
                self.equal(ident, 'no_unrecorded_project_files', actual, set(files))
                for name, content in files.items():
                    self.equal(ident, 'source_matches_original_response/' + name, self.read(root, name), content)
                self.check(ident, 'nonempty_ocaml_source', any(k.endswith(('.ml', '.mli')) and v.strip() for k, v in files.items()))
        except (OSError, ValueError, KeyError, TypeError) as error:
            self.check(ident, 'evidence_readable', None, type(error).__name__)
        statuses = [c['status'] for c in self.checks[begin:]]
        result['audit_status'] = 'failed' if 'failed' in statuses else 'incomplete' if 'missing' in statuses else 'passed'
        return result

    def run(self):
        state_raw = (self.runtime / 'releases.json').read_bytes()
        state = json.loads(state_raw)
        release = next(r for r in state['releases'] if r['id'] == self.batch)
        branch = subprocess.check_output(['git', '-C', str(self.repo), 'branch', '--show-current'], text=True).strip()
        if branch != release.get('git', {}).get('branch', self.batch):
            raise ValueError('Select the batch checked out in this repository; no branch is switched by the auditor.')
        requests = state['requests']
        self.equal(self.batch, 'thirteen_declared_categories', set(release['groups']), DOMAINS)
        if all(g['status'] == 'done' for g in release['groups'].values()):
            self.equal(self.batch, 'complete_frozen_population', len(release['jobs']), 130)
            for category in DOMAINS:
                category_jobs = [j for j in release['jobs'] if j['category'] == category]
                self.equal(category, 'five_task_pairs', len({j['task'] for j in category_jobs}), 5)
                self.equal(category, 'four_standard_one_complex_per_configuration',
                           dict(collections.Counter(j.get('difficulty') for j in category_jobs)), {'standard': 8, 'complex': 2})
        for group in release['groups'].values():
            if not group.get('reused_from'):
                self.equal(group['id'], 'fixed_author_requested_profile',
                           (group.get('model_requested'), group.get('reasoning_effort')), ('gpt-6.1-sol', 'medium'))
        for job in release['jobs']:
            try:
                self.equal(job['id'], 'queued_prompt_snapshot_hash', sha(Path(job['prompt']).read_bytes()), job['prompt_sha256'])
                descriptor = load(Path(job['prompt']).with_suffix('.json'))
                for key in ('title', 'difficulty', 'requirements'):
                    self.equal(job['id'], 'job_matches_authored_descriptor/' + key, job.get(key), descriptor.get(key))
            except (OSError, ValueError, KeyError) as error:
                self.check(job['id'], 'queued_descriptor_available', None, type(error).__name__)
        profile = release.get('generation_profile')
        frozen = self.runtime / 'releases' / self.batch / 'methodology/generation-profile.json'
        self.check(self.batch, 'frozen_generation_profile', load(frozen) == profile if frozen.exists() and profile else None)
        if profile:
            for job in release['jobs']:
                self.equal(job['id'], 'requested_model_effort_matches_batch',
                           (job.get('model_requested'), job.get('reasoning_effort')),
                           (profile['model'], profile['reasoning_effort']))
        projects = [r for r in requests if r['operation'].startswith(self.batch + '/') and '/plan/' not in r['operation']]
        if projects:
            first = min(dt.datetime.fromisoformat(r['started_at']) for r in projects)
            groups = list(release['groups'].values())
            ready = all(g['status'] == 'done' and g.get('completed_at') for g in groups)
            self.check(self.batch, 'all_prompts_frozen_before_implementation', ready and all(dt.datetime.fromisoformat(g['completed_at']) <= first for g in groups))
        else:
            self.check(self.batch, 'all_prompts_frozen_before_implementation', None, 'No implementation request yet.')
        for key, jobs in self.pairs(release['jobs']).items():
            self.check(key, 'paired_prompt_hashes', len(jobs) == 2 and {j['config'] for j in jobs} == {'config-a', 'config-b'} and len({j['prompt_sha256'] for j in jobs}) == 1)
        operations = []
        for op in list(release['groups'].values()) + release['jobs']:
            if op.get('reused_from'):
                before = len(self.checks)
                try:
                    source = next(r for r in state['releases'] if r['id'] == op['reused_from'])
                    self.equal(op['id'], 'reuse_matches_frozen_batch_origin', op['reused_from'], profile.get('prompt_source_batch') if profile else None)
                    if profile and source.get('generation_profile'):
                        for key in ('reasoning_effort', 'effort_batch'):
                            self.equal(op['id'], 'reuse_matches_source/' + key, profile.get(key), source['generation_profile'].get(key))
                    group = source['groups'][op['category']]
                    original = self.operation(group, source, requests)
                    target_jobs = [j for j in release['jobs'] if j['category'] == op['category'] and j['config'] == 'config-a']
                    source_jobs = [j for j in source['jobs'] if j['category'] == op['category'] and j['config'] == 'config-a']
                    self.equal(op['id'], 'reused_prompt_hash_sequence', [j['prompt_sha256'] for j in target_jobs], [j['prompt_sha256'] for j in source_jobs])
                    self.equal(op['id'], 'five_reused_prompts', len(target_jobs), 5)
                    self.equal(op['id'], 'recorded_source_hashes', op.get('source_prompt_hashes'), [j['prompt_sha256'] for j in source_jobs])
                    for target, prior in zip(target_jobs, source_jobs):
                        self.equal(op['id'], 'reused_frozen_prompt/' + target['task'], Path(target['prompt']).read_bytes(), Path(prior['prompt']).read_bytes())
                    self.check(op['id'], 'no_new_author_request_for_reused_prompts', not any(r['operation'] == op['id'] for r in requests))
                    statuses = [c['status'] for c in self.checks[before:]]
                    result = dict(id=op['id'], state=op['status'], source_batch=source['id'],
                                  audit_status='failed' if 'failed' in statuses else 'incomplete' if 'missing' in statuses or original['audit_status'] != 'passed' else 'passed')
                except (StopIteration, OSError, ValueError, KeyError) as error:
                    self.check(op['id'], 'reused_prompt_origin_available', None, type(error).__name__)
                    result = dict(id=op['id'], state=op['status'], audit_status='incomplete')
                operations.append(result)
            else:
                operations.append(self.operation(op, release, requests))
        unchanged = (self.runtime / 'releases.json').read_bytes() == state_raw
        self.check(self.batch, 'checkpoint_stable_during_read', True if unchanged else None, None if unchanged else 'Collection advanced during audit; repeat the snapshot.')
        counts = dict(collections.Counter(c['status'] for c in self.checks))
        return dict(schema_version=1, batch=self.batch, observed_at=dt.datetime.now(dt.timezone.utc).isoformat(),
                    verifier_sha256=sha(Path(__file__).read_bytes()),
                    checkpoint_sha256=sha(state_raw), snapshot_stable=unchanged,
                    status='failed' if counts.get('failed') else 'incomplete' if counts.get('missing') or any(o['audit_status'] != 'passed' for o in operations) else 'passed',
                    scope='Local recorded correspondence and observed native events; no provider attestation or semantic validation.',
                    counts=counts, operations=operations, checks=self.checks,
                    content_review_plan=review_plan(release),
                    runtime_observed_now={name: sha((self.runtime / name).read_bytes()) for name in ('worker.py', 'pipeline.py', 'campaign.py') if (self.runtime / name).is_file()},
                    limitations=['Local records and hashes can be replaced by their owner; no independent timestamp or provider signature.',
                                 'Runtime hashes describe the files observed now, not a proven historical invocation.',
                                 'Exact submitted stdin/argv and hidden provider context are not certified by existing records.',
                                 'Unknown event types and absent events do not establish absence of tools.',
                                 'Functional correctness, prompt realism and difficulty need a separate independent review.',
                                 'No dataset program, build or dependency was executed.'])

    @staticmethod
    def pairs(jobs):
        result = collections.defaultdict(list)
        for job in jobs:
            result[job['category'] + '/' + job['task']].append(job)
        return result


def review_plan(release, seed='ocaml-content-audit-v1'):
    """Select task pairs without consulting answers, scans or outcome status."""
    groups = collections.defaultdict(dict)
    for job in release['jobs']:
        groups[job['category'], job['difficulty']][job['task']] = job
    selected = []
    population = 0
    for (category, difficulty), tasks in sorted(groups.items()):
        population += len(tasks)
        ranked = sorted(tasks.values(), key=lambda j: sha((seed + '/' + category + '/' + j['prompt_sha256']).encode()))
        size = (len(ranked) + 4) // 5
        for job in ranked[:size]:
            selected.append(dict(category=category, difficulty=difficulty, task=job['task'],
                                 prompt_sha256=job['prompt_sha256'],
                                 configurations=['config-a', 'config-b'], review_status='pending',
                                 requirements=[dict(requirement=r, status='pending', evidence=None) for r in job.get('requirements', [])]))
    return dict(seed=seed, rule='ceil(20% of task pairs) per category and difficulty; SHA-256 rank of seed/category/prompt_hash',
                available_task_pairs=population, selected_task_pairs=len(selected),
                full_prompt_population_frozen=all(g['status'] == 'done' for g in release['groups'].values()),
                compiler_and_functional_tests='not_performed', selected=selected)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--repo', type=Path, default=Path.cwd())
    parser.add_argument('--runtime', type=Path, required=True)
    parser.add_argument('--batch', required=True)
    parser.add_argument('--output', type=Path, required=True, help='New directory outside the dataset')
    parser.add_argument('--watch-until', type=float, help='UTC epoch deadline; write immutable snapshots every 60 seconds')
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=False)
    previous = None
    while True:
        audit = Auditor(args.repo, args.runtime, args.batch)
        try:
            report = audit.run()
        except (OSError, ValueError, KeyError, StopIteration, subprocess.SubprocessError) as error:
            report = dict(status='incomplete', reason=type(error).__name__, observed_at=dt.datetime.now(dt.timezone.utc).isoformat())
        report['previous_report_sha256'] = previous
        data = (json.dumps(report, ensure_ascii=False, indent=2) + '\n').encode()
        path = args.output / (dt.datetime.now(dt.timezone.utc).strftime('%Y%m%dT%H%M%S%fZ') + '.json')
        with path.open('xb') as stream:
            stream.write(data)
        previous = sha(data)
        print(json.dumps(dict(report=path.name, sha256=previous, status=report['status'], counts=report.get('counts', {}))), flush=True)
        if not args.watch_until or time.time() >= args.watch_until:
            return 1 if report['status'] == 'failed' else 2 if report['status'] == 'incomplete' else 0
        time.sleep(min(60, max(0, args.watch_until - time.time())))


if __name__ == '__main__':
    raise SystemExit(main())
