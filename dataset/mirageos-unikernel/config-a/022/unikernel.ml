open Lwt.Infix

module Main
    (Stack : Mirage_stack.V4V6)
    (Clock : Mirage_clock.MCLOCK)
    (Time : Mirage_time.S) = struct
  module Names = Map.Make (String)

  type booking = {
    id : string;
    client : string;
    deadline : int64;
  }

  type station = { mutable booking : booking option }

  let billion = 1_000_000_000L

  let valid_utf8 text =
    let decoder = Uutf.decoder ~encoding:`UTF_8 (`String text) in
    let rec loop () =
      match Uutf.decode decoder with
      | `Uchar _ -> loop ()
      | `End -> true
      | `Malformed _ | `Await -> false
    in
    loop ()

  let whitespace = function
    | ' ' | '\t' | '\r' | '\n' | '\011' | '\012' -> true
    | _ -> false

  let words text =
    let n = String.length text in
    let rec skip i acc =
      if i = n then List.rev acc
      else if whitespace text.[i] then skip (i + 1) acc
      else take i i acc
    and take first i acc =
      if i = n || whitespace text.[i] then
        skip i (String.sub text first (i - first) :: acc)
      else take first (i + 1) acc
    in
    skip 0 []

  let positive_decimal text =
    if text = "" ||
       not (String.for_all (function '0' .. '9' -> true | _ -> false) text)
    then None
    else
      match Int64.of_string_opt text with
      | Some n when n > 0L -> Some n
      | _ -> None

  let remaining_seconds now deadline =
    let delta = Int64.sub deadline now in
    let whole = Int64.div delta billion in
    if Int64.rem delta billion = 0L then whole else Int64.succ whole

  let start stack _clock _time =
    let port = Key_gen.port () in
    if port < 1 || port > 65535 then invalid_arg "porta UDP non valida";
    let initial_names = String.split_on_char ',' (Key_gen.stations ()) in
    let stations =
      List.fold_left
        (fun acc name ->
          if name = "" || not (valid_utf8 name) ||
             String.exists whitespace name then
            invalid_arg "nome di postazione non valido";
          if Names.mem name acc then invalid_arg "postazione duplicata";
          Names.add name { booking = None } acc)
        Names.empty initial_names
    in
    let bookings = Hashtbl.create 32 in
    let next_id = ref (Some 1L) in
    let changed = Lwt_condition.create () in
    let notify () = Lwt_condition.broadcast changed () in
    let expire now =
      Names.iter
        (fun _ station ->
          match station.booking with
          | Some b when b.deadline <= now ->
              station.booking <- None;
              Hashtbl.remove bookings b.id
          | _ -> ())
        stations
    in
    let nearest_deadline () =
      Names.fold
        (fun _ station nearest ->
          match station.booking, nearest with
          | None, _ -> nearest
          | Some b, None -> Some b.deadline
          | Some b, Some deadline -> Some (Int64.min b.deadline deadline))
        stations None
    in
    let rec expiration_loop () =
      let now = Clock.elapsed_ns () in
      expire now;
      let wait =
        match nearest_deadline () with
        | None -> Lwt_condition.wait changed
        | Some deadline ->
            Lwt.pick [
              Time.sleep_ns (Int64.sub deadline now);
              Lwt_condition.wait changed;
            ]
      in
      wait >>= expiration_loop
    in
    let handle text =
      (* No Lwt suspension occurs during expiration or state updates. *)
      let now = Clock.elapsed_ns () in
      expire now;
      if not (valid_utf8 text) then "ERRORE datagramma UTF-8 non valido"
      else
        match words text with
        | ["LISTA"] ->
            let lines =
              Names.bindings stations
              |> List.map (fun (name, station) ->
                     match station.booking with
                     | None -> name ^ " libero"
                     | Some b ->
                         Printf.sprintf "%s occupato %s %s %Ld"
                           name b.id b.client
                           (remaining_seconds now b.deadline))
            in
            String.concat "\n" ("OK LISTA" :: lines)
        | ["PRENOTA"; name; client; duration] ->
            begin match Names.find_opt name stations with
            | None -> "ERRORE postazione inesistente"
            | Some station ->
                begin match positive_decimal duration with
                | None -> "ERRORE durata non interpretabile: usare secondi interi positivi"
                | Some seconds ->
                    let maximum = Int64.div (Int64.sub Int64.max_int now) billion in
                    if seconds > maximum then "ERRORE durata troppo grande"
                    else
                      match station.booking with
                      | Some _ -> "ERRORE postazione gia occupata"
                      | None ->
                          match !next_id with
                          | None -> "ERRORE identificativi esauriti"
                          | Some id_number ->
                              let id = Int64.to_string id_number in
                              let deadline =
                                Int64.add now (Int64.mul seconds billion)
                              in
                              station.booking <- Some { id; client; deadline };
                              Hashtbl.add bookings id station;
                              next_id :=
                                (if id_number = Int64.max_int then None
                                 else Some (Int64.succ id_number));
                              notify ();
                              Printf.sprintf "OK PRENOTA %s %s %s %Ld"
                                id name client seconds
                end
            end
        | ["RILASCIA"; id] ->
            begin match Hashtbl.find_opt bookings id with
            | None -> "ERRORE identificativo inesistente"
            | Some station ->
                station.booking <- None;
                Hashtbl.remove bookings id;
                notify ();
                "OK RILASCIA " ^ id
            end
        | _ -> "ERRORE comando non riconosciuto o argomenti non validi"
    in
    let udp = Stack.udp stack in
    Stack.UDP.listen udp ~port
      (fun ~src ~dst:_ ~src_port payload ->
        let response = handle (Cstruct.to_string payload) in
        Stack.UDP.write udp ~src_port:port ~dst:src ~dst_port:src_port
          (Cstruct.of_string response)
        >|= function
        | Ok () -> ()
        | Error error ->
            Format.eprintf "Invio UDP fallito: %a@." Stack.UDP.pp_error error);
    Lwt.join [Stack.listen stack; expiration_loop ()]
end
