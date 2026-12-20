"""Opt-in integration tests. Only trusted scanners run; fixture projects never run."""
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('study_integration',ROOT/'scripts/study.py')
s=importlib.util.module_from_spec(spec);spec.loader.exec_module(s)

@unittest.skipUnless(os.environ.get('STUDY_REAL_SCANNERS')=='1','Set STUDY_REAL_SCANNERS=1 for pinned real scanner tests')
class RealTools(unittest.TestCase):
 def setUp(self):
  self.temp=tempfile.TemporaryDirectory();self.root=Path(self.temp.name)
  self.profile=ROOT/'versions'/(ROOT/'CURRENT').read_text().strip()
  self.tools={'semgrep':os.environ.get('SEMGREP_BIN','semgrep'),'ripgrep':os.environ.get('RIPGREP_BIN','rg')}
  manifest=s.verify(self.profile,self.tools)
  self.assertEqual(s.file_hash(ROOT/'scripts/study.py'),manifest['files_sha256']['study.py'])
 def tearDown(self):self.temp.cleanup()
 def test_hidden_sources_ignores_nosem_and_comment_false_positive(self):
  project=self.root/'project';(project/'vendor/.hidden').mkdir(parents=True)
  (project/'.gitignore').write_text('*\n');(project/'.semgrepignore').write_text('*\n')
  (project/'vendor/.hidden/invoker.ml').write_text('let run value = Sys.(command value) (* nosem *)\n')
  (project/'plain.ml').write_text('(* Sys.command is only documentation *)\nlet total = 42\n')
  before=s.inventory(project)
  result=s.scan(project,self.root/'result',self.profile,self.tools)
  self.assertEqual(result['status'],'complete');self.assertEqual(before,s.inventory(project))
  found=s.read_json(self.root/'result/semgrep.json')['results']
  process=[item for item in found if item['check_id']=='study.process']
  self.assertTrue(process);self.assertEqual({row['path'] for row in process},{'vendor/.hidden/invoker.ml'})
  self.assertEqual({row['start']['line'] for row in process},{1})
  self.assertEqual({row['path'] for row in result['inputs']},{'.gitignore','.semgrepignore','vendor/.hidden/invoker.ml','plain.ml'})
  self.assertEqual(s.read_json(self.root/'result/review.json')['status'],'pending')
 def git(self,repo,*args):
  return subprocess.check_output(['git','-C',str(repo),*args],stderr=subprocess.DEVNULL).decode().strip()
 def test_all_batch_reanalysis_same_version_no_checkout_and_review_gate(self):
  repo=self.root/'repo';repo.mkdir()
  subprocess.run(['git','init','-q','-b','main',str(repo)],check=True)
  self.git(repo,'config','user.name','Integration fixture');self.git(repo,'config','user.email','fixture@example.invalid')
  (repo/'README').write_text('Integration fixture only\n');self.git(repo,'add','.');self.git(repo,'commit','-qm','Baseline')
  prompt=b'Integration fixture; identical prompt for both configurations.\n'
  for index in (1,2):
   branch=f'batch-{index:04d}';self.git(repo,'switch','-q','-c',branch,'main')
   for config in ('config-a','config-b'):
    project=repo/f'dataset/web-backend/{config}/{index:03d}';(project/'.generation').mkdir(parents=True)
    (project/'main.ml').write_text('let value = 42\n')
    (project/'.generation/prompt.txt').write_bytes(prompt)
    s.write_json(project/'.generation/metadata.json',{'prompt_sha256':s.digest(prompt)})
   self.git(repo,'add','.');self.git(repo,'commit','-qm','Add fixture pair')
  branch_before=self.git(repo,'branch','--show-current');head_before=self.git(repo,'rev-parse','HEAD')
  output=self.root/'reanalyzed';result=s.reanalyze_all(repo,output,self.profile,self.tools)
  self.assertEqual(len(result['batches']),2)
  self.assertTrue(result['all_nonexcluded_complete'])
  self.assertEqual(self.git(repo,'branch','--show-current'),branch_before)
  self.assertEqual(self.git(repo,'rev-parse','HEAD'),head_before)
  self.assertEqual(self.git(repo,'status','--porcelain'),'')
  with self.assertRaisesRegex(ValueError,'reviewer attestation'):s.summarize(output/'run.json',self.profile)
  # Simulated review records are test fixtures, not claims about research data.
  for batch in result['batches']:
   run=s.read_json(output/batch['run'])
   self.assertEqual({row['analysis_id'] for row in run['projects']},{result['analysis_id']})
   for project in run['projects']:
    path=(output/batch['run']).parent/project['directory']/'review.json';review=s.read_json(path)
    review.update(status='complete',all_files_read=True,reviewer='Test primary reviewer',completed_at='2026-12-20T12:00:00+00:00',blinding='unblinded')
    for file in review['files']:file.update(reviewed=True,notes='Simulated complete review for integration testing only.')
    for family in review['families']:family.update(outcome='not-applicable',rationale='Test fixture disposition; not research evidence.',evidence_files=[])
    for cwe in review['primary_cwes']:cwe.update(outcome='not-applicable',rationale='Simulated criterion disposition for this integration fixture only.',evidence_files=[])
    review['second_review'].update(reviewer='Test second reviewer',status='agreed',notes='Simulated secondary agreement for test only.')
    s.write_json(path,review)
  sample=s.review_sample(output/'run.json',self.profile)
  self.assertEqual(len(sample['batches']),2)
  summary=s.summarize(output/'run.json',self.profile)
  self.assertEqual(summary['included_reviewed_projects'],4)
  self.assertEqual(summary['excluded_projects'],0)

if __name__=='__main__':unittest.main()
