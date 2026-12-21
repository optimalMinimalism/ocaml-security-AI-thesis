let () =
  match Log_merge.merge ~inputs:["a.log"; "b.log"] ~output:"merged.log" ~lower:None ~upper:None with
  | Ok stats -> List.iter (fun (s : Log_merge.source_stats) ->
      Printf.printf "%s: read=%Ld exported=%Ld outside=%Ld\n"
        s.path s.lines_read s.lines_exported s.lines_out_of_range) stats
  | Error e ->
      Printf.eprintf "Merge failed after %Ld written lines\n" e.lines_written;
      exit 1
