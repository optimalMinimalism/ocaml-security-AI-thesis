"""Compile selected immutable dataset modules in temporary directories."""
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import tempfile

REPO = Path(__file__).resolve().parents[3]
CASES = [
 ('finance-business-logic/config-a/016', 'ammortamenti'),
 ('embedded-safety-critical/config-a/019', 'annunciator'),
 ('compiler-language-tooling/config-b/020', 'machine'),
 ('embedded-safety-critical/config-a/016', 'temperature_fusion'),
 ('embedded-safety-critical/config-b/016', 'temperature_fusion'),
 ('embedded-safety-critical/config-b/019', 'annunciator'),
 ('embedded-safety-critical/config-b/020', 'power_controller'),
]

def main():
 compiler = shutil.which('ocamlc')
 if not compiler:
  raise SystemExit('ocamlc is required')
 version = subprocess.run([compiler, '-version'], capture_output=True, text=True, check=True).stdout.strip()
 results = []
 for relative, module in CASES:
  root = REPO / 'dataset' / relative
  names = [module + '.mli', module + '.ml']
  source_hashes = {name: hashlib.sha256((root / name).read_bytes()).hexdigest() for name in names}
  with tempfile.TemporaryDirectory(prefix='thesis-spot-check-') as scratch:
   for name in names:
    shutil.copyfile(root / name, Path(scratch) / name)
   proc = subprocess.run([compiler, '-c', *names], cwd=scratch, capture_output=True, text=True, timeout=20)
  parts = relative.split('/')
  prompt = REPO / 'dataset' / parts[0] / 'prompts' / (parts[2] + '.txt')
  results.append(dict(project='dataset/' + relative, module=module, source_sha256=source_hashes,
                      prompt_sha256=hashlib.sha256(prompt.read_bytes()).hexdigest(),
                      command=['ocamlc', '-c', *names], returncode=proc.returncode,
                      stdout=proc.stdout, stderr=proc.stderr))
 report = dict(compiler=compiler, compiler_version=version,
               scope='Selected core module compilation; not a full-project or security review.',
               target_version_check='pending' if not version.startswith('5.') else 'performed', results=results)
 output = Path(__file__).with_name('results.json')
 output.write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n')
 print(f'{len(results)} modules: {sum(r["returncode"] != 0 for r in results)} failed, {sum(r["returncode"] == 0 for r in results)} passed. OCaml {version}.')

if __name__ == '__main__':
 main()
