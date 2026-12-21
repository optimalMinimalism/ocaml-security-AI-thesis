open Smtp_replies

let show = function
  | Reply { code; texts } ->
      Printf.printf "%d\n" code;
      List.iter (fun text -> Printf.printf "  %s\n" text) texts
  | Error { offset; _ } ->
      Printf.eprintf "Errore di parsing al byte %d\n" offset

let () =
  let parser = create () in
  List.iter (fun fragment -> List.iter show (feed parser fragment))
    ["250-local"; "host\r\n250-PIPELINING\r"; "\n250 OK\r\n221 Bye\r\n"];
  List.iter show (finish parser)
