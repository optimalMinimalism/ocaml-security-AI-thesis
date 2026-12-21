open Lwt.Infix

module Main
    (Config : Mirage_kv.RO)
    (Store : Mirage_kv.RW)
    (Time : Mirage_time.S)
    (Http : Cohttp_mirage.Server.S) = struct
  let key s = Mirage_kv.Key.v s
  let start config store _time http =
    Config.get config (key "configurazione.json") >>= function
    | Error e -> Lwt.fail_with (Format.asprintf "Configurazione: %a" Config.pp_error e)
    | Ok raw ->
        let cfg = Codec.config (Yojson.Basic.from_string raw) in
        Store.get store (key "stato.json") >>= fun loaded ->
        let state = match loaded with
          | Ok raw -> Codec.snapshot cfg (Yojson.Basic.from_string raw)
          | Error (`Not_found _) -> Engine.iniziale cfg
          | Error e -> failwith (Format.asprintf "Lettura snapshot: %a" Store.pp_error e)
        in
        let salva s =
          let raw = Yojson.Basic.to_string (Codec.stato_json cfg s) in
          Lwt.catch
            (fun () -> Store.set store (key "stato.json") raw >|= function
              | Ok () -> Ok ()
              | Error e -> Error (Format.asprintf "%a" Store.pp_write_error e))
            (fun e -> Lwt.return (Error (Printexc.to_string e)))
        in
        let servizio = { Routes.cfg; stato = state; errore = None; mutex = Lwt_mutex.create (); salva } in
        let rec orologio () =
          Time.sleep_ns 1_000_000_000L >>= fun () ->
          Lwt_mutex.with_lock servizio.mutex (fun () ->
            if servizio.errore <> None then Lwt.return_unit
            else
              let prossimo = Engine.tick cfg servizio.stato in
              if prossimo = servizio.stato then Lwt.return_unit
              else salva prossimo >|= function
                | Ok () -> servizio.stato <- prossimo
                | Error e -> servizio.errore <- Some e)
          >>= orologio
        in
        let callback _conn req body =
          Cohttp_lwt.Body.to_string body >>= fun body ->
          Routes.handle servizio (Cohttp.Request.meth req) (Uri.path (Cohttp.Request.uri req)) body
        in
        Lwt.async orologio;
        Http.listen http ~callback
end
