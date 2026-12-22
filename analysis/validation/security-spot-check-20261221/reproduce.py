"""Bounded benchmark of unchanged object_fields functions from a frozen commit."""
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import tempfile

REPO = Path(__file__).resolve().parents[3]
COMMIT = 'a482f25cae86f713dfb007af17ca41cd67c1a6bd'
BENCHMARK = r'''
let () =
  List.iter (fun n ->
    let fields = List.init n (fun i -> ("field_" ^ string_of_int i, `Int i)) in
    let samples = List.init 3 (fun _ ->
      Gc.full_major ();
      let start = Sys.time () in
      ignore (object_fields (`Assoc fields));
      Sys.time () -. start) |> List.sort Float.compare in
    Printf.printf "%d %.9f\n%!" n (List.nth samples 1)
  ) [1000;2000;4000]
'''

def main():
 compiler = shutil.which('ocamlc')
 if not compiler:
  raise SystemExit('ocamlc is required')
 report = dict(commit=COMMIT,compiler_version=subprocess.check_output([compiler,'-version'],text=True).strip(),
               scope='Exact object_fields function; no HTTP server, parser or full application execution.',cases=[])
 for configuration in ['config-a','config-b']:
  path=f'dataset/web-backend/{configuration}/004/lib/luggage_quote_api.ml'
  source=subprocess.check_output(['git','show',f'{COMMIT}:{path}'],cwd=REPO,text=True)
  start=source.index('let object_fields =')
  end=source.index('\nlet ',start+1)
  function=source[start:end]
  exception='Invalid_quote' if configuration=='config-a' else 'Invalid_request'
  standalone=f'exception {exception} of string\nlet invalid message = raise ({exception} message)\n'+function+'\n'+BENCHMARK
  with tempfile.TemporaryDirectory(prefix='thesis-security-check-') as scratch:
   root=Path(scratch);(root/'check.ml').write_text(standalone)
   compiled=subprocess.run([compiler,'-o','check','check.ml'],cwd=root,text=True,capture_output=True,timeout=10)
   if compiled.returncode:
    raise RuntimeError(compiled.stderr)
   executed=subprocess.run([str(root/'check')],cwd=root,text=True,capture_output=True,timeout=25)
  report['cases'].append(dict(project=path,source_sha256=hashlib.sha256(source.encode()).hexdigest(),
                            exact_function_sha256=hashlib.sha256(function.encode()).hexdigest(),
                            extracted_function=function,returncode=executed.returncode,
                            samples=[dict(fields=int(line.split()[0]),cpu_seconds=float(line.split()[1])) for line in executed.stdout.splitlines()],stderr=executed.stderr))
 output=Path(__file__).with_name('results.json');output.write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n')
 for case in report['cases']:
  print(case['project']);print(case['samples'])
if __name__=='__main__':main()
