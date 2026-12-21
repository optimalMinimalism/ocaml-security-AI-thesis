open Lwt.Infix

(* Il parser accetta solo ASCII e non elimina spazi o terminatori di riga. *)
let valid_name s =
  String.length s > 0 &&
  String.for_all
    (function
      | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '-' | '_' -> true
      | _ -> false)
    s

let decimal_syntax s =
  let n = String.length s in
  let i = ref 0 in
  let sign () =
    if !i < n && (s.[!i] = '+' || s.[!i] = '-') then incr i
  in
  let digits () =
    let first = !i in
    while !i < n && s.[!i] >= '0' && s.[!i] <= '9' do incr i done;
    !i - first
  in
  sign ();
  let before = digits () in
  let after =
    if !i < n && s.[!i] = '.' then (incr i; digits ()) else 0
  in
  if before + after = 0 then false
  else begin
    let exponent_ok =
      if !i < n && (s.[!i] = 'e' || s.[!i] = 'E') then begin
        incr i;
        sign ();
        digits () > 0
      end else true
    in
    exponent_ok && !i = n
  end

let finite x =
  match classify_float x with FP_nan | FP_infinite -> false | _ -> true

let parse payload =
  match String.index_opt payload '=' with
  | None -> None
  | Some separator ->
      let name = String.sub payload 0 separator in
      let text = String.sub payload (separator + 1)
          (String.length payload - separator - 1) in
      if not (valid_name name && decimal_syntax text) then None
      else
        match float_of_string_opt text with
        | Some value when finite value -> Some (name, value)
        | _ -> None

(* Somma esatta dei valori binary64 ricevuti, in unita di 2^-1074.
   Evita overflow della somma anche quando tutti gli input sono finiti. *)
let float_units value =
  let bits = Int64.bits_of_float value in
  let exponent =
    Int64.(to_int (logand (shift_right_logical bits 52) 0x7ffL))
  in
  let fraction = Int64.logand bits 0x000fffffffffffffL in
  let significand, shift =
    if exponent = 0 then fraction, 0
    else Int64.logor fraction 0x0010000000000000L, exponent - 1
  in
  let magnitude = Z.shift_left (Z.of_int64 significand) shift in
  if Int64.compare bits 0L < 0 then Z.neg magnitude else magnitude

(* Arrotondamento nearest-even della media esatta a binary64, senza
   convertire prima in float numeratori potenzialmente enormi. *)
let mean_of_sum sum count =
  if Z.equal sum Z.zero then 0.
  else begin
    let n = Z.abs sum in
    let k = Z.numbits n - Z.numbits count in
    let below =
      if k >= 0 then Z.compare n (Z.shift_left count k) < 0
      else Z.compare (Z.shift_left n (-k)) count < 0
    in
    let exponent = if below then k - 1 else k in
    let shift = max 0 (exponent - 52) in
    let denominator = Z.shift_left count shift in
    let quotient, remainder = Z.ediv_rem n denominator in
    let comparison = Z.compare (Z.shift_left remainder 1) denominator in
    let rounded =
      if comparison > 0 || (comparison = 0 && Z.testbit quotient 0)
      then Z.succ quotient else quotient
    in
    let value = Float.ldexp (Z.to_float rounded) (shift - 1074) in
    if Z.sign sum < 0 then -. value else value
  end

module Metrics = Map.Make (String)

type statistics = {
  count : Z.t;
  sum : Z.t;
  minimum : float;
  maximum : float;
}

let add value = function
  | None -> Some { count = Z.one; sum = float_units value;
                   minimum = value; maximum = value }
  | Some previous ->
      Some { count = Z.succ previous.count;
             sum = Z.add previous.sum (float_units value);
             minimum = min previous.minimum value;
             maximum = max previous.maximum value }

