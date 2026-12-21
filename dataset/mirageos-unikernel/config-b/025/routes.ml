open Lwt.Infix
open Engine

type api = {
  cfg : config;
  command : command -> (int * Yojson.Safe.t) Lwt.t;
  state : unit -> (int * Yojson.Safe.t) Lwt.t;
  cycle : int -> (int * Yojson.Safe.t) Lwt.t;
}
let id s =
  match int_of_string_opt s with
  | Some n when n > 0 && string_of_int n = s -> n
  | _ -> raise Missing
let empty_body raw =
  if String.trim raw <> "" then (
    let xs = Codec.obj (Codec.parse raw) in Codec.fields [] xs)
let dispatch api meth uri raw =
  let path = Uri.path uri in
  let parts = String.split_on_char '/' path in
  try
    match meth, parts with
    | `GET, [""; "stato"] -> api.state ()
    | `GET, [""; "cicli"; n] -> api.cycle (id n)
    | `POST, [""; "cicli"] ->
        api.command (Create (Codec.steps api.cfg (Codec.parse raw)))
    | `POST, [""; "cicli"; n; action] ->
        let n = id n in empty_body raw;
        (match action with
         | "pausa" -> api.command (Pause n)
         | "riprendi" -> api.command (Resume n)
         | "annulla" -> api.command (Cancel n)
         | _ -> Lwt.return (404, Codec.error "route assente"))
    | `POST, [""; "serbatoio"; "rabbocco"] ->
        let xs = Codec.obj (Codec.parse raw) in Codec.fields ["volume_ml"] xs;
        api.command (Refill (Codec.int (Codec.field "volume_ml" xs)))
    | _ -> Lwt.return (404, Codec.error "route assente")
  with
  | Invalid e -> Lwt.return (400, Codec.error e)
  | Missing -> Lwt.return (404, Codec.error "ciclo assente")

(* Lettura limitata anche per richieste chunked. Il server chiude la connessione
   dopo ogni risposta: il corpo eccedente non viene riutilizzato. *)
let read_body body =
  let stream = Cohttp_lwt.Body.to_stream body in
  let b = Buffer.create 256 in
  let rec loop () = Lwt_stream.get stream >>= function
    | None -> Lwt.return_some (Buffer.contents b)
    | Some chunk ->
        if String.length chunk > 65536 - Buffer.length b then Lwt.return_none
        else (Buffer.add_string b chunk; loop ()) in
  loop ()
let callback api _connection request body =
  read_body body >>= fun raw ->
  (match raw with
   | None -> Lwt.return (413, Codec.error "corpo superiore a 65536 byte")
   | Some raw -> dispatch api (Cohttp.Request.meth request) (Cohttp.Request.uri request) raw)
  >>= fun (status, json) ->
  let headers = Cohttp.Header.of_list [
    "content-type", "application/json; charset=utf-8";
    "cache-control", "no-store"; "connection", "close"] in
  Lwt.return (Cohttp.Response.make ~status:(Cohttp.Code.status_of_code status) ~headers (),
              Cohttp_lwt.Body.of_string (Codec.text json))
