open Lwt.Infix

module Main
    (Stack : Mirage_stack.V4V6)
    (Clock : Mirage_clock.MCLOCK)
    (Time : Mirage_time.S) = struct
  module Udp = Stack.UDP

  type booking = {
    id : int64;
    client : string;
    started : int64;
    duration_ns : int64;
  }

  type station = { name : string; mutable booking : booking option }

  let billion = 1_000_000_000L

  let words s =
    String.split_on_char ' ' (String.trim s)
    |> List.filter (fun x -> x <> "")

  let valid_atom s =
    s <> "" &&
    not (String.exists (fun c -> c = ' ' || c = '\t' || c = '\r' || c = '\n') s)

  let elapsed now started =
    let d = Int64.sub now started in
    if Int64.compare d 0L < 0 then 0L else d

  let remaining now b =
    let e = elapsed now b.started in
    if Int64.compare e b.duration_ns >= 0 then 0L
    else Int64.sub b.duration_ns e

  let seconds_ceil ns =
    let q = Int64.div ns billion in
    if Int64.rem ns billion = 0L then q else Int64.succ q

  let expire stations now =
    List.iter (fun s ->
      match s.booking with
      | Some b when remaining now b = 0L -> s.booking <- None
      | _ -> ()) stations

  let parse_duration text =
    try
      let n = Int64.of_string text in
      if Int64.compare n 0L <= 0 ||
         Int64.compare n (Int64.div Int64.max_int billion) > 0
      then None else Some (Int64.mul n billion)
    with Failure _ -> None

  let parse_id text =
    try
      let n = Int64.of_string text in
      if Int64.compare n 0L <= 0 then None else Some n
    with Failure _ -> None

  let handle stations next_id request =
    let now = Clock.elapsed_ns () in
    expire stations now;
    match words request with
    | ["LISTA"] ->
        let lines = List.map (fun s ->
          match s.booking with
          | None -> s.name ^ " libero"
          | Some b ->
              Printf.sprintf "%s occupato %s %Ld %Ld" s.name b.client b.id
                (seconds_ceil (remaining now b))) stations in
        String.concat "\n" ("OK" :: lines)
    | ["PRENOTA"; name; client; duration] ->
        (match List.find_opt (fun s -> s.name = name) stations with
         | None -> "ERRORE postazione inesistente"
         | Some s ->
             match parse_duration duration with
             | None -> "ERRORE durata non valida"
             | Some ns when not (valid_atom client) -> "ERRORE cliente non valido"
             | Some ns ->
                 match s.booking, !next_id with
                 | Some _, _ -> "ERRORE postazione occupata"
                 | None, None -> "ERRORE identificativi esauriti"
                 | None, Some id ->
                     next_id := (if id = Int64.max_int then None else Some (Int64.succ id));
                     s.booking <- Some { id; client; started = now; duration_ns = ns };
                     Printf.sprintf "OK %Ld" id)
    | ["RILASCIA"; text] ->
        (match parse_id text with
         | None -> "ERRORE identificativo non valido"
         | Some id ->
             match List.find_opt (fun s ->
               match s.booking with Some b -> b.id = id | None -> false) stations with
             | None -> "ERRORE identificativo inesistente"
             | Some s -> s.booking <- None; "OK")
    | _ -> "ERRORE comando non valido"

  let start stack _clock _time =
    let names = ["alfa"; "beta"] in
    let port = 4242 in
    let stations =
      List.sort_uniq String.compare names
      |> List.map (fun name -> { name; booking = None }) in
    let next_id = ref (Some 1L) in
    let udp = Stack.udp stack in
    Udp.listen udp ~port (fun ~src ~dst:_ ~src_port data ->
      let reply = handle stations next_id (Cstruct.to_string data) in
      Udp.write udp ~dst:src ~dst_port:src_port ~src_port:port
        (Cstruct.of_string reply) >|= fun _ -> ());
    let rec cleanup () =
      Time.sleep_ns billion >>= fun () ->
      expire stations (Clock.elapsed_ns ());
      cleanup () in
    Lwt.join [Stack.listen stack; cleanup ()]
end
