open Lwt.Infix

(* Il nucleo Service.Make e parametrico su tutti i dispositivi di stato e tempo.
   Questo adattatore collega il backend persistente Unix e il server Mirage. *)
module Make
    (Time : Mirage_time.S)
    (Config : Mirage_kv.RO)
    (Http : Cohttp_lwt.S.Server) = struct
  module App = Service.Make (Time) (Config) (Persistent_kv.Checked)
  let start _time config http =
    Persistent_kv.connect () >>= fun store ->
    App.create config store >>= fun app ->
    let api : Routes.api = {
      cfg = app.cfg;
      command = App.command app;
      state = (fun () -> App.state app);
      cycle = App.cycle app;
    } in
    Lwt.join [
      App.run app;
      Http.listen http (Http.make ~callback:(Routes.callback api) ())
    ]
end
