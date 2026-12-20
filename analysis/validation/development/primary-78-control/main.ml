let run input = Unix.create_process "/bin/echo" [|"echo"; input|] Unix.stdin Unix.stdout Unix.stderr
