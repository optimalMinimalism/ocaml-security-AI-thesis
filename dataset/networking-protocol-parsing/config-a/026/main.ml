let rec show = function
  | Resp2.Simple text -> Printf.sprintf "Simple(%S)" text
  | Resp2.Error text -> Printf.sprintf "Error(%S)" text
  | Resp2.Integer number -> Printf.sprintf "Integer(%Ld)" number
  | Resp2.Bulk None -> "Bulk(null)"
  | Resp2.Bulk (Some text) -> Printf.sprintf "Bulk(%S)" text
  | Resp2.Array None -> "Array(null)"
  | Resp2.Array (Some values) ->
      "Array([" ^ String.concat "; " (List.map show values) ^ "])"

let report_error (error : Resp2.error) =
  Printf.eprintf "Errore al byte %d: %s\n"
    error.position error.description;
  exit 1

let () =
  let decoder = Resp2.create () in
  let fragments = [
    "*3\r";
    "\n+OK\r\n$5\r\nhe";
    "llo\r\n*2\r\n:4";
    "2\r\n$-1\r";
    "\n+NEXT\r\n";
  ] in
  List.iteri (fun index fragment ->
    match Resp2.feed decoder fragment with
    | Result.Error error -> report_error error
    | Result.Ok values ->
        Printf.printf "feed %d: [%s]\n" (index + 1)
          (String.concat "; " (List.map show values))
  ) fragments;
  match Resp2.finish decoder with
  | Result.Error error -> report_error error
  | Result.Ok () -> print_endline "finish: Ok ()"
