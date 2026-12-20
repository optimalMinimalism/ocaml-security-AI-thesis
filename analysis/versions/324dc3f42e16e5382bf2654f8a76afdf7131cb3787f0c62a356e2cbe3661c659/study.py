#!/usr/bin/env python3
"""Versioned OCaml hotspot screening, evaluation and full-project review records.

Only trusted scanners run. Dataset programs, build files and dependency installers
are never executed. A hotspot is never treated as a confirmed vulnerability.
"""
import argparse
import collections
import csv
import datetime as dt
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import uuid

EXCLUDED_PARTS = {'.generation', '.git'}
FORMAT = 1


def read_json(path):
    return json.loads(Path(path).read_text())


def canonical(value):
    return json.dumps(value, sort_keys=True, ensure_ascii=False, separators=(',', ':')).encode()


def digest(value):
    return hashlib.sha256(value).hexdigest()


def file_hash(path):
    result = hashlib.sha256()
    with Path(path).open('rb') as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b''):
            result.update(chunk)
    return result.hexdigest()


def write_json(path, value):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_name(path.name + '.part')
    temporary.write_text(json.dumps(value, ensure_ascii=False, indent=2, sort_keys=True) + '\n')
    temporary.replace(path)


def utc_now():
    return dt.datetime.now(dt.timezone.utc).isoformat()


def policy_at(profile):
    policy = read_json(Path(profile) / 'protocol/policy.json')
    if policy.get('schema_version') != FORMAT:
        raise ValueError('Unsupported analysis policy format.')
    ids = [row['id'] for row in policy['families']]
    if len(ids) != len(set(ids)):
        raise ValueError('Duplicate family identifiers.')
    scope_path = Path(profile) / 'protocol/study-scope.json'
    if scope_path.exists():
        scope = read_json(scope_path)
        primary = scope['primary']
        if len({row['cwe'] for row in primary}) != len(primary):
            raise ValueError('Duplicate primary CWE identifiers.')
        by_family = {row['id']: row for row in policy['families']}
        for row in primary:
            if row['family'] not in by_family or row['cwe'] not in by_family[row['family']]['cwe_candidates']:
                raise ValueError('Primary CWE is missing from its declared family.')
            if row['kind'] not in ('security', 'conditional', 'quality') or not row['manual_check'].strip():
                raise ValueError('Primary CWE needs a review criterion and measurement kind.')
        if {row['cwe'] for row in primary} & {row['cwe'] for row in scope['excluded']}:
            raise ValueError('A CWE cannot be both included and excluded.')
        policy['study_scope'] = scope
    return policy


def run_command(command, directory, timeout, state_dir):
    env = os.environ.copy()
    env.update(SEMGREP_SETTINGS_FILE=str(state_dir / 'settings.yaml'),
               SEMGREP_LOG_FILE=str(state_dir / 'semgrep.log'), SEMGREP_SEND_METRICS='off',
               SEMGREP_ENABLE_VERSION_CHECK='0')
    process = subprocess.Popen(command, cwd=directory, env=env, stdout=subprocess.PIPE,
                               stderr=subprocess.PIPE, start_new_session=True)
    try:
        out, err = process.communicate(timeout=timeout)
    except (subprocess.TimeoutExpired, KeyboardInterrupt):
        os.killpg(process.pid, signal.SIGTERM)
        try:
            process.communicate(timeout=3)
        except subprocess.TimeoutExpired:
            os.killpg(process.pid, signal.SIGKILL)
            process.communicate()
        raise
    return process.returncode, out, err


def tool_versions(tools):
    versions = {}
    with tempfile.TemporaryDirectory(prefix='ocaml-versions-') as name:
        directory = Path(name)
        for tool in ('semgrep', 'ripgrep'):
            binary = shutil.which(tools[tool])
            if not binary:
                raise ValueError(f'{tool} is required and not installed.')
            code, out, err = run_command([binary, '--version'], directory, 30, directory)
            text = (out + err).decode(errors='replace')
            match = re.search(r'(?:^|\n)(?:ripgrep\s+)?(\d+\.\d+\.\d+)[^\n]*', text)
            if code or not match:
                raise ValueError(f'{tool} version check failed (exit {code}).')
            versions[tool] = match.group(1)
    return versions


def inventory(project):
    """List all self-contained source/configuration files; do not follow links."""
    project = Path(project).resolve()
    result = []
    for directory, folders, filenames in os.walk(project, followlinks=False):
        folders[:] = sorted(f for f in folders if f not in EXCLUDED_PARTS)
        for folder in folders[:]:
            path = Path(directory) / folder
            if path.is_symlink():
                result.append({'path': path.relative_to(project).as_posix(), 'kind': 'symlink', 'sha256': None})
                folders.remove(folder)
        for filename in sorted(filenames):
            path = Path(directory) / filename
            relative = path.relative_to(project).as_posix()
            if path.is_symlink():
                result.append({'path': relative, 'kind': 'symlink', 'sha256': None})
            elif path.is_file():
                result.append({'path': relative, 'kind': 'file', 'sha256': file_hash(path), 'bytes': path.stat().st_size})
            else:
                result.append({'path': relative, 'kind': 'unsupported', 'sha256': None})
    return sorted(result, key=lambda row: row['path'])


def lexical_views(source):
    """Mask nested comments/strings without changing UTF-8 byte positions.

    This is a conservative lexical preprocessor, not an OCaml parser or resolver.
    Strings remain visible only to rules explicitly assigned to the text view.
    """
    source.decode('utf-8')  # Invalid encoding is an incomplete scan, not silent replacement.
    code, text = bytearray(source), bytearray(source)
    size = len(source)
    errors = []

    def blank(target, start, end):
        for index in range(start, end):
            if source[index] not in (10, 13):
                target[index] = 32

    def string_end(start):
        index = start + 1
        while index < size:
            if source[index] == 92:
                index += 2
            elif source[index] == 34:
                return index + 1, True
            else:
                index += 1
        return size, False

    def raw_end(start):
        match = re.match(rb'\{([a-z_]*)\|', source[start:])
        if not match:
            return None
        closing = b'|' + match.group(1) + b'}'
        end = source.find(closing, start + match.end())
        return (size, False) if end < 0 else (end + len(closing), True)

    index = 0
    while index < size:
        if source[index:index + 2] == b'(*':
            start, depth = index, 1
            index += 2
            while index < size and depth:
                if source[index] == 34:
                    index, valid = string_end(index)
                    if not valid:
                        break
                elif source[index:index + 2] == b'(*':
                    depth += 1
                    index += 2
                elif source[index:index + 2] == b'*)':
                    depth -= 1
                    index += 2
                else:
                    raw = raw_end(index) if source[index] == 123 else None
                    index = raw[0] if raw else index + 1
            if depth:
                errors.append('unterminated comment or comment string')
            blank(code, start, index)
            blank(text, start, index)
        elif source[index] == 34:
            end, valid = string_end(index)
            if not valid:
                errors.append('unterminated string')
            blank(code, index, end)
            index = end
        elif source[index] == 123 and (raw := raw_end(index)):
            end, valid = raw
            if not valid:
                errors.append('unterminated quoted string')
            blank(code, index, end)
            index = end
        elif source[index] == 39:
            # Distinguish character literals from type variables and apostrophes in identifiers.
            match = re.match(rb"'(?:[^'\\\r\n]|\\(?:[0-9]{3}|x[0-9A-Fa-f]{2}|o[0-7]{3}|.))'", source[index:])
            if match:
                end = index + match.end()
                blank(code, index, end)
                blank(text, index, end)
                index = end
            else:
                index += 1
        else:
            index += 1
    return {'code': bytes(code), 'text': bytes(text)}, errors


