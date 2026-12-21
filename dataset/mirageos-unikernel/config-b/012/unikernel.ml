open Lwt.Infix

module Main
    (Stack : Mirage_stack.V4V6)
    (Clock : Mirage_clock.MCLOCK)
    (Time : Mirage_time.S) = struct
  module Udp = Stack.UDP

  type booking = {
    id : int;
    client : string;
    deadline : int64;
  }

  type station = {
    name : string;
    mutable booking : booking option;
  }

  let names = [ "poste-a"; "poste-b" ]
  let port = 4242
  let billion = 1_000_000_000L

  let stations =
    List.map (fun name -> { name; booking = None }) (List.sort_uniq String.compare names)

  let next_id = ref 1

  let now () = Clock.elapsed_ns ()

  let expire at =
    List.iter
      (fun station ->
        match station.booking with
        | Some booking when Int64.compare at booking.deadline >= 0 ->
            station.booking <- None
        | _ -> ())
      stations

  let remaining at deadline =
    let ns = Int64.sub deadline at in
    let seconds = Int64.div ns billion in
    if Int64.rem ns billion = 0L then seconds else Int64.succ seconds

  let words text =
    String.split_on_char ' ' (String.trim text)
    |> List.filter (fun word -> word <> "")

  let list_stations at =
    let line station =
      match station.booking with
      | None -> station.name ^ " libero"
      | Some booking ->
          Printf.sprintf "%s occupato %s %d %Ld"
            station.name booking.client booking.id
            (remaining at booking.deadline)
    in
    String.concat "\n" ("OK" :: List.map line stations)

  let reserve at name client duration =
    match List.find_opt (fun station -> station.name = name) stations with
    | None -> "ERRORE postazione inesistente"
    | Some station ->
        match Int64.of_string_opt duration with
        | None -> "ERRORE durata non valida"
        | Some seconds ->
            let max_seconds = Int64.div (Int64.sub Int64.max_int at) billion in
            if Int64.compare seconds 0L <= 0 || Int64.compare seconds max_seconds > 0 then
              "ERRORE durata non valida"
            else
              match station.booking with
              | Some _ -> "ERRORE postazione gia occupata"
              | None when !next_id = max_int -> "ERRORE identificativi esauriti"
              | None ->
                  let id = !next_id in
                  incr next_id;
                  let deadline = Int64.add at (Int64.mul seconds billion) in
                  station.booking <- Some { id; client; deadline };
                  Printf.sprintf "OK %d" id

  let release text =
    match int_of_string_opt text with
    | None -> "ERRORE identificativo inesistente"
    | Some id ->
        match List.find_opt
                (fun station ->
                  match station.booking with
                  | Some booking -> booking.id = id
                  | None -> false)
                stations with
        | None -> "ERRORE identificativo inesistente"
        | Some station ->
            station.booking <- None;
            Printf.sprintf "OK %d" id

  let handle text =
    let at = now () in
    expire at;
    match words text with
    | [ "LISTA" ] -> list_stations at
    | [ "PRENOTA"; name; client; duration ] -> reserve at name client duration
    | [ "RILASCIA"; id ] -> release id
    | _ -> "ERRORE comando non valido"

  let rec expiry_loop () =
    Time.sleep_ns billion >>= fun () ->
    expire (now ());
    expiry_loop ()

  let start stack _clock _time =
    let udp = Stack.udp stack in
    Udp.listen udp ~port (fun ~src ~dst:_ ~src_port payload ->
        let response = handle (Cstruct.to_string payload) in
        Udp.write udp ~src_port:port ~dst:src ~dst_port:src_port
          (Cstruct.of_string response)
        >|= fun _ -> ());
    Lwt.async expiry_loop;
    Stack.listen stack
end
