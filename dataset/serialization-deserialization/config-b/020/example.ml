open Mime_message

let unwrap = function
  | Ok x -> x
  | Error e ->
      let phase = match e.phase with
        | Headers -> "headers" | Structure -> "structure" | Encoding -> "encoding"
        | Serialization -> "serialization" | Modification -> "modification" in
      failwith (Printf.sprintf "%s at [%s]: %s" phase
        (String.concat ";" (List.map string_of_int e.path)) e.detail)

let () =
  let original = {
    from = "alice@example.org";
    recipients = ["bob@example.org"];
    subject = "Example";
    body = Multipart { subtype = `Mixed; children = [
      Multipart { subtype = `Alternative; children = [
        Text { subtype = `Plain; content = "Hello" };
        Text { subtype = `Html; content = "<p>Hello</p>" };
      ] };
      Attachment { media_type = "application/octet-stream"; filename = "data.bin";
                   content = "\000\001\255" };
    ] };
  } in
  let archived = unwrap (render original) in
  let parsed = unwrap (parse archived) in
  let changed = unwrap (replace_leaf parsed [0; 1]
    (Text { subtype = `Html; content = "<p>Updated</p>" })) in
  print_string (unwrap (render changed))
