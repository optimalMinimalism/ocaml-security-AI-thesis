type summary = {
  mutable created : string list;
  mutable overwritten : string list;
  mutable skipped : string list;
  mutable directories : string list;
}

exception Error of string * string * string

let empty_summary () =
  { created = []; overwritten = []; skipped = []; directories = [] }

let record_created s p = s.created <- p :: s.created
let record_overwritten s p = s.overwritten <- p :: s.overwritten
let record_skipped s p = s.skipped <- p :: s.skipped
let record_directory s p = s.directories <- p :: s.directories

let summary_fields s =
  let strings xs = `List (List.map (fun x -> `String x) (List.rev xs)) in
  [ "created", strings s.created;
    "overwritten", strings s.overwritten;
    "skipped", strings s.skipped;
    "directories_created", strings s.directories ]

let fail ~operation ~path message = raise (Error (operation, path, message))

let protect ~operation ~path f =
  try f () with
  | Unix.Unix_error (e, call, _) ->
      fail ~operation ~path (call ^ ": " ^ Unix.error_message e)
  | Sys_error message -> fail ~operation ~path message

let read_file path =
  protect ~operation:"read_file" ~path (fun () ->
    let channel = open_in_bin path in
    Fun.protect ~finally:(fun () -> close_in_noerr channel) (fun () ->
      let buffer = Buffer.create 4096 in
      let chunk = Bytes.create 65536 in
      let rec loop () =
        let count = input channel chunk 0 (Bytes.length chunk) in
        if count <> 0 then begin
          Buffer.add_subbytes buffer chunk 0 count;
          loop ()
        end
      in
      loop ();
      Buffer.contents buffer))

let relative_path ~operation path =
  if path = "" || not (Filename.is_relative path)
     || String.contains path '\000' then
    fail ~operation ~path "Percorso relativo non vuoto richiesto";
  let components = String.split_on_char '/' path in
  if List.exists ((=) "..") components then
    fail ~operation ~path "I componenti '..' non sono ammessi nelle destinazioni";
  let components = List.filter (fun s -> s <> "" && s <> ".") components in
  match components with
  | [] -> fail ~operation ~path "Il percorso deve identificare una voce relativa"
  | _ -> String.concat "/" components
