(* Backend Unix dedicato all'unica chiave scritta dall'applicazione.
   Mirage_kv_mem fornisce l'interfaccia Mirage_kv.RW; set su stato.json viene
   confermato soltanto dopo fsync, rename atomico e fsync della directory.
   Le altre operazioni RW ereditate non sono usate dal servizio. *)
open Lwt.Infix
include Mirage_kv_mem
let state_key = Mirage_kv.Key.v "stato.json"
let directory () = match Sys.getenv_opt "IRRIGATION_STATE_DIR" with
  | Some p -> p | None -> "./var"
let mkdir path =
  try Unix.mkdir path 0o700 with
  | Unix.Unix_error (Unix.EEXIST, _, _) ->
      if not (Sys.is_directory path) then failwith "IRRIGATION_STATE_DIR non e una directory"
let protect_close fd f = Fun.protect ~finally:(fun () -> Unix.close fd) (fun () -> f fd)
let read_file file =
  let ic = open_in_bin file in
  Fun.protect ~finally:(fun () -> close_in_noerr ic)
    (fun () -> really_input_string ic (in_channel_length ic))
let durable_write data =
  let dir = directory () in
  let target = Filename.concat dir "stato.json" in
  let temporary = Filename.concat dir "stato.json.tmp" in
  let fd = Unix.openfile temporary [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC] 0o600 in
  protect_close fd (fun fd ->
    let rec write offset =
      if offset < String.length data then (
        let n = Unix.write_substring fd data offset (String.length data - offset) in
        if n = 0 then failwith "scrittura KV incompleta";
        write (offset + n)) in
    write 0; Unix.fsync fd);
  Unix.rename temporary target;
  protect_close (Unix.openfile dir [Unix.O_RDONLY] 0) Unix.fsync
let connect () =
  mkdir (directory ());
  Mirage_kv_mem.connect () >>= fun t ->
  let path = Filename.concat (directory ()) "stato.json" in
  let data =
    try Some (read_file path) with
    | Sys_error _ as exn -> if Sys.file_exists path then raise exn else None in
  match data with
  | None -> Lwt.return t
  | Some raw -> Mirage_kv_mem.set t state_key raw >>= function
      | Ok () -> Lwt.return t
      | Error e -> Lwt.fail_with (Format.asprintf "%a" Mirage_kv_mem.pp_write_error e)
let set t key data =
  if Mirage_kv.Key.to_string key <> Mirage_kv.Key.to_string state_key then
    Lwt.fail_with "backend dedicato: unica chiave scrivibile stato.json"
  else
    Lwt.catch
      (fun () -> durable_write data; Mirage_kv_mem.set t key data)
      Lwt.fail

(* Verifica statica dell'interfaccia richiesta dal componente. *)
module Checked : Mirage_kv.RW with type t = t = struct
  include Mirage_kv_mem
  let set = set
end