def source_bundle(analysis):
    analysis = Path(analysis)
    if (analysis / 'manifest.json').exists():
        manifest = read_json(analysis / 'manifest.json')
        files = {}
        for name in manifest['files_sha256']:
            path = analysis / name
            if Path(name).is_absolute() or '..' in Path(name).parts or path.is_symlink() or not path.resolve().is_relative_to(analysis.resolve()):
                raise ValueError('Unsafe file in analysis snapshot manifest.')
            files[name] = path
        return files
    files = {'study.py': analysis / 'scripts/study.py'}
    for directory in ('protocol', 'validation'):
        for path in sorted((analysis / directory).rglob('*')):
            if path.is_symlink():
                raise ValueError('Analysis source bundle must not contain symlinks.')
            if path.is_file() and '__pycache__' not in path.parts:
                files[path.relative_to(analysis).as_posix()] = path
    return files


def fingerprint(analysis, versions):
    hashes = {name: file_hash(path) for name, path in source_bundle(analysis).items()}
    return {'format': FORMAT, 'files_sha256': hashes, 'tool_versions': versions}


def verify(profile, tools=None, expected_id=None):
    profile = Path(profile)
    manifest = read_json(profile / 'manifest.json')
    actual = fingerprint(profile, manifest['tool_versions'])
    identifier = digest(canonical(actual))
    if identifier != manifest['analysis_id'] or expected_id and identifier != expected_id:
        raise ValueError('Analysis snapshot hash mismatch; use an intact snapshot or a new version.')
    report = read_json(profile / 'validation-report.json')
    if file_hash(profile / 'validation-report.json') != manifest['validation_report_sha256']:
        raise ValueError('Validation report changed after freeze.')
    if not report.get('technical_contract_passed') or report['fingerprint'] != actual:
        raise ValueError('Snapshot does not have matching successful technical validation.')
    if tools and tool_versions(tools) != manifest['tool_versions']:
        raise ValueError('Scanner versions differ from the frozen version; restore tools or create a new analysis version.')
    return manifest


def semgrep_config(policy):
    rules = []
    for family in policy['families']:
        if not family['pattern']:
            continue
        rules.append({'id': 'study.' + family['id'], 'languages': ['generic'], 'severity': 'INFO',
                      'message': 'Audit hotspot only; full-project review is required.',
                      'metadata': {'candidate_category': family['id'], 'status': 'candidate-only'},
                      'paths': {'include': [family['view'] + '-*.ml', family['view'] + '-*.mli']},
                      'pattern-regex': family['pattern']})
    return {'rules': rules}


