open Mime_message

let unwrap = function
  | Ok x -> x
  | Error e ->
      let path = String.concat "." (List.map string_of_int e.path) in
      failwith (Printf.sprintf "%s at [%s]: %s" e.phase path e.detail)

let () =
  let message = {
    from = "alice@example.org";
    recipients = ["bob@example.org"];
    subject = "Example";
    body = Mixed [
      Alternative [Text_plain "Hello"; Text_html "<p>Hello</p>"];
      Attachment {content_type = "application/octet-stream"; filename = "data.bin"; data = "\000\001\255"}
    ]
  } in
  let archived = unwrap (render message) in
  let parsed = unwrap (parse archived) in
  let updated = unwrap (replace_leaf parsed [0; 1] (Text_html "<p>Updated</p>")) in
  print_string (unwrap (render updated))
