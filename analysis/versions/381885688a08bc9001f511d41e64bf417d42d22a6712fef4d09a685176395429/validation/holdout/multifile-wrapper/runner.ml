module Child = Unix
let start value = Child.create_process "/usr/bin/printf" [|"printf"; "%s"; value|] Child.stdin Child.stdout Child.stderr