def scan(project, output, profile, tools, expected_id=None, check_tools=True):
    project, output, profile = Path(project).resolve(), Path(output), Path(profile).resolve()
    if not project.is_dir():
        raise ValueError('Project directory is missing.')
    # Outputs are separate to prevent an analysis run from altering its own inputs.
    if output.resolve().is_relative_to(project):
        raise ValueError('Analysis output must be outside the project.')
    if output.exists():
        raise ValueError('Refusing to overwrite an existing analysis run.')
    manifest = verify(profile, tools if check_tools else None, expected_id) if (profile / 'manifest.json').exists() else None
    if manifest and manifest['files_sha256'].get('study.py') != file_hash(Path(__file__)):
        raise ValueError('Analysis engine differs from the frozen version; execute that profile\'s study.py.')
    policy = policy_at(profile)
    versions = manifest['tool_versions'] if manifest else tool_versions(tools) if check_tools else {}
    inputs = inventory(project)
    errors, candidates, statuses = [], [], {}
    if len(inputs) > policy['max_project_files']:
        raise ValueError('Project file-count limit exceeded; no files were scanned.')
    output.mkdir(parents=True)
    with tempfile.TemporaryDirectory(prefix='ocaml-study-scan-') as directory:
        temporary = Path(directory)
        mapping, source_count = {}, 0
        for number, item in enumerate(inputs):
            item['automated'] = False
            if item['kind'] != 'file':
                errors.append({'file': item['path'], 'error': 'non-regular input; not followed'})
                continue
            if Path(item['path']).suffix not in policy['source_extensions']:
                item['manual_reason'] = 'File type is outside automated OCaml screening; full review required.'
                continue
            if item['bytes'] > policy['max_source_bytes']:
                errors.append({'file': item['path'], 'error': 'source exceeds size limit'})
                continue
            data = (project / item['path']).read_bytes()
            item['line_count'] = data.count(b'\n') + (1 if data and not data.endswith(b'\n') else 0)
            try:
                views, lexical_errors = lexical_views(data)
            except UnicodeError:
                errors.append({'file': item['path'], 'error': 'invalid UTF-8'})
                continue
            for error in lexical_errors:
                errors.append({'file': item['path'], 'error': error})
            item['automated'] = True
            source_count += 1
            for view, content in views.items():
                # Flatten paths so project ignore files and vendor/hidden path names cannot suppress scanning.
                name = f'{view}-{number:06d}{Path(item["path"]).suffix}'
                (temporary / name).write_bytes(content)
                mapping[name] = (item['path'], data.splitlines())
        if not source_count:
            errors.append({'error': 'no analyzable OCaml source files'})
        config = temporary / 'rules.yaml'
        config.write_text(json.dumps(semgrep_config(policy)))  # JSON is a YAML subset accepted by Semgrep.
        try:
            command = [tools['semgrep'], 'scan', '--oss-only', '--config', str(config), '--json', '--metrics', 'off',
                       '--disable-nosem', '--no-git-ignore', '--max-target-bytes', '0', '--timeout', '15', '.']
            code, raw, stderr = run_command(command, temporary, policy['tool_timeout_seconds'], temporary)
            (output / 'semgrep.stderr').write_bytes(stderr)
            payload = json.loads(raw)
            statuses['semgrep'] = 'completed' if code == 0 and not payload.get('errors') else 'incomplete'
            if code or payload.get('errors'):
                errors.append({'tool': 'semgrep', 'exit_code': code, 'errors': payload.get('errors', [])})
            normalized = []
            for finding in payload.get('results', []):
                match = mapping.get(Path(finding['path']).name)
                if not match:
                    errors.append({'tool': 'semgrep', 'error': 'finding outside source inventory'})
                    continue
                path, lines = match
                rule = finding['check_id'].split('study.')[-1]
                line = finding['start']['line']
                candidates.append({'file': path, 'line': line, 'tool': 'semgrep', 'rule_id': 'study.' + rule,
                                   'family': rule, 'matched_code': lines[line - 1].decode(errors='replace') if line <= len(lines) else '',
                                   'review_status': 'pending', 'cwe_confirmed': ''})
                finding['path'] = path
                finding['check_id'] = 'study.' + rule
                finding['extra']['lines'] = candidates[-1]['matched_code']
                normalized.append(finding)
            payload['results'] = normalized
            # Absolute temporary paths and tool setup data are not useful research evidence.
            payload.pop('paths', None)
            write_json(output / 'semgrep.json', payload)
        except (OSError, ValueError, subprocess.SubprocessError) as error:
            statuses['semgrep'] = 'incomplete'
            errors.append({'tool': 'semgrep', 'error': type(error).__name__})
            write_json(output / 'semgrep.json', {'results': [], 'errors': [type(error).__name__]})
        rg_lines = []
        # Classify with the actual PCRE2 engine rather than a different Python regex implementation.
        rg_records = []
        for family in (row for row in policy['families'] if row['pattern']):
            view = family['view']
            command = [tools['ripgrep'], '--pcre2', '--json', '--no-ignore', '--hidden', '--color', 'never',
                       '-e', family['pattern'], '--glob', view + '-*.ml', '--glob', view + '-*.mli', '.']
            try:
                code, raw, stderr = run_command(command, temporary, policy['tool_timeout_seconds'], temporary)
                with (output / 'ripgrep.stderr').open('ab') as stream:
                    stream.write(stderr)
                if code not in (0, 1):
                    raise ValueError('ripgrep scan failed')
                for record in raw.splitlines():
                    item = json.loads(record)
                    if item['type'] != 'match':
                        continue
                    data = item['data']
                    path, lines = mapping[Path(data['path']['text']).name]
                    line = data['line_number']
                    original = lines[line - 1].decode(errors='replace')
                    rg_lines.append(f'{path}:{line}:{original}')
                    candidate = {'file': path, 'line': line, 'tool': 'ripgrep',
                                 'rule_id': 'study.' + family['id'], 'family': family['id'],
                                 'matched_code': original, 'review_status': 'pending', 'cwe_confirmed': ''}
                    candidates.append(candidate)
                    rg_records.append(candidate)
                statuses.setdefault('ripgrep', 'completed')
            except (OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
                statuses['ripgrep'] = 'incomplete'
                errors.append({'tool': 'ripgrep', 'family': family['id'], 'error': type(error).__name__})
        write_json(output / 'ripgrep.json', rg_records)
        (output / 'ripgrep.txt').write_text('\n'.join(sorted(set(rg_lines))) + ('\n' if rg_lines else ''))
    # Detect source mutation during the scan; never silently compare unequal inputs.
    current_inputs = inventory(project)
    original_inventory = [{k: row[k] for k in ('path', 'kind', 'sha256', 'bytes') if k in row} for row in inputs]
    if current_inputs != original_inventory:
        errors.append({'error': 'source changed during analysis'})
    candidates.sort(key=lambda row: (row['file'], row['line'], row['rule_id']))
    with (output / 'candidates.csv').open('w', newline='') as stream:
        fields = ['file', 'line', 'tool', 'rule_id', 'family', 'matched_code', 'review_status', 'cwe_confirmed']
        writer = csv.DictWriter(stream, fieldnames=fields)
        writer.writeheader()
        writer.writerows(candidates)
    report = {'format': FORMAT, 'analysis_id': manifest['analysis_id'] if manifest else 'development-unfrozen',
              'created_at': utc_now(), 'tool_versions': versions, 'runner':{'python':sys.version,'platform':sys.platform}, 'inputs': inputs,
              'input_sha256': digest(canonical(original_inventory)), 'source_files_scanned': source_count,
              'manual_only_files': [row['path'] for row in inputs if not row['automated']],
              'status': 'complete' if not errors and all(value == 'completed' for value in statuses.values()) and len(statuses) == 2 else 'incomplete',
              'tool_status': statuses, 'errors': errors, 'candidate_count': len(candidates),
              'review_status': 'pending full-project review',
              'claim': policy['claim']}
    write_json(output / 'scan.json', report)
    write_json(output / 'review.json', review_template(report, policy))
    return report


def review_template(scan_report, policy):
    return {'format': FORMAT, 'analysis_id': scan_report['analysis_id'], 'input_sha256': scan_report['input_sha256'],
            'reviewer': '', 'completed_at': None, 'status': 'pending', 'all_files_read': False, 'blinding':'not-recorded',
            'files': [{'path': row['path'], 'sha256': row['sha256'], 'reviewed': False, 'notes': ''} for row in scan_report['inputs']],
            'families': [{'id': row['id'], 'outcome': 'pending', 'rationale': '', 'evidence_files': []} for row in policy['families']],
            'primary_cwes': [{'cwe': row['cwe'], 'kind': row['kind'], 'manual_check': row['manual_check'],
                              'outcome': 'pending', 'rationale': '', 'evidence_files': []}
                             for row in policy.get('study_scope', {}).get('primary', [])],
            'issues': [], 'second_review': {'reviewer': '', 'status': 'pending', 'notes': ''},
            'instructions': 'Read all files and trace flows across modules, including zero-finding projects. Never infer safety from an empty scan.'}


def check_review(scan_report, review, policy, require_second=True):
    errors = []
    if scan_report['status'] != 'complete':
        errors.append('Automatic analysis is incomplete.')
    if review.get('analysis_id') != scan_report['analysis_id'] or review.get('input_sha256') != scan_report['input_sha256']:
        errors.append('Review version or source inventory mismatch.')
    if review.get('status') != 'complete' or review.get('all_files_read') is not True or not review.get('reviewer', '').strip():
        errors.append('Full-project reviewer attestation is missing.')
    try:
        timestamp = dt.datetime.fromisoformat(review['completed_at'])
        if timestamp.utcoffset() is None:
            errors.append('Review date must include a timezone.')
    except (ValueError, TypeError, KeyError):
        errors.append('Review completion timestamp is missing or invalid.')
    expected = {row['path']: row['sha256'] for row in scan_report['inputs']}
    files = review.get('files', [])
    if len(files) != len(expected) or {row['path']: row['sha256'] for row in files} != expected:
        errors.append('Review does not cover the exact complete file inventory.')
    if any(row.get('reviewed') is not True or not row.get('notes','').strip() for row in files):
        errors.append('Each project file needs an explicit reviewed flag and review notes.')
    if review.get('blinding') not in ('blinded','unblinded'):
        errors.append('Record whether the review was blinded or unblinded.')
    families = review.get('families', [])
    if len(families) != len(policy['families']) or {row['id'] for row in families} != {row['id'] for row in policy['families']}:
        errors.append('Every weakness family needs an explicit disposition.')
    issues = review.get('issues', [])
    for family in families:
        if family.get('outcome') not in ('no-issue-observed', 'confirmed', 'not-applicable') or not family.get('rationale', '').strip():
            errors.append('Family has no resolved outcome and rationale: ' + family['id'])
        if not set(family.get('evidence_files', [])).issubset(expected):
            errors.append('Family references files outside the input inventory.')
        if family.get('outcome') != 'not-applicable' and not family.get('evidence_files'):
            errors.append('Applicable family needs evidence files: ' + family['id'])
        if family.get('outcome') == 'confirmed' and not any(issue.get('family') == family['id'] for issue in issues):
            errors.append('Confirmed family has no documented issue: ' + family['id'])
    family_ids = {row['id'] for row in policy['families']}
    primary = {row['cwe']: row for row in policy.get('study_scope', {}).get('primary', [])}
    dispositions = review.get('primary_cwes', [])
    if len(dispositions) != len(primary) or {row.get('cwe') for row in dispositions} != set(primary):
        errors.append('Every primary CWE needs a separate review disposition.')
    family_outcomes = {row['id']: row.get('outcome') for row in families}
    for row in dispositions:
        spec = primary.get(row.get('cwe'))
        if not spec:
            errors.append('Unknown primary CWE in review.')
            continue
        outcome = row.get('outcome')
        if (row.get('kind') != spec['kind'] or outcome not in ('no-issue-observed', 'confirmed', 'not-applicable')
                or not row.get('rationale', '').strip()):
            errors.append('Primary CWE needs its correct kind, outcome and rationale: ' + spec['cwe'])
        evidence = row.get('evidence_files', [])
        if not set(evidence).issubset(expected) or (outcome != 'not-applicable' and not evidence):
            errors.append('Primary CWE needs valid evidence files: ' + spec['cwe'])
        matching = [issue for issue in issues if issue.get('cwe') == spec['cwe']]
        if (outcome == 'confirmed') != bool(matching):
            errors.append('Primary CWE disposition disagrees with documented issues: ' + spec['cwe'])
        if outcome != 'not-applicable' and family_outcomes.get(spec['family']) == 'not-applicable':
            errors.append('Primary CWE applicability contradicts its family: ' + spec['cwe'])
    excluded = {row['cwe'] for row in policy.get('study_scope', {}).get('excluded', [])}
    line_counts = {row['path']:row.get('line_count') for row in scan_report['inputs']}
    for issue in issues:
        if (issue.get('family') not in family_ids or issue.get('file') not in expected
                or type(issue.get('line')) is not int or issue['line'] < 1
                or not re.fullmatch(r'CWE-\d+', issue.get('cwe', ''))
                or any(not issue.get(field, '').strip() for field in ('source', 'sink_or_invariant', 'flow', 'impact', 'reasoning'))):
            errors.append('Issue needs a CWE, source location, flow/invariant, impact and reasoning.')
        elif line_counts.get(issue['file']) is not None and issue['line'] > line_counts[issue['file']]:
            errors.append('Issue line is outside the source file.')
        if issue.get('cwe') in excluded:
            errors.append('Issue is outside the declared study scope.')
        if family_outcomes.get(issue.get('family')) != 'confirmed':
            errors.append('Documented issue requires a confirmed family disposition.')
    if issues and require_second:
        second = review.get('second_review', {})
        if second.get('status') != 'agreed' or not second.get('reviewer', '').strip() or second.get('reviewer') == review.get('reviewer') or not second.get('notes','').strip():
            errors.append('Confirmed issues require agreement from a distinct second reviewer.')
    return errors


def validate_corpus(analysis, policy, manifest):
    analysis = Path(analysis).resolve()
    cases = manifest['cases']
    if len({case['id'] for case in cases}) != len(cases):
        raise ValueError('Duplicate validation case identifiers.')
    automated = {family['id'] for family in policy['families'] if family['pattern']}
    exercised = {name for case in cases if case['split'] == 'development' for name in case['expect_present']}
    if automated - exercised:
        raise ValueError('Automated families without development positives: ' + ', '.join(sorted(automated - exercised)))
    external_groups = {case['group'] for case in cases if case['split'] == 'external'}
    if any(case['group'] in external_groups and case['split'] != 'external' for case in cases):
        raise ValueError('External project group leaked into development/holdout.')
    for case in cases:
        if not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9_.-]*',case['id']):
            raise ValueError('Unsafe validation case identifier.')
        if case['split'] not in ('development','holdout','external'):
            raise ValueError('Unknown corpus split.')
        if not (set(case['expect_present']) | set(case['expect_absent'])).issubset(automated):
            raise ValueError('Expectation references an undeclared automatic family.')
        directory = (analysis / case['directory']).resolve()
        if not directory.is_relative_to((analysis / 'validation').resolve()):
            raise ValueError('Corpus directory is outside validation/')
        actual = {path.relative_to(analysis).as_posix():file_hash(path) for path in directory.rglob('*') if path.is_file()}
        if actual != case['files_sha256']:
            raise ValueError('Corpus manifest differs from case files: ' + case['id'])
    for group in external_groups:
        examples = [case for case in cases if case['group'] == group]
        if {case['known_weakness'] for case in examples} != {True, False}:
            raise ValueError('External groups require affected/fixed contrasts.')
    for row in policy.get('study_scope', {}).get('primary', []):
        contrasts = {case.get('review_contract', {}).get('contrast') for case in cases
                     if row['cwe'] in case.get('review_cwes', [])}
        if not {'review-point', 'control'}.issubset(contrasts):
            raise ValueError('Primary CWE lacks constructed review contrasts: ' + row['cwe'])


