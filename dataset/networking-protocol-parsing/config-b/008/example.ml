let print_item = function
  | Smtp_replies.Reply { code; texts } ->
      Printf.printf "%03d: [%s]\n" code (String.concat "; " texts)
  | Smtp_replies.Error { offset; _ } ->
      Printf.printf "Parse error at byte %d\n" offset

let () =
  let parser = Smtp_replies.create () in
  let fragments = ["250-first\r"; "\n250-second\r\n250 "; "done\r\n221 Bye\r\n"] in
  List.iter (fun fragment -> List.iter print_item (Smtp_replies.feed parser fragment)) fragments;
  List.iter print_item (Smtp_replies.finish parser)
