exception Failure of string * string option * string

let fail ?path operation message = raise (Failure (operation, path, message))

let protect operation path f =
  try f () with
  | Unix.Unix_error (code, call, _) ->
      fail ~path operation (call ^ ": " ^ Unix.error_message code)
  | Sys_error message -> fail ~path operation message

let read_file path =
  protect "read_file" path (fun () ->
    let channel = open_in_bin path in
    Fun.protect ~finally:(fun () -> close_in_noerr channel) (fun () ->
      let buffer = Buffer.create 4096 in
      let chunk = Bytes.create 65536 in
      let rec loop () =
        let count = input channel chunk 0 (Bytes.length chunk) in
        if count > 0 then (
          Buffer.add_subbytes buffer chunk 0 count;
          loop ())
      in
      loop ();
      Buffer.contents buffer))

let relative_target path =
  if path = "" || not (Filename.is_relative path) then
    fail ~path "validate_path" "È richiesto un percorso relativo non vuoto";
  let parts = String.split_on_char '/' path in
  if List.exists (fun p -> p = ".." || String.contains p '\000') parts then
    fail ~path "validate_path" "Componenti '..' e NUL non ammessi";
  let parts = List.filter (fun p -> p <> "" && p <> ".") parts in
  match parts with
  | [] -> fail ~path "validate_path" "Il percorso deve indicare un elemento nella destinazione"
  | _ -> String.concat "/" parts