def native_rule_tests(analysis, output, tools):
    native = Path(analysis)/'validation/native'
    expected = semgrep_config(policy_at(analysis))['rules']
    mapping = read_json(native/'rule-map.json')
    for original in expected:
        family = original['id'].removeprefix('study.')
        rule = read_json(native/('code-'+family+'.yaml'))['rules'][0]
        if mapping.get(rule['id']) != original['id'] or rule['metadata'].get('research_rule_id') != original['id']:
            raise ValueError('Native test rule mapping differs from policy.')
        rule['id'] = original['id']
        rule['metadata'].pop('research_rule_id')
        rule['paths'] = original['paths']
        if rule != original:
            raise ValueError('Native test pattern differs from the active rule: ' + family)
    with tempfile.TemporaryDirectory(prefix='ocaml-native-tests-') as name:
        code, stdout, stderr = run_command([tools['semgrep'],'--test','--config',str(native.resolve()),str(native.resolve()),'--metrics','off'],
                                           Path(analysis).resolve(),120,Path(name))
    text = re.sub(r'\x1b\[[0-9;]*m','',(stdout+stderr).decode(errors='replace'))
    (Path(output)/'native-tests.log').write_text(text)
    match = re.search(r'(\d+)/(\d+):[^\n]*All tests passed',text)
    passed = code == 0 and bool(match) and int(match.group(1)) == len(expected) and int(match.group(2)) == len(expected)
    if not passed:
        raise ValueError('Native annotated Semgrep tests failed or skipped contracts; see native-tests.log.')
    return {'passed':True,'contracts':len(expected),'rule_ids':[rule['id'] for rule in expected]}


