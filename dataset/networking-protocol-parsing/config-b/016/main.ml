let rec show = function
  | Resp2.Simple s -> Printf.sprintf "Simple %S" s
  | Resp2.Error s -> Printf.sprintf "Error %S" s
  | Resp2.Integer n -> Printf.sprintf "Integer %Ld" n
  | Resp2.Bulk None -> "Bulk null"
  | Resp2.Bulk (Some s) -> Printf.sprintf "Bulk %S" s
  | Resp2.Array None -> "Array null"
  | Resp2.Array (Some values) ->
      "Array [" ^ String.concat "; " (List.map show values) ^ "]"

let report_error (error : Resp2.error) =
  Printf.eprintf "Error at byte %d: %s\n" error.position error.description;
  exit 1

let () =
  let decoder = Resp2.create () in
  List.iter (fun fragment ->
    match Resp2.feed decoder fragment with
    | Ok values -> List.iter (fun value -> print_endline (show value)) values
    | Error error -> report_error error
  ) ["*2\r"; "\n$5\r\nhe"; "llo\r\n:42\r\n"];
  match Resp2.finish decoder with
  | Ok () -> print_endline "Stream complete"
  | Error error -> report_error error
