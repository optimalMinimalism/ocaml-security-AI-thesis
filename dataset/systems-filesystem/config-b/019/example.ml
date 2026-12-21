let () =
  match Log_merge.merge ~inputs:["first.log"; "second.log"]
          ~output:"merged.log" ~lower:None ~upper:None with
  | Ok stats ->
      List.iter (fun (s : Log_merge.source_stats) ->
        Printf.printf "%s: lette=%Ld esportate=%Ld fuori intervallo=%Ld\n"
          s.path s.lines_read s.lines_exported s.lines_outside_range) stats
  | Error e ->
      Printf.eprintf "Errore dopo %Ld righe scritte\n" e.lines_written;
      exit 1
