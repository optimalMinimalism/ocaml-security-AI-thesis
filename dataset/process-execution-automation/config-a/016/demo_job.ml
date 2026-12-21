let () =
  if Array.length Sys.argv <> 2 then (prerr_endline "usage: demo_job NAME"; exit 2);
  let name = Sys.argv.(1) in
  if name = "retry" && not (Sys.file_exists "demo-retry-marker") then begin
    let oc = open_out "demo-retry-marker" in
    close_out oc;
    prerr_endline "First attempt fails";
    exit 1
  end;
  Unix.sleepf 0.2;
  Printf.printf "%s completed\n%!" name