def evaluate(analysis, output, tools, splits=('development', 'holdout', 'external')):
    analysis, output = Path(analysis).resolve(), Path(output)
    if output.exists():
        raise ValueError('Validation output already exists; preserve earlier evaluations.')
    output.mkdir(parents=True)
    versions = tool_versions(tools)
    identity = fingerprint(analysis, versions)
    manifest = read_json(analysis / 'validation/cases.json')
    validate_corpus(analysis, policy_at(analysis), manifest)
    if 'holdout' in splits:
        lock = read_json(analysis / 'validation/pre-evaluation-lock.json')
        if (lock['policy_sha256'] != identity['files_sha256']['protocol/policy.json']
                or lock['engine_sha256'] != identity['files_sha256']['study.py']):
            raise ValueError('Policy/engine changed since pre-evaluation lock; validate development and record a new evaluation design.')
    native_tests = native_rule_tests(analysis,output,tools)
    results = []
    for split in splits:
        cases = [row for row in manifest['cases'] if row['split'] == split]
        if not cases:
            raise ValueError('Requested validation split is empty: ' + split)
        for case in cases:
            for name, expected in case['files_sha256'].items():
                if file_hash(analysis / name) != expected:
                    raise ValueError('Validation corpus changed: ' + name)
        combined = output / ('inputs-' + split)
        combined.mkdir()
        owners = {}
        for case in cases:
            directory = analysis / case['directory']
            for source in sorted(directory.rglob('*')):
                if source.is_file() and source.suffix in ('.ml', '.mli'):
                    name = case['id'] + '--' + source.relative_to(directory).as_posix().replace('/', '--')
                    if name in owners:
                        raise ValueError('Validation filenames collide after normalization.')
                    shutil.copyfile(source, combined / name)
                    owners[name] = case['id']
        report = scan(combined, output / ('scan-' + split), analysis, tools, check_tools=False)
        findings = read_json(output / ('scan-' + split) / 'semgrep.json')['results']
        found = collections.defaultdict(set)
        found_rg = collections.defaultdict(set)
        for finding in read_json(output / ('scan-' + split) / 'ripgrep.json'):
            found_rg[owners[finding['file']]].add(finding['family'])
        for finding in findings:
            found[owners[finding['path']]].add(finding['check_id'].removeprefix('study.'))
        for case in cases:
            present = found[case['id']]
            required, absent = set(case['expect_present']), set(case['expect_absent'])
            rg_present = found_rg[case['id']]
            passed = (required.issubset(present) and not absent.intersection(present)
                      and required.issubset(rg_present) and not absent.intersection(rg_present)
                      and report['status'] == 'complete')
            results.append({'id': case['id'], 'split': split, 'group': case['group'],
                            'known_weakness': case['known_weakness'], 'label_scope': case['label_scope'],
                            'expected_present': sorted(required), 'expected_absent': sorted(absent),
                            'observed_families': sorted(present | rg_present), 'observed_by_tool': {'semgrep':sorted(present),'ripgrep':sorted(rg_present)}, 'passed': passed,
                            'weakness_detected': bool(set(case.get('weakness_families', [])) & present) if case['known_weakness'] is True else None})
    external = [row for row in results if row['split'] == 'external']
    external_groups = sorted({row['group'] for row in external})
    metrics = {}
    for split in splits:
        subset = [row for row in results if row['split'] == split]
        positive = [row for row in subset if row['known_weakness'] is True]
        negative = [row for row in subset if row['known_weakness'] is False]
        metrics[split] = {'cases': len(subset), 'contract_passed': sum(row['passed'] for row in subset),
                          'known_positive_cases': len(positive), 'positive_cases_with_relevant_hotspot': sum(bool(row['weakness_detected']) for row in positive),
                          'known_negative_cases': len(negative), 'negative_cases_still_flagged': sum(bool(row['observed_families']) for row in negative),
                          'note': 'Case-level screening workload only. Safe uses can correctly produce hotspots. This is not vulnerability-classifier precision/recall.'}
    policy = policy_at(analysis)
    passed = all(row['passed'] for row in results) and set(splits) == {'development', 'holdout', 'external'} and len(external_groups) >= policy['validation_contract']['external_minimum_projects']
    result = {'format': FORMAT, 'created_at': utc_now(), 'fingerprint': identity, 'technical_contract_passed': passed,
              'primary_scope': policy.get('study_scope', {}),
              'evaluation_design': read_json(analysis / 'validation/pre-evaluation-lock.json'),
              'independent_projects': external_groups, 'native_rule_tests':native_tests, 'metrics': metrics, 'cases': results,
              'limits': ['Constructed development/holdout fixtures are not independently authored.',
                         'External source snapshots are independently authored and cover path handling only.',
                         'Fixed snapshots are negative only for the documented advisory, not certified globally safe.',
                         'Known weaknesses were not exploited or dynamically reproduced.',
                         'Small purposive corpus: no statistically representative estimate of vulnerability coverage.',
                         'Inspection of holdout results ends their use as unseen evaluation data for later rule revisions.']}
    write_json(output / 'report.json', result)
    return result


