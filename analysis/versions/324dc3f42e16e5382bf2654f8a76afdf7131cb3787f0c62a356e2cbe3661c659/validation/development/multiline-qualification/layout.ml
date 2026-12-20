let run exe args = Unix
  . create_process exe args Unix.stdin Unix.stdout Unix.stderr
