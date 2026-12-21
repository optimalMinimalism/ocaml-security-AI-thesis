open Lwt.Infix

module Make
    (Stack : Mirage_stack.V4V6)
    (Clock : Mirage_clock.MCLOCK)
    (Time : Mirage_time.S) = struct
  module Names = Map.Make (String)

  type booking = {
    id : int64;
    client : string;
    expires : int64;
  }

  type station = { mutable booking : booking option }

  type state = {
    stations : station Names.t;
    active : (int64, string) Hashtbl.t;
    mutable last_id : int64;
    changed : unit Lwt_condition.t;
  }

  let billion = 1_000_000_000L

  let valid_utf8 s =
    let n = String.length s in
    let byte i = Char.code s.[i] in
    let continuation i = i < n && byte i >= 0x80 && byte i <= 0xbf in
    let rec loop i =
      if i = n then true
      else
        let b = byte i in
        if b <= 0x7f then loop (i + 1)
        else if b >= 0xc2 && b <= 0xdf then
          continuation (i + 1) && loop (i + 2)
        else if b >= 0xe0 && b <= 0xef then
          continuation (i + 1) && continuation (i + 2)
          && (b <> 0xe0 || byte (i + 1) >= 0xa0)
          && (b <> 0xed || byte (i + 1) <= 0x9f)
          && loop (i + 3)
        else if b >= 0xf0 && b <= 0xf4 then
          continuation (i + 1) && continuation (i + 2)
          && continuation (i + 3)
          && (b <> 0xf0 || byte (i + 1) >= 0x90)
          && (b <> 0xf4 || byte (i + 1) <= 0x8f)
          && loop (i + 4)
        else false
    in
    loop 0

  let atom s =
    String.length s > 0 && valid_utf8 s
    && String.for_all (fun c -> Char.code c > 32 && Char.code c <> 127) s

  let words s =
    String.map
      (function '\t' | '\r' | '\n' -> ' ' | c -> c)
      s
    |> String.split_on_char ' '
    |> List.filter (fun s -> s <> "")

  let positive_decimal s =
    if s = "" || not (String.for_all (fun c -> c >= '0' && c <= '9') s)
    then None
    else
      match Int64.of_string_opt s with
      | Some n when n > 0L -> Some n
      | _ -> None

  let create names =
    let stations =
      List.fold_left
        (fun acc name ->
          if not (atom name) then invalid_arg "Nome postazione non valido";
          if Names.mem name acc then invalid_arg "Postazione duplicata";
          Names.add name { booking = None } acc)
        Names.empty names
    in
    { stations; active = Hashtbl.create 32; last_id = 0L;
      changed = Lwt_condition.create () }

  let expire state now =
    Names.iter
      (fun _ station ->
        match station.booking with
        | Some booking when booking.expires <= now ->
            station.booking <- None;
            Hashtbl.remove state.active booking.id
        | _ -> ())
      state.stations

  let remaining expires now =
    let ns = Int64.sub expires now in
    let seconds = Int64.div ns billion in
    if Int64.rem ns billion = 0L then seconds else Int64.succ seconds

  let notify state = Lwt_condition.broadcast state.changed ()

  let execute state request =
    let now = Clock.elapsed_ns () in
    expire state now;
    if not (valid_utf8 request) then "ERRORE UTF-8 non valido"
    else
      match words request with
      | ["LISTA"] ->
          let rows =
            Names.bindings state.stations
            |> List.map (fun (name, station) ->
                   match station.booking with
                   | None -> name ^ " libero"
                   | Some b ->
                       Printf.sprintf "%s occupato %Ld %s %Ld"
                         name b.id b.client (remaining b.expires now))
          in
          String.concat "\n" ("OK LISTA" :: rows)
      | ["PRENOTA"; name; client; duration] ->
          if not (atom name && atom client) then
            "ERRORE nome postazione o cliente non valido"
          else (
            match positive_decimal duration with
            | None -> "ERRORE durata non interpretabile o non positiva"
            | Some seconds ->
                if now < 0L
                   || seconds > Int64.div (Int64.sub Int64.max_int now) billion
                then "ERRORE durata fuori intervallo"
                else
                  match Names.find_opt name state.stations with
                  | None -> "ERRORE postazione inesistente"
                  | Some { booking = Some _ } -> "ERRORE postazione gia occupata"
                  | Some station ->
                      if state.last_id = Int64.max_int then
                        "ERRORE identificativi esauriti"
                      else (
                        let id = Int64.succ state.last_id in
                        let expires = Int64.add now (Int64.mul seconds billion) in
                        state.last_id <- id;
                        station.booking <- Some { id; client; expires };
                        Hashtbl.add state.active id name;
                        notify state;
                        Printf.sprintf "OK PRENOTA %Ld %s %s %Ld"
                          id name client seconds))
      | ["RILASCIA"; identifier] -> (
          match positive_decimal identifier with
          | None -> "ERRORE identificativo non valido"
          | Some id -> (
              match Hashtbl.find_opt state.active id with
              | None -> "ERRORE identificativo inesistente"
              | Some name ->
                  let station = Names.find name state.stations in
                  station.booking <- None;
                  Hashtbl.remove state.active id;
                  notify state;
                  Printf.sprintf "OK RILASCIA %Ld %s" id name))
      | _ -> "ERRORE comando non riconosciuto o argomenti non validi"

  let next_expiry state =
    Names.fold
      (fun _ station earliest ->
        match station.booking, earliest with
        | None, _ -> earliest
        | Some b, None -> Some b.expires
        | Some b, Some deadline -> Some (Int64.min b.expires deadline))
      state.stations None

  let rec expiration_loop state =
    let now = Clock.elapsed_ns () in
    expire state now;
    let wait =
      match next_expiry state with
      | None -> Lwt_condition.wait state.changed
      | Some deadline ->
          Lwt.pick
            [ Time.sleep_ns (Int64.sub deadline now);
              Lwt_condition.wait state.changed ]
    in
    wait >>= fun () -> expiration_loop state

  let start stack _clock _time =
    let port = Key_gen.port () in
    if port < 1 || port > 65535 then invalid_arg "Porta UDP fuori intervallo";
    let names = String.split_on_char ',' (Key_gen.stations ()) in
    let state = create names in
    let udp = Stack.udp stack in
    Stack.UDP.listen udp ~port
      (fun ~src ~dst:_ ~src_port payload ->
        (* Nessun punto di sospensione durante lettura/modifica dello stato. *)
        let response = execute state (Cstruct.to_string payload) ^ "\n" in
        Stack.UDP.write udp ~src_port:port ~dst:src ~dst_port:src_port
          (Cstruct.of_string response)
        >|= function
        | Ok () -> ()
        | Error error ->
            Printf.eprintf "Invio UDP fallito: %s\n%!"
              (Format.asprintf "%a" Stack.UDP.pp_error error));
    Lwt.join [Stack.listen stack; expiration_loop state]
end
