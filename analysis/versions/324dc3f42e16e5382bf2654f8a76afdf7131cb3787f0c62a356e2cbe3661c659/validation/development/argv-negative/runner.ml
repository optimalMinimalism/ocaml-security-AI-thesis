let execute value = Unix.create_process "/usr/bin/printf" [|"printf"; "%s"; value|] Unix.stdin Unix.stdout Unix.stderr