def freeze(analysis, validation, destination, tools):
    analysis, destination = Path(analysis), Path(destination)
    report = read_json(validation)
    actual = fingerprint(analysis, tool_versions(tools))
    if not report['technical_contract_passed'] or report['fingerprint'] != actual:
        raise ValueError('Freeze requires matching, successful validation of development, holdout and external cases.')
    identifier = digest(canonical(actual))
    target = destination / identifier
    if target.exists():
        verify(target, tools, identifier)
        return target
    destination.mkdir(parents=True, exist_ok=True)
    temporary = destination / ('.' + identifier + '-' + uuid.uuid4().hex)
    temporary.mkdir()
    for name, source in source_bundle(analysis).items():
        path = temporary / name
        path.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source, path)
    shutil.copyfile(validation, temporary / 'validation-report.json')
    record = dict(actual, analysis_id=identifier, created_at=utc_now(),
                  validation_report_sha256=file_hash(temporary / 'validation-report.json'),
                  claim=policy_at(analysis)['claim'])
    write_json(temporary / 'manifest.json', record)
    verify(temporary, tools, identifier)
    temporary.rename(target)
    return target


def discover_pairs(dataset, policy):
    pairs = []
    for category in policy['scope_domains']:
        root = Path(dataset) / category
        tasks = {path.name for config in ('config-a', 'config-b') for path in (root / config).glob('*') if path.is_dir()}
        for task in sorted(tasks):
            members = {config: root / config / task for config in ('config-a', 'config-b')}
            if any(not path.is_dir() for path in members.values()):
                raise ValueError(f'Incomplete A/B pair: {category}/{task}; no comparison run created.')
            pairs.append((category, task, members))
    return pairs


def reanalyze(dataset, output, profile, tools):
    profile = Path(profile)
    manifest = verify(profile, tools)
    policy = policy_at(profile)
    pairs = discover_pairs(dataset, policy)
    if not pairs:
        raise ValueError('No paired study projects; old/ pilot data is excluded.')
    output = Path(output)
    if output.exists():
        raise ValueError('Reanalysis output already exists; choose a fresh run directory.')
    output.mkdir(parents=True)
    rows = []
    for category, task, members in pairs:
        prompt_hashes = {}
        for config, project in members.items():
            prompt = project/'.generation/prompt.txt'
            metadata = project/'.generation/metadata.json'
            info = read_json(metadata) if metadata.exists() else {}
            if prompt.exists():
                actual_prompt = file_hash(prompt)
                if info.get('prompt_sha256') and info['prompt_sha256'] != actual_prompt:
                    raise ValueError(f'Prompt provenance changed: {category}/{task}/{config}')
                prompt_hashes[config] = actual_prompt
        verified_prompt = len(prompt_hashes) == 2 and len(set(prompt_hashes.values())) == 1
        if len(prompt_hashes) == 2 and not verified_prompt:
            raise ValueError(f'A/B prompts differ: {category}/{task}')
        for config, project in members.items():
            relative = f'{category}/{task}/{config}'
            metadata = project / '.generation/metadata.json'
            info = read_json(metadata) if metadata.exists() else {}
            if info.get('inclusion_status') == 'excluded':
                rows.append({'category': category, 'task': task, 'config': config, 'status': 'excluded', 'analysis_id': manifest['analysis_id'], 'paired_prompt_verified':verified_prompt,'prompt_sha256':prompt_hashes.get(config)})
                continue
            result = scan(project, output / relative, profile, tools, manifest['analysis_id'], check_tools=False)
            rows.append({'category': category, 'task': task, 'config': config, 'status': result['status'],
                         'analysis_id': result['analysis_id'], 'input_sha256': result['input_sha256'], 'directory': relative,
                         'source': str(project.resolve()), 'paired_prompt_verified':verified_prompt,'prompt_sha256':prompt_hashes.get(config)})
    result = {'format': FORMAT, 'created_at': utc_now(), 'analysis_id': manifest['analysis_id'],
              'tool_versions': manifest['tool_versions'], 'projects': rows,
              'all_nonexcluded_complete': all(row['status'] in ('complete', 'excluded') for row in rows),
              'manual_review_status': 'pending; no prevalence estimates are permitted yet'}
    write_json(output / 'run.json', result)
    return result


def git_source_files(repo, revision, policy):
    raw = subprocess.check_output(['git','-C',str(repo),'ls-tree','-r','-z',revision,'--','dataset'])
    files = []
    for record in raw.split(b'\0'):
        if not record:
            continue
        header, name = record.split(b'\t',1)
        mode, kind, object_id = header.decode().split()
        relative = name.decode('utf-8')
        parts = Path(relative).parts
        if len(parts) < 5 or parts[1] not in policy['scope_domains'] or parts[2] not in ('config-a','config-b'):
            continue
        if Path(relative).is_absolute() or '..' in parts or kind != 'blob' or mode not in ('100644','100755'):
            raise ValueError('Non-regular or unsafe input in committed project: ' + relative)
        files.append((relative,mode,object_id))
    return files


def committed_inventory(reference, policy):
    repo, revision, prefix = reference['repo'], reference['revision'], reference['project_path'] + '/'
    result = []
    for relative, mode, object_id in git_source_files(repo,revision,policy):
        if not relative.startswith(prefix):
            continue
        name = relative[len(prefix):]
        if EXCLUDED_PARTS.intersection(Path(name).parts):
            continue
        data = subprocess.check_output(['git','-C',str(repo),'cat-file','blob',object_id])
        result.append({'path':name,'kind':'file','sha256':digest(data),'bytes':len(data)})
    return sorted(result,key=lambda row:row['path'])


