open Lwt.Infix

module Schedule = struct
  type slot = {
    id : string;
    day : int;
    start_minute : int;
    end_minute : int;
    priority : int;
    text : string;
  }

  type screen = {
    id : string;
    offset : int;
    default : string;
    slots : slot list;
  }

  let invalid message = invalid_arg ("palinsesto.json: " ^ message)

  let object_fields expected = function
    | `Assoc fields ->
        let names = List.map fst fields in
        if List.sort String.compare names <> List.sort String.compare expected then
          invalid ("campi attesi: " ^ String.concat ", " expected);
        fields
    | _ -> invalid "atteso un oggetto"

  let field fields name = List.assoc name fields
  let string = function `String s -> s | _ -> invalid "attesa una stringa"
  let integer = function `Int n -> n | _ -> invalid "atteso un intero rappresentabile in OCaml"
  let array = function `List xs -> xs | _ -> invalid "atteso un array"

  let identifier json =
    let s = string json in
    if s = "" then invalid "identificativo vuoto";
    s

  let minute json =
    let s = string json in
    let digit i = s.[i] >= '0' && s.[i] <= '9' in
    if String.length s <> 5 then invalid "ora attesa nel formato HH:MM";
    if s.[2] <> ':' || not (digit 0 && digit 1 && digit 3 && digit 4) then
      invalid "ora attesa nel formato HH:MM";
    let h = int_of_string (String.sub s 0 2) in
    let m = int_of_string (String.sub s 3 2) in
    if h > 23 || m > 59 then invalid "ora fuori intervallo";
    h * 60 + m

  let unique kind ids =
    let seen = Hashtbl.create 16 in
    List.iter (fun id ->
      if Hashtbl.mem seen id then invalid (kind ^ " duplicato: " ^ id);
      Hashtbl.add seen id ()) ids

  let parse_slot json =
    let f = object_fields ["id"; "giorno"; "inizio"; "fine"; "priorita"; "contenuto"] json in
    let day = integer (field f "giorno") in
    if day < 1 || day > 7 then invalid "giorno ISO fuori intervallo 1..7";
    {
      id = identifier (field f "id");
      day;
      start_minute = minute (field f "inizio");
      end_minute = minute (field f "fine");
      priority = integer (field f "priorita");
      text = string (field f "contenuto");
    }

  let parse_screen json =
    let f = object_fields ["id"; "scostamento_utc_minuti"; "predefinito"; "fasce"] json in
    let offset = integer (field f "scostamento_utc_minuti") in
    if offset < -1439 || offset > 1439 then invalid "scostamento UTC fuori intervallo -1439..1439";
    let slots = List.map parse_slot (array (field f "fasce")) in
    unique "identificativo fascia" (List.map (fun (s : slot) -> s.id) slots);
    {
      id = identifier (field f "id");
      offset;
      default = string (field f "predefinito");
      slots;
    }

  let load text =
    let json = Yojson.Basic.from_string text in
    let f = object_fields ["schermi"] json in
    let screens = List.map parse_screen (array (field f "schermi")) in
    unique "identificativo schermo" (List.map (fun (s : screen) -> s.id) screens);
    screens

  (* Ptime normalizza la frazione di giorno nell'intervallo [0, 86400).
     Il calcolo aritmetico evita overflow del calendario ai limiti di Ptime. *)
  let local_day_second instant offset =
    let days, picoseconds = Ptime.Span.to_d_ps (Ptime.to_span instant) in
    let seconds = Int64.to_int (Int64.div picoseconds 1_000_000_000_000L) + offset * 60 in
    let day_delta, second =
      if seconds < 0 then (-1, seconds + 86400)
      else if seconds >= 86400 then (1, seconds - 86400)
      else (0, seconds)
    in
    let weekday = (((days + day_delta + 3) mod 7 + 7) mod 7) + 1 in
    weekday, second

  let active weekday second (slot : slot) =
    let start = slot.start_minute * 60 and finish = slot.end_minute * 60 in
    if start = finish then false
    else if start < finish then
      weekday = slot.day && second >= start && second < finish
    else
      (weekday = slot.day && second >= start)
      || (weekday = (slot.day mod 7) + 1 && second < finish)

  let select screen instant =
    let weekday, second = local_day_second instant screen.offset in
    List.fold_left (fun best slot ->
      if not (active weekday second slot) then best
      else match best with
        | None -> Some slot
        | Some previous ->
            if slot.priority > previous.priority
               || (slot.priority = previous.priority && String.compare slot.id previous.id < 0)
            then Some slot else best) None screen.slots

  let render screen instant =
    let selected = select screen instant in
    let text, slot_id = match selected with
      | None -> screen.default, `Null
      | Some slot -> slot.text, `String slot.id
    in
    `Assoc [
      "id", `String screen.id;
      "contenuto", `String text;
      "istante", `String (Ptime.to_rfc3339 ~frac_s:12 ~tz_offset_s:0 instant);
      "fascia", slot_id;
    ]

  let parse_instant text =
    match Ptime.of_rfc3339 ~strict:true text with
    | Ok (instant, Some _, consumed) when consumed = String.length text -> Some instant
    | _ -> None
