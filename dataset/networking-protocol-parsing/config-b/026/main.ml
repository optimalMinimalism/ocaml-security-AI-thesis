let rec show = function
  | Resp2.Simple s -> Printf.sprintf "Simple(%S)" s
  | Resp2.Error s -> Printf.sprintf "Error(%S)" s
  | Resp2.Integer n -> Printf.sprintf "Integer(%Ld)" n
  | Resp2.Bulk None -> "Bulk(null)"
  | Resp2.Bulk (Some s) -> Printf.sprintf "Bulk(%S)" s
  | Resp2.Array None -> "Array(null)"
  | Resp2.Array (Some values) ->
      "Array([" ^ String.concat "; " (List.map show values) ^ "])"

let abort (error : Resp2.error) =
  Printf.eprintf "Errore al byte %d: %s\n" error.position error.description;
  exit 1

let () =
  let decoder = Resp2.create () in
  let fragments = [
    "*3\r";
    "\n$3\r\nf";
    "oo\r\n*2\r\n:42\r";
    "\n$-1\r\n$0\r\n\r";
    "\n+OK\r\n";
  ] in
  List.iteri (fun i fragment ->
    match Resp2.feed decoder fragment with
    | Result.Error error -> abort error
    | Result.Ok values ->
        Printf.printf "feed %d: [%s]\n" (i + 1)
          (String.concat "; " (List.map show values))
  ) fragments;
  match Resp2.finish decoder with
  | Result.Error error -> abort error
  | Result.Ok () -> print_endline "finish: OK"
