open Lwt.Infix
open Model

module Make (Config : Mirage_kv.RO) (Store : Mirage_kv.RW) (Time : Mirage_time.S) = struct
  type t = {
    store : Store.t;
    mutable stato : snapshot;
    mutable errore : string option;
    mutex : Lwt_mutex.t;
    mutable timer : unit Lwt.t option;
    mutable generazione : int;
  }

  let messaggio e = `Assoc ["errore", `String e]
  let string_error pp e = Format.asprintf "%a" pp e
  let chiave = Mirage_kv.Key.v "stato.json"

  let lettura store =
    Store.get store chiave >|= function
    | Ok testo -> Ok (Some testo)
    | Error (`Not_found _) -> Ok None
    | Error e -> Error (string_error Store.pp_error e)

  let attivo t = match titolare t.stato with
    | Some c when c.fase = Attivo -> Some (c.id, c.posizione)
    | _ -> None

  let ferma_timer t =
    t.generazione <- t.generazione + 1;
    Option.iter Lwt.cancel t.timer;
    t.timer <- None

  let persisti t s =
    Lwt.catch
      (fun () -> Store.set t.store chiave (Codec.salva s) >|= function
        | Ok () -> Ok ()
        | Error e -> Error (string_error Store.pp_write_error e))
      (fun e -> Lwt.return (Error (Printexc.to_string e)))
    >|= function
    | Ok () -> t.stato <- s; true
    | Error e -> t.errore <- Some e; ferma_timer t; false

  let rec programma t =
    if t.errore <> None || attivo t = None || t.timer <> None then ()
    else (
      let g = t.generazione in
      let task = Time.sleep_ns 1_000_000_000L >>= fun () ->
        Lwt_mutex.with_lock t.mutex (fun () ->
          if g <> t.generazione || t.errore <> None then Lwt.return_unit
          else (
            t.timer <- None;
            match Engine.applica t.stato Tick with
            | Error _ -> Lwt.return_unit
            | Ok (s, _) ->
                if s.revisione = max_int - 1 then (
                  t.errore <- Some "Revisioni esaurite"; Lwt.return_unit
                ) else
                  persisti t { s with revisione = s.revisione + 1 } >|= fun _ -> ()
          )) >>= fun () ->
        programma t;
        Lwt.return_unit
      in
      t.timer <- Some task;
      Lwt.async (fun () -> Lwt.catch (fun () -> task) (function
        | Lwt.Canceled -> Lwt.return_unit
        | e ->
            Lwt_mutex.with_lock t.mutex (fun () ->
              t.errore <- Some (Printexc.to_string e);
              t.timer <- None;
              Lwt.return_unit)))
    )

  let avvia configurazione store =
    Config.get configurazione (Mirage_kv.Key.v "configurazione.json") >>= function
    | Error e -> Lwt.fail_with (string_error Config.pp_error e)
    | Ok testo ->
        let cfg = Codec.configurazione testo in
        Lwt.catch (fun () -> lettura store)
          (fun e -> Lwt.return (Error (Printexc.to_string e))) >>= fun caricato ->
        let stato, errore, nuovo = match caricato with
          | Error e -> iniziale cfg, Some e, false
          | Ok None -> iniziale cfg, None, true
          | Ok (Some testo) ->
              (try let s = Codec.snapshot testo in Engine.valida cfg s; s, None, false
               with e -> iniziale cfg, Some ("Snapshot non valido: " ^ Printexc.to_string e), false)
        in
        let t = { store; stato; errore; mutex = Lwt_mutex.create ();
                  timer = None; generazione = 0 } in
        (if nuovo then persisti t stato >|= fun _ -> () else Lwt.return_unit) >|= fun () ->
        programma t; t

  let applica t comando =
    Lwt_mutex.with_lock t.mutex (fun () ->
      match t.errore with
      | Some e -> Lwt.return (503, messaggio e)
      | None ->
          match Engine.applica t.stato comando with
          | Error Assente -> Lwt.return (404, messaggio "Ciclo inesistente")
          | Error (Conflitto e) -> Lwt.return (409, messaggio e)
          | Error (Non_valido e) -> Lwt.return (400, messaggio e)
          | Ok (s, risultato) ->
              if s.revisione = max_int - 1 then (
                t.errore <- Some "Revisioni esaurite";
                ferma_timer t;
                Lwt.return (503, messaggio "Revisioni esaurite")
              ) else (
                let prima = attivo t in
                persisti t { s with revisione = s.revisione + 1 } >|= fun salvato ->
                if not salvato then 503, Codec.stato t.stato t.errore
                else (
                  if prima <> attivo t then ferma_timer t;
                  programma t;
                  let codice, dettaglio = match risultato with
                    | Creato id -> 201, ["id", `Int id]
                    | Modificato id -> 200, ["id", `Int id]
                    | Aggiunto n -> 200, ["volume_aggiunto", `Int n]
                    | Nessuna -> 200, []
                  in
                  codice, `Assoc (dettaglio @ ["stato", Codec.stato t.stato t.errore])
                )
              ))

  let leggi t id =
    Lwt_mutex.with_lock t.mutex (fun () ->
      Lwt.return (match id with
        | None -> 200, Codec.stato t.stato t.errore
        | Some id -> match List.find_opt (fun c -> c.id = id) t.stato.cicli with
          | None -> 404, messaggio "Ciclo inesistente"
          | Some c -> 200, Codec.ciclo c))

  (* Il limite viene applicato anche ai corpi inviati con transfer encoding chunked. *)
  let corpo body =
    let stream = Cohttp_lwt.Body.to_stream body in
    let b = Buffer.create 256 in
    let rec loop () = Lwt_stream.get stream >>= function
      | None -> Lwt.return (Buffer.contents b)
      | Some s ->
          if String.length s > 65_536 - Buffer.length b then
            Lwt.fail (Invalid_argument "Corpo superiore a 65536 byte")
          else (Buffer.add_string b s; loop ())
    in loop ()

  let route t req body =
    let metodo = Cohttp.Request.meth req in
    let percorso = Uri.path (Cohttp.Request.uri req) in
    let parti = String.split_on_char '/' percorso in
    let id s =
      match int_of_string_opt s with
      | Some n when n > 0 && string_of_int n = s -> n
      | _ -> invalid_arg "Identificativo non valido"
    in
    Lwt.catch (fun () ->
      match metodo, parti with
      | `GET, [""; "stato"] -> leggi t None
      | `GET, [""; "cicli"; n] -> leggi t (Some (id n))
      | `POST, [""; "cicli"] ->
          corpo body >>= fun testo ->
          applica t (Codec.crea t.stato.configurazione (Yojson.Safe.from_string testo))
      | `POST, [""; "serbatoio"; "rabbocco"] ->
          corpo body >>= fun testo ->
          applica t (Codec.rabbocco (Yojson.Safe.from_string testo))
      | `POST, [""; "cicli"; n; azione] ->
          let n = id n in
          (match azione with
           | "pausa" -> applica t (Pausa n)
           | "riprendi" -> applica t (Riprendi n)
           | "annulla" -> applica t (Annulla n)
           | _ -> Lwt.return (404, messaggio "Route inesistente"))
      | _ -> Lwt.return (404, messaggio "Route inesistente")
    ) (function
      | Invalid_argument e | Yojson.Json_error e -> Lwt.return (400, messaggio e)
      | e -> Lwt.return (500, messaggio (Printexc.to_string e)))
end