end

module Main
    (KV : Mirage_kv.RO)
    (Clock : Mirage_clock.PCLOCK)
    (HTTP : Cohttp_lwt.S.Server) = struct
  let now () =
    match Ptime.of_span (Ptime.Span.v (Clock.now_d_ps ())) with
    | Some instant -> instant
    | None -> failwith "Orologio fuori dall'intervallo Ptime"

  let respond ?(extra = []) status json =
    let headers = Cohttp.Header.of_list
      (("content-type", "application/json; charset=utf-8") ::
       ("cache-control", "no-store") :: extra) in
    HTTP.respond_string ~headers ~status ~body:(Yojson.Basic.to_string json) ()

  let error ?extra status message =
    respond ?extra status (`Assoc ["errore", `String message])

  let route screens request =
    if Cohttp.Request.meth request <> `GET then
      error ~extra:["allow", "GET"] `Method_not_allowed "Metodo non consentito"
    else
      let uri = Cohttp.Request.uri request in
      match String.split_on_char '/' (Uri.path uri) with
      | [""; "schermi"] ->
          let instant = now () in
          respond `OK (`Assoc ["schermi", `List (List.map (fun s -> Schedule.render s instant) screens)])
      | [""; "schermi"; encoded_id; action]
        when action = "attuale" || action = "anteprima" ->
          let id = Uri.pct_decode encoded_id in
          begin match List.find_opt (fun (s : Schedule.screen) -> s.id = id) screens with
          | None -> error `Not_found "Schermo assente"
          | Some screen ->
              if action = "attuale" then respond `OK (Schedule.render screen (now ()))
              else
                let values =
                  List.filter (fun (key, _) -> key = "istante") (Uri.query uri)
                in
                begin match values with
                | [(_, [text])] ->
                    begin match Schedule.parse_instant text with
                    | Some instant -> respond `OK (Schedule.render screen instant)
                    | None -> error `Bad_request "Istante RFC3339 non interpretabile"
                    end
                | _ -> error `Bad_request "Specificare esattamente un parametro istante RFC3339"
                end
          end
      | _ -> error `Not_found "Route assente"

  let start kv _clock http =
    KV.get kv (Mirage_kv.Key.v "palinsesto.json") >>= function
    | Error e ->
        Lwt.fail_with (Format.asprintf "Caricamento palinsesto.json: %a" KV.pp_error e)
    | Ok text ->
        let screens = Schedule.load text in
        let callback _connection request body =
          Cohttp_lwt.Body.drain_body body >>= fun () ->
          route screens request
        in
        http (`TCP 8080) (HTTP.make ~callback ())
end
