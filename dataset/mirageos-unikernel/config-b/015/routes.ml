open Lwt.Infix
open Engine

type servizio = {
  cfg : config;
  mutable stato : stato;
  mutable errore : string option;
  mutex : Lwt_mutex.t;
  salva : stato -> (unit, string) result Lwt.t;
}
let json_error msg = `Assoc ["errore", `String msg]
let rispondi status json =
  let headers = Cohttp.Header.init_with "content-type" "application/json; charset=utf-8" in
  Cohttp_lwt.Response.make ~status ~headers (), Cohttp_lwt.Body.of_string (Yojson.Basic.to_string json)
let esito_errore = function
  | Non_trovato -> rispondi `Not_found (json_error "Ciclo non trovato")
  | Conflitto s -> rispondi `Conflict (json_error s)
  | Invalido s -> rispondi `Bad_request (json_error s)
let stato_pubblico t =
  match Codec.stato_json t.cfg t.stato with
  | `Assoc fields -> `Assoc (("errore_persistenza", match t.errore with None -> `Null | Some e -> `String e) :: fields)
  | _ -> assert false
let commit t nuovo risposta =
  t.salva nuovo >|= function
  | Ok () -> t.stato <- nuovo; rispondi `OK risposta
  | Error e -> t.errore <- Some e; rispondi `Service_unavailable (json_error ("Persistenza: " ^ e))
let id_of_string s = try let n = int_of_string s in if n > 0 then Some n else None with _ -> None
let handle t meth path body =
  Lwt_mutex.with_lock t.mutex (fun () ->
    let segments = String.split_on_char '/' path |> List.filter ((<>) "") in
    let result () = match meth, segments with
      | `GET, ["stato"] -> Lwt.return (rispondi `OK (stato_pubblico t))
      | `GET, ["cicli"; id] ->
          (match Option.bind (id_of_string id) (trova t.stato) with
           | None -> Lwt.return (esito_errore Non_trovato)
           | Some c -> Lwt.return (rispondi `OK (Codec.ciclo_json c)))
      | `POST, _ when t.errore <> None -> Lwt.return (rispondi `Service_unavailable (json_error "Servizio fermato per errore di persistenza"))
      | `POST, ["cicli"] ->
          let j = Yojson.Basic.from_string body in
          let passi = Yojson.Basic.Util.(j |> member "zone" |> to_list) |> List.map (Codec.passo_input t.cfg) in
          (match crea t.cfg t.stato passi with
           | Error e -> Lwt.return (esito_errore e)
           | Ok (s, id) ->
               let risposta = Codec.ciclo_json (Option.get (trova s id)) in
               commit t s risposta >|= fun (r,b) ->
               if Cohttp.Response.status r = `OK then (Cohttp.Response.make ~status:`Created ~headers:(Cohttp.Response.headers r) (), b) else (r,b))
      | `POST, ["serbatoio"; "rabbocco"] ->
          let q = Yojson.Basic.Util.(Yojson.Basic.from_string body |> member "volume_ml" |> to_int) in
          (match rabbocco t.cfg t.stato q with
           | Error e -> Lwt.return (esito_errore e)
           | Ok (s, q) -> commit t s (`Assoc ["aggiunto_ml", `Int q; "volume_ml", `Int s.volume]))
      | `POST, ["cicli"; id; op] when List.mem op ["pausa"; "riprendi"; "annulla"] ->
          (match id_of_string id with
           | None -> Lwt.return (esito_errore Non_trovato)
           | Some id ->
               let azione = match op with "pausa" -> `Pausa | "riprendi" -> `Riprendi | _ -> `Annulla in
               match modifica t.cfg t.stato id azione with
               | Error e -> Lwt.return (esito_errore e)
               | Ok s -> commit t s (Codec.ciclo_json (Option.get (trova s id))))
      | _ -> Lwt.return (rispondi `Not_found (json_error "Percorso non trovato"))
    in
    Lwt.catch result (fun e -> Lwt.return (rispondi `Bad_request (json_error (Printexc.to_string e)))))
