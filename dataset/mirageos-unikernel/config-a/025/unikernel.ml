open Lwt.Infix

module Make
    (Config : Mirage_kv.RO)
    (Store : Mirage_kv.RW)
    (Time : Mirage_time.S)
    (Http : Cohttp_lwt.S.Server) = struct
  module S = Service.Make (Config) (Store) (Time)

  let start configurazione store () http =
    S.avvia configurazione store >>= fun servizio ->
    let callback _conn req body =
      S.route servizio req body >>= fun (codice, json) ->
      let headers = Cohttp.Header.of_list [
        "content-type", "application/json; charset=utf-8";
        "cache-control", "no-store";
        "connection", "close"
      ] in
      Http.respond_string ~headers ~status:(Cohttp.Code.status_of_code codice)
        ~body:(Yojson.Safe.to_string json) ()
    in
    http (`TCP 8080) (Http.make ~callback ())
end
