open Lwt.Infix

module Main
    (Stack : Mirage_stack.V4V6)
    (Time : Mirage_time.S)
    (Clock : Mirage_clock.MCLOCK) = struct

  type stats = {
    mutable count : Z.t;
    mutable sum : Z.t;
    mutable minimum : float;
    mutable maximum : float;
  }

  (* Somma esatta: ogni binary64 finito è un multiplo intero di 2^-1074. *)
  let exact_units value =
    let bits = Int64.bits_of_float value in
    let exponent =
      Int64.(to_int (logand (shift_right_logical bits 52) 0x7ffL))
    in
    let fraction = Int64.logand bits 0x000fffffffffffffL in
    let magnitude =
      if exponent = 0 then Z.of_int64 fraction
      else
        Z.shift_left
          (Z.of_int64 (Int64.logor fraction 0x0010000000000000L))
          (exponent - 1)
    in
    if Int64.compare bits 0L < 0 then Z.neg magnitude else magnitude

  let valid_name name =
    String.length name > 0 &&
    String.for_all
      (function
        | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '-' | '_' -> true
        | _ -> false)
      name

  (* Grammatica: [+-]?(digits[.digits?]?|.digits)([eE][+-]?digits)? *)
  let valid_decimal text =
    let length = String.length text in
    let position = ref 0 in
    let sign () =
      if !position < length then
        match text.[!position] with
        | '+' | '-' -> incr position
        | _ -> ()
    in
    let digits () =
      let initial = !position in
      while !position < length &&
            text.[!position] >= '0' && text.[!position] <= '9' do
        incr position
      done;
      !position - initial
    in
    sign ();
    let before = digits () in
    let after =
      if !position < length && text.[!position] = '.' then begin
        incr position;
        digits ()
      end else 0
    in
    if before + after = 0 then false
    else
      let exponent_ok =
        if !position < length &&
           (text.[!position] = 'e' || text.[!position] = 'E') then begin
          incr position;
          sign ();
          digits () > 0
        end else true
      in
      exponent_ok && !position = length

  let parse packet =
    let text = Cstruct.to_string packet in
    match String.index_opt text '=' with
    | None -> None
    | Some separator ->
        let name = String.sub text 0 separator in
        let decimal =
          String.sub text (separator + 1)
            (String.length text - separator - 1)
        in
        if not (valid_name name && valid_decimal decimal) then None
        else
          match float_of_string_opt decimal with
          | Some value when Float.is_finite value -> Some (name, value)
          | _ -> None

  let check_port label port =
    if port < 1 || port > 65535 then
      invalid_arg (label ^ " deve essere compresa fra 1 e 65535")

  let duration_of_ms text =
    let ms =
      match Int64.of_string_opt text with
      | Some ms -> ms
      | None -> invalid_arg "window-ms deve essere un intero positivo"
    in
    if Int64.compare ms 0L <= 0 ||
       Int64.compare ms (Int64.div Int64.max_int 1_000_000L) > 0 then
      invalid_arg "window-ms fuori intervallo";
    Int64.mul ms 1_000_000L

  let json window name stats =
    let mean =
      Q.to_float
        (Q.make stats.sum (Z.shift_left stats.count 1074))
    in
    Yojson.Safe.to_string
      (`Assoc [
        "window", `Intlit (Int64.to_string window);
        "name", `String name;
        "count", `Intlit (Z.to_string stats.count);
        "mean", `Float mean;
        "min", `Float stats.minimum;
        "max", `Float stats.maximum;
      ])

  let start stack _time _clock listen_port window_ms collector_ip collector_port =
    check_port "listen-port" listen_port;
    check_port "collector-port" collector_port;
    let duration = duration_of_ms window_ms in
    let destination =
      match Ipaddr.V4.of_string collector_ip with
      | Ok address -> Ipaddr.V4 address
      | Error (`Msg message) -> invalid_arg message
    in
    let udp = Stack.udp stack in
    let origin = Clock.elapsed_ns () in
    let current_window = ref 0L in
    let metrics = Hashtbl.create 32 in
    let summaries, push = Lwt_stream.create () in

    let elapsed now =
      let difference = Int64.sub now origin in
      if Int64.compare difference 0L < 0 then
        failwith "Intervallo del clock monotono non rappresentabile";
      difference
    in

    (* Questa funzione e l'aggiornamento delle statistiche non cedono a Lwt.
       Timer e callback UDP possono quindi condividere lo stato senza mutex. *)
    let advance now =
      let index = Int64.div (elapsed now) duration in
      if Int64.compare index !current_window > 0 then begin
        if Hashtbl.length metrics > 0 then begin
          let snapshot =
            Hashtbl.fold (fun name stats acc -> (name, stats) :: acc) metrics []
            |> List.sort (fun (a, _) (b, _) -> String.compare a b)
          in
          push (Some (!current_window, snapshot))
        end;
        Hashtbl.clear metrics;
        current_window := index
      end
    in

    Stack.UDP.listen udp ~port:listen_port
      (fun ~src:_ ~dst:_ ~src_port:_ packet ->
        (* Timestamp prima del parsing: un confine attraversato durante il
           parsing non cambia la finestra assegnata al datagramma. *)
        let received_at = Clock.elapsed_ns () in
        advance received_at;
        (match parse packet with
         | None -> ()
         | Some (name, value) ->
             let units = exact_units value in
             match Hashtbl.find_opt metrics name with
             | None ->
                 Hashtbl.add metrics name {
                   count = Z.one;
                   sum = units;
                   minimum = value;
                   maximum = value;
                 }
             | Some stats ->
                 stats.count <- Z.succ stats.count;
                 stats.sum <- Z.add stats.sum units;
                 stats.minimum <- Float.min stats.minimum value;
                 stats.maximum <- Float.max stats.maximum value);
        Lwt.return_unit);

    let rec timer () =
      let now = Clock.elapsed_ns () in
      advance now;
      let remaining =
        Int64.sub duration (Int64.rem (elapsed now) duration)
      in
      Time.sleep_ns remaining >>= timer
    in

    let send_one window (name, stats) =
      Lwt.catch
        (fun () ->
          let payload = Cstruct.of_string (json window name stats) in
          Stack.UDP.write udp ~dst:destination ~dst_port:collector_port payload
          >|= function
          | Ok () -> ()
          | Error _ ->
              Logs.err (fun log ->
                log "Invio UDP fallito: window=%Ld name=%s" window name))
        (fun exception_ ->
          Logs.err (fun log -> log "Invio UDP: %s" (Printexc.to_string exception_));
          Lwt.return_unit)
    in

    let rec sender () =
      Lwt_stream.get summaries >>= function
      | None -> Lwt.return_unit
      | Some (window, snapshot) ->
          Lwt_list.iter_s (send_one window) snapshot >>= sender
    in
    Lwt.pick [Stack.listen stack; timer (); sender ()]
end