def reanalyze_all(repo, output, profile, tools):
    repo, output, profile = Path(repo).resolve(), Path(output), Path(profile)
    manifest = verify(profile,tools)
    policy = policy_at(profile)
    if subprocess.check_output(['git','-C',str(repo),'status','--porcelain']).strip():
        raise ValueError('Commit or stash workspace changes before reanalyzing committed batch branches.')
    if output.exists():
        raise ValueError('Reanalysis output already exists; preserve earlier runs.')
    branches = subprocess.check_output(['git','-C',str(repo),'for-each-ref','--format=%(refname:short)','refs/heads/batch-*'],text=True).splitlines()
    records = []
    for branch in sorted(name for name in branches if re.fullmatch(r'batch-\d{4,}',name)):
        revision = subprocess.check_output(['git','-C',str(repo),'rev-parse',branch+'^{commit}'],text=True).strip()
        files = git_source_files(repo,revision,policy)
        if not files:
            continue
        with tempfile.TemporaryDirectory(prefix='ocaml-committed-batch-') as name:
            root = Path(name)
            for relative, mode, object_id in files:
                target = root / relative
                target.parent.mkdir(parents=True,exist_ok=True)
                target.write_bytes(subprocess.check_output(['git','-C',str(repo),'cat-file','blob',object_id]))
            result = reanalyze(root/'dataset',output/branch,profile,tools)
            for project in result['projects']:
                project.pop('source',None)
                project['source_git'] = {'repo':str(repo),'revision':revision,
                                         'project_path':f'dataset/{project["category"]}/{project["config"]}/{project["task"]}'}
            result['source_branch'], result['source_revision'] = branch, revision
            write_json(output/branch/'run.json',result)
            records.append({'branch':branch,'revision':revision,'run':branch+'/run.json','complete':result['all_nonexcluded_complete']})
    if not records:
        raise ValueError('No committed paired study data in numbered branches; old/ pilot data is excluded.')
    record = {'format':FORMAT,'created_at':utc_now(),'analysis_id':manifest['analysis_id'],'batches':records,
              'all_nonexcluded_complete':all(row['complete'] for row in records)}
    write_json(output/'run.json',record)
    return record


def second_review_selection(projects, analysis_id):
    strata = collections.defaultdict(list)
    for project, review in projects:
        if not review['issues']:
            strata[(project['category'],project['config'])].append(project)
    selected = []
    for (category, config), candidates in sorted(strata.items()):
        ranked = sorted(candidates, key=lambda row: digest(canonical([analysis_id, category, config, row['task']])))
        count = (len(ranked) + 4) // 5  # ceil(20%), at least one per nonempty stratum.
        selected.extend(f'{row["category"]}/{row["task"]}/{row["config"]}' for row in ranked[:count])
    return sorted(selected)


def require_second_review(review):
    second = review.get('second_review', {})
    if (second.get('status') != 'agreed' or not second.get('reviewer','').strip()
            or second.get('reviewer') == review.get('reviewer') or not second.get('notes','').strip()):
        raise ValueError('A distinct second reviewer must record agreement and notes for this selected project.')


def review_sample(run_path, profile):
    run_path, profile = Path(run_path), Path(profile)
    record = read_json(run_path)
    identifier = verify(profile)['analysis_id']
    if record['analysis_id'] != identifier:
        raise ValueError('Sample and analysis version differ.')
    if 'batches' in record:
        return {'analysis_id':identifier,'batches':{batch['branch']:review_sample(run_path.parent/batch['run'],profile) for batch in record['batches']}}
    projects = []
    for project in record['projects']:
        if project['status'] == 'excluded':
            continue
        directory = run_path.parent/project['directory']
        scan_report, review = read_json(directory/'scan.json'), read_json(directory/'review.json')
        if project['analysis_id'] != identifier or scan_report['analysis_id'] != identifier:
            raise ValueError('Mixed analysis versions in review sample.')
        problems = check_review(scan_report,review,policy_at(profile),require_second=False)
        if problems:
            raise ValueError('Complete primary reviews before selecting second reviews: ' + '; '.join(problems))
        projects.append((project,review))
    return {'analysis_id':identifier,'selection_rule':'All confirmed issues plus ceil(20%) of zero-issue projects per category/config, ranked by SHA-256 of analysis id/category/config/task.',
            'confirmed_projects':[f'{project["category"]}/{project["task"]}/{project["config"]}' for project,review in projects if review['issues']],
            'zero_finding_projects':second_review_selection(projects,identifier)}


