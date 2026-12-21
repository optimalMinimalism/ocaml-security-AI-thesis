open Lwt.Infix

module Main
    (Stack : Mirage_stack.V4V6)
    (Time : Mirage_time.S)
    (Clock : Mirage_clock.MCLOCK) = struct
  module UDP = Stack.UDP

  type aggregate = {
    mutable count : int;
    mutable sum : float;
    mutable mean : float;
    mutable minimum : float;
    mutable maximum : float;
  }

  type settings = {
    listen_port : int;
    window_ns : int64;
    collector : Ipaddr.V4.t;
    collector_port : int;
  }

  let usage () =
    invalid_arg
      "usage: unikernel -- <listen-port> <window-ms> <collector-ipv4> <collector-port>"

  let parse_port s =
    match int_of_string_opt s with
    | Some n when n >= 1 && n <= 65535 -> n
    | _ -> usage ()

  let settings () =
    (* Mirage's Unix launcher may pass its own arguments before [--]. *)
    let args = Array.to_list Sys.argv in
    let rec after_separator = function
      | [] -> None
      | "--" :: rest -> Some rest
      | _ :: rest -> after_separator rest
    in
    let positional =
      match after_separator args with
      | Some xs -> xs
      | None -> (match args with [] -> [] | _ :: xs -> xs)
    in
    match positional with
    | [listen; window; address; port] ->
        let window_ms = match Int64.of_string_opt window with
          | Some n when Int64.compare n 0L > 0 &&
                        Int64.compare n (Int64.div Int64.max_int 1_000_000L) <= 0 -> n
          | _ -> usage ()
        in
        let collector = match Ipaddr.V4.of_string address with
          | Ok ip -> ip
          | Error _ -> usage ()
        in
        { listen_port = parse_port listen;
          window_ns = Int64.mul window_ms 1_000_000L;
          collector;
          collector_port = parse_port port }
    | _ -> usage ()

  let valid_name s =
    let valid = function
      | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '-' | '_' -> true
      | _ -> false
    in
    String.length s > 0 && String.for_all valid s

  (* Decimal grammar: optional sign, digits with an optional decimal point,
     or a decimal point followed by digits; an exponent is also allowed. *)
  let valid_decimal s =
    let len = String.length s in
    let i = ref 0 in
    let sign () =
      if !i < len && (s.[!i] = '+' || s.[!i] = '-') then incr i
    in
    let digits () =
      let start = !i in
      while !i < len && s.[!i] >= '0' && s.[!i] <= '9' do incr i done;
      !i - start
    in
    sign ();
    let before = digits () in
    let after =
      if !i < len && s.[!i] = '.' then (incr i; digits ()) else 0
    in
    if before + after = 0 then false
    else begin
      let exponent_ok =
        if !i < len && (s.[!i] = 'e' || s.[!i] = 'E') then begin
          incr i; sign (); digits () > 0
        end else true
      in
      exponent_ok && !i = len
    end

  let parse_measurement data =
    let text = Cstruct.to_string data in
    match String.index_opt text '=' with
    | None -> None
    | Some pos ->
        let name = String.sub text 0 pos in
        let value = String.sub text (pos + 1) (String.length text - pos - 1) in
        if not (valid_name name && valid_decimal value) then None
        else match float_of_string_opt value with
          | Some x when Float.is_finite x -> Some (name, x)
          | _ -> None

  let start stack _time _clock =
    let cfg = settings () in
    let udp = Stack.udp stack in
    let origin = Clock.elapsed_ns () in
    let current_window = ref 0L in
    let metrics = Hashtbl.create 32 in
    (* Sending is serialized independently of reception and window rotation. *)
    let send_tail = ref Lwt.return_unit in
    let enqueue window entries =
      let send_one (name, a) =
        let json = `Assoc [
          "window", `Intlit (Int64.to_string window);
          "name", `String name;
          "count", `Int a.count;
          "mean", `Float a.mean;
          "min", `Float a.minimum;
          "max", `Float a.maximum;
        ] in
        let payload = Cstruct.of_string (Yojson.Safe.to_string json) in
        Lwt.catch
          (fun () ->
             UDP.write udp ~dst:(Ipaddr.V4 cfg.collector)
               ~dst_port:cfg.collector_port payload >|= fun _ -> ())
          (fun _ -> Lwt.return_unit)
      in
      let previous = !send_tail in
      let next = previous >>= fun () -> Lwt_list.iter_s send_one entries in
      send_tail := next;
      Lwt.async (fun () -> next)
    in
    let index_at now =
      let elapsed = Int64.sub now origin in
      if Int64.compare elapsed 0L < 0 then 0L
      else Int64.div elapsed cfg.window_ns
    in
    let advance now =
      let target = index_at now in
      if Int64.compare target !current_window > 0 then begin
        let entries = Hashtbl.fold (fun name a acc -> (name, a) :: acc) metrics [] in
        Hashtbl.clear metrics;
        if entries <> [] then enqueue !current_window entries;
        current_window := target
      end
    in
    let receive ~src:_ ~dst:_ ~src_port:_ data =
      (* Capture time before parsing; no Lwt yield occurs before the update. *)
      let received = Clock.elapsed_ns () in
      advance received;
      (match parse_measurement data with
       | None -> ()
       | Some (name, value) ->
           match Hashtbl.find_opt metrics name with
           | None ->
               Hashtbl.add metrics name
                 { count = 1; sum = value; mean = value;
                   minimum = value; maximum = value }
           | Some a ->
               if a.count < max_int then begin
                 let n = a.count + 1 in
                 a.sum <- a.sum +. value;
                 (* The weighted form avoids overflowing an intermediate sum
                    or subtraction even when finite inputs have opposite signs. *)
                 let nf = float_of_int n in
                 a.mean <- a.mean *. (float_of_int a.count /. nf) +. value /. nf;
                 a.count <- n;
                 a.minimum <- min a.minimum value;
                 a.maximum <- max a.maximum value
               end);
      Lwt.return_unit
    in
    UDP.listen udp ~port:cfg.listen_port receive;
    let rec timer () =
      let now = Clock.elapsed_ns () in
      advance now;
      let elapsed = Int64.sub now origin in
      let remainder =
        if Int64.compare elapsed 0L < 0 then 0L
        else Int64.rem elapsed cfg.window_ns
      in
      let delay = Int64.sub cfg.window_ns remainder in
      Time.sleep_ns delay >>= timer
    in
    Lwt.join [Stack.listen stack; timer ()]
end