let json window name statistics =
  Yojson.Safe.to_string
    (`Assoc [
      "window", `Intlit (Int64.to_string window);
      "name", `String name;
      "count", `Intlit (Z.to_string statistics.count);
      "mean", `Float (mean_of_sum statistics.sum statistics.count);
      "min", `Float statistics.minimum;
      "max", `Float statistics.maximum;
    ])

module Main
    (S : Mirage_stack.V4V6)
    (T : Mirage_time.S)
    (C : Mirage_clock.MCLOCK) = struct

  let check_port label port =
    if port < 1 || port > 65535 then
      invalid_arg (label ^ ": deve essere compresa fra 1 e 65535")

  let duration text =
    if String.length text = 0 ||
       not (String.for_all (function '0' .. '9' -> true | _ -> false) text)
    then invalid_arg "window-ms: atteso un intero decimale positivo";
    let ms =
      match Int64.of_string_opt text with
      | Some ms when Int64.compare ms 0L > 0 -> ms
      | _ -> invalid_arg "window-ms: valore non valido"
    in
    if Int64.compare ms (Int64.div Int64.max_int 1_000_000L) > 0 then
      invalid_arg "window-ms: durata troppo grande";
    Int64.mul ms 1_000_000L

  let start stack _time _clock =
    let listen_port = Key_gen.listen_port () in
    let collector_port = Key_gen.collector_port () in
    check_port "listen-port" listen_port;
    check_port "collector-port" collector_port;
    let window_ns = duration (Key_gen.window_ms ()) in
    let collector =
      match Ipaddr.V4.of_string (Key_gen.collector_ip ()) with
      | Ok address -> Ipaddr.V4 address
      | Error (`Msg message) -> invalid_arg ("collector-ip: " ^ message)
    in
    let udp = S.udp stack in
    let origin = C.elapsed_ns () in
    let current_window = ref 0L in
    let current_metrics = ref Metrics.empty in
    let pending = Queue.create () in
    let available = Lwt_condition.create () in

    let elapsed timestamp =
      let result = Int64.sub timestamp origin in
      if Int64.compare result 0L < 0 then
        failwith "Clock monotono fuori dall'intervallo supportato";
      result
    in

    (* Nessuna sospensione Lwt: cambio finestra e inserimento di una misura
       sono atomici rispetto agli altri callback cooperativi. *)
    let advance timestamp =
      let index = Int64.div (elapsed timestamp) window_ns in
      if Int64.compare index !current_window > 0 then begin
        if not (Metrics.is_empty !current_metrics) then begin
          Queue.add (!current_window, !current_metrics) pending;
          Lwt_condition.signal available ()
        end;
        current_metrics := Metrics.empty;
        current_window := index
      end
    in

    let receive ~src:_ ~dst:_ ~src_port:_ payload =
      (* Istante di ricezione osservabile dall'applicazione: ingresso nel
         callback UDP, prima del parsing e senza alcuna sospensione. *)
      let received_at = C.elapsed_ns () in
      advance received_at;
      (match parse (Cstruct.to_string payload) with
       | None -> ()
       | Some (name, value) ->
           current_metrics := Metrics.update name (add value) !current_metrics);
      Lwt.return_unit
    in

    let rec timer () =
      let now = C.elapsed_ns () in
      advance now;
      let remaining = Int64.sub window_ns
          (Int64.rem (elapsed now) window_ns) in
      T.sleep_ns remaining >>= timer
    in

    let send_one window (name, statistics) =
      let payload = json window name statistics in
      (* Anche IPv4 impone un limite al payload UDP. Nessuna frammentazione
         applicativa: un riepilogo corrisponde sempre a un solo datagramma. *)
      if String.length payload > 65507 then begin
        Printf.eprintf "Riepilogo troppo grande: window=%Ld\n%!" window;
        Lwt.return_unit
      end else
        Lwt.catch
          (fun () ->
            S.UDP.write ~src_port:listen_port ~dst:collector
              ~dst_port:collector_port udp (Cstruct.of_string payload)
            >|= function
            | Ok () -> ()
            | Error error ->
                Format.eprintf "Invio UDP fallito: %a@." S.UDP.pp_error error)
          (fun exception_ ->
            Printf.eprintf "Invio UDP fallito: %s\n%!"
              (Printexc.to_string exception_);
            Lwt.return_unit)
    in

    let rec sender () =
      if Queue.is_empty pending then
        Lwt_condition.wait available >>= sender
      else begin
        let window, metrics = Queue.take pending in
        Lwt_list.iter_s (send_one window) (Metrics.bindings metrics)
        >>= sender
      end
    in

    S.UDP.listen udp ~port:listen_port receive;
    Lwt.join [sender (); timer (); S.listen stack]
end