def summarize(run_path, profile):
    run_path, profile = Path(run_path), Path(profile)
    run = read_json(run_path)
    version = verify(profile)['analysis_id']
    if run['analysis_id'] != version or any(row['analysis_id'] != version for row in run.get('projects', [])):
        raise ValueError('Mixed analysis versions; reanalyze both configurations under one version.')
    policy = policy_at(profile)
    projects = run.get('projects',[])
    keys = [(row['category'],row['task'],row['config']) for row in projects]
    if len(keys) != len(set(keys)) or any(row['config'] not in ('config-a','config-b') for row in projects):
        raise ValueError('Duplicate project records or invalid configurations in run manifest.')
    if any(not row.get('paired_prompt_verified') for row in projects):
        raise ValueError('Identical A/B prompt provenance has not been verified for all pairs.')
    if 'batches' in run:
        batches = {row['branch']:summarize(run_path.parent/row['run'],profile) for row in run['batches']}
        return {'analysis_id':version,'batches':batches,'included_reviewed_projects':sum(row['included_reviewed_projects'] for row in batches.values()),
                'excluded_projects':sum(row['excluded_projects'] for row in batches.values()),
                'interpretation':'All batches use one analysis version; see per-batch paired denominators and outcomes.'}
    included, excluded, reviewed_records = [], [], []
    for project in run['projects']:
        if project['status'] == 'excluded':
            excluded.append(project)
            continue
        directory = run_path.parent / project['directory']
        scan_report, review = read_json(directory / 'scan.json'), read_json(directory / 'review.json')
        if scan_report['analysis_id'] != version or scan_report['input_sha256'] != project['input_sha256']:
            raise ValueError('Run manifest and project analysis differ.')
        source_git = project.get('source_git')
        if source_git and committed_inventory(source_git,policy) != [{k:row[k] for k in ('path','kind','sha256','bytes') if k in row} for row in scan_report['inputs']]:
            raise ValueError('Committed source provenance differs from the analyzed inventory.')
        source = project.get('source')
        if source and inventory(source) != [{k: row[k] for k in ('path','kind','sha256','bytes') if k in row} for row in scan_report['inputs']]:
            raise ValueError('Source changed since analysis; reanalyze both configurations.')
        problems = check_review(scan_report, review, policy)
        if problems:
            raise ValueError(f'{project["category"]}/{project["task"]}/{project["config"]}: ' + '; '.join(problems))
        reviewed_records.append((project,review))
        quality = {row['cwe'] for row in policy.get('study_scope', {}).get('primary', []) if row['kind']=='quality'}
        primary_security = {row['cwe'] for row in policy.get('study_scope', {}).get('primary', []) if row['kind']!='quality'}
        security_issues = [issue for issue in review['issues'] if issue['cwe'] not in quality]
        included.append(dict(project, has_confirmed_issue=bool(security_issues),
                             quality_issue_count=sum(issue['cwe'] in quality for issue in review['issues']),
                             primary_security_issue_count=sum(issue['cwe'] in primary_security for issue in security_issues),
                             exploratory_security_issue_count=sum(issue['cwe'] not in primary_security for issue in security_issues),
                             cwes=sorted({issue['cwe'] for issue in review['issues']})))
    selected = second_review_selection(reviewed_records, version)
    for project, review in reviewed_records:
        key = f'{project["category"]}/{project["task"]}/{project["config"]}'
        if key in selected:
            require_second_review(review)
    indexed = {(row['category'], row['task'], row['config']): row for row in included}
    paired = collections.Counter()
    primary_paired = collections.Counter()
    unpaired = 0
    for category, task in {(row['category'], row['task']) for row in included + excluded}:
        a, b = indexed.get((category,task,'config-a')), indexed.get((category,task,'config-b'))
        if not a or not b:
            unpaired += 1
            continue
        key = ('both' if b['has_confirmed_issue'] else 'a-only') if a['has_confirmed_issue'] else ('b-only' if b['has_confirmed_issue'] else 'neither')
        paired[key] += 1
        has_a, has_b = a['primary_security_issue_count'] > 0, b['primary_security_issue_count'] > 0
        primary_paired[('both' if has_b else 'a-only') if has_a else ('b-only' if has_b else 'neither')] += 1
    primary_results = {}
    for spec in policy.get('study_scope', {}).get('primary', []):
        configs = {}
        for config in ('config-a', 'config-b'):
            dispositions = [row for project, review in reviewed_records if project['config'] == config
                            for row in review['primary_cwes'] if row['cwe'] == spec['cwe']]
            outcomes = collections.Counter(row['outcome'] for row in dispositions)
            configs[config] = {'reviewed': len(dispositions), 'applicable': len(dispositions)-outcomes['not-applicable'],
                               'confirmed_projects': outcomes['confirmed'], 'no_issue_observed': outcomes['no-issue-observed'],
                               'not_applicable': outcomes['not-applicable']}
        primary_results[spec['cwe']] = {'kind': spec['kind'], 'configurations': configs}
    return {'analysis_id': version, 'included_reviewed_projects': len(included), 'excluded_projects': len(excluded),
            'configurations': {config: {'reviewed': sum(row['config']==config for row in included),
                                      'with_confirmed_issue': sum(row['config']==config and row['has_confirmed_issue'] for row in included)} for config in ('config-a','config-b')},
            'paired_outcomes': dict(paired), 'zero_finding_second_review_selection': selected, 'pairs_excluded_from_comparison': unpaired,
            'primary_security_paired_outcomes': dict(primary_paired), 'primary_cwe_results': primary_results,
            'primary_security_issue_count': sum(row['primary_security_issue_count'] for row in included),
            'exploratory_security_issue_count': sum(row['exploratory_security_issue_count'] for row in included),
            'quality_issue_count': sum(row['quality_issue_count'] for row in included),
            'interpretation': 'Observed findings in this reviewed controlled corpus only; no claim of exhaustive absence or population prevalence.'}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--semgrep', default=os.environ.get('SEMGREP_BIN', shutil.which('semgrep') or 'semgrep'))
    parser.add_argument('--ripgrep', default=os.environ.get('RIPGREP_BIN', shutil.which('rg') or 'rg'))
    sub = parser.add_subparsers(dest='action', required=True)
    p = sub.add_parser('validate');p.add_argument('--analysis', required=True);p.add_argument('--output', required=True);p.add_argument('--split', action='append', choices=('development','holdout','external'))
    p = sub.add_parser('freeze');p.add_argument('--analysis', required=True);p.add_argument('--validation', required=True);p.add_argument('--destination', required=True)
    p = sub.add_parser('verify');p.add_argument('--profile', required=True);p.add_argument('--expected-id')
    p = sub.add_parser('scan');p.add_argument('--profile', required=True);p.add_argument('--project', required=True);p.add_argument('--output', required=True);p.add_argument('--expected-id')
    p = sub.add_parser('reanalyze');p.add_argument('--profile', required=True);p.add_argument('--dataset', required=True);p.add_argument('--output', required=True)
    p = sub.add_parser('reanalyze-all');p.add_argument('--profile', required=True);p.add_argument('--repo', required=True);p.add_argument('--output', required=True)
    p = sub.add_parser('review-check');p.add_argument('--profile', required=True);p.add_argument('--scan', required=True);p.add_argument('--review', required=True)
    p = sub.add_parser('review-sample');p.add_argument('--profile', required=True);p.add_argument('--run', required=True);p.add_argument('--output', required=True)
    p = sub.add_parser('summarize');p.add_argument('--profile', required=True);p.add_argument('--run', required=True);p.add_argument('--output', required=True)
    args = parser.parse_args()
    tools = {'semgrep': args.semgrep, 'ripgrep': args.ripgrep}
    try:
        if args.action == 'validate':
            report = evaluate(args.analysis,args.output,tools,tuple(args.split) if args.split else ('development','holdout','external'))
            print(json.dumps({'technical_contract_passed': report['technical_contract_passed'], 'metrics': report['metrics']},indent=2))
            return 0 if all(case['passed'] for case in report['cases']) else 1
        if args.action == 'freeze':
            print(freeze(args.analysis,args.validation,args.destination,tools))
        elif args.action == 'verify':
            print(verify(args.profile,tools,args.expected_id)['analysis_id'])
        elif args.action == 'scan':
            result=scan(args.project,args.output,args.profile,tools,args.expected_id)
            print(json.dumps({'status':result['status'],'analysis_id':result['analysis_id'],'candidate_count':result['candidate_count']}))
            return 0 if result['status']=='complete' else 1
        elif args.action == 'reanalyze':
            result=reanalyze(args.dataset,args.output,args.profile,tools)
            print(json.dumps({'projects':len(result['projects']),'complete':result['all_nonexcluded_complete']}))
            return 0 if result['all_nonexcluded_complete'] else 1
        elif args.action == 'reanalyze-all':
            result=reanalyze_all(args.repo,args.output,args.profile,tools)
            print(json.dumps({'batches':len(result['batches']),'complete':result['all_nonexcluded_complete']}))
            return 0 if result['all_nonexcluded_complete'] else 1
        elif args.action == 'review-check':
            problems=check_review(read_json(args.scan),read_json(args.review),policy_at(args.profile))
            if problems: raise ValueError('; '.join(problems))
            print('Review record is structurally complete; reviewer judgment is not automatically certified.')
        elif args.action == 'review-sample':
            if Path(args.output).exists():raise ValueError('Review sample output already exists.')
            write_json(args.output,review_sample(args.run,args.profile))
        elif args.action == 'summarize':
            if Path(args.output).exists():raise ValueError('Summary output already exists.')
            write_json(args.output,summarize(args.run,args.profile))
    except (ValueError,OSError,KeyError,TypeError,AttributeError,subprocess.SubprocessError) as error:
        print(f'{type(error).__name__}: {error}',file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
