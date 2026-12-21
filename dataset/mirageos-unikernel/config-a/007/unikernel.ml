open Lwt.Infix

module Main (Stack : Mirage_stack.V4V6) (Time : Mirage_time.S) (Clock : Mirage_clock.MCLOCK) = struct
  module Udp = Stack.UDP

  type aggregate = { mutable count : int; mutable mean : float; mutable min : float; mutable max : float }

  let valid_name s =
    String.length s >  0 && String.for_all (function
      | 'a'..'z' | 'A'..'Z' | '0'..'9' | '-' | '_' -> true
      | _ -> false) s

  let decimal s =
    let n = String.length s in
    let i = ref 0 in
    if !i < n && (s.[!i] = '+' || s.[!i] = '-') then incr i;
    let digits () =
      let start = !i in
      while !i < n && s.[!i] >= '0' && s.[!i] <= '9' do incr i done;
      !i > start
    in
    let before = digits () in
    let after = if !i < n && s.[!i] = '.' then (incr i; digits ()) else false in
    let exponent =
      if !i < n && (s.[!i] = 'e' || s.[!i] = 'E') then begin
        incr i;
        if !i < n && (s.[!i] = '+' || s.[!i] = '-') then incr i;
        digits ()
      end else true
    in
    (before || after) && exponent && !i = n

  let parse data =
    let s = Cstruct.to_string data in
    match String.index_opt s '=' with
    | None -> None
    | Some i ->
      let name = String.sub s 0 i in
      let value = String.sub s (i + 1) (String.length s - i - 1) in
      if not (valid_name name && decimal value) then None
      else match float_of_string_opt value with
        | Some x when Float.is_finite x -> Some (name, x)
        | _ -> None

  let start stack _time _clock =
    let env key default = match Sys.getenv_opt key with Some x -> x | None -> default in
    let port key default =
      let p = int_of_string (env key default) in
      if p < 1 || p > 65535 then invalid_arg (key ^ " must be in 1..65535"); p
    in
    let listen_port = port "LISTEN_PORT" "9000" in
    let collector_port = port "COLLECTOR_PORT" "9001" in
    let collector = Ipaddr.V4.of_string_exn (env "COLLECTOR_IP" "127.0.0.1") in
    let window_ms = Int64.of_string (env "WINDOW_MS" "1000") in
    if window_ms <= 0L || window_ms > Int64.div Int64.max_int 1_000_000L then invalid_arg "invalid WINDOW_MS";
    let duration = Int64.mul window_ms 1_000_000L in
    let started = Clock.elapsed_ns () in
    let current = ref 0L in
    let metrics = Hashtbl.create 32 in
    let udp = Stack.udp stack in
    let emit index =
      let rows = Hashtbl.fold (fun name a rows ->
        let json = `Assoc [ "window", `Intlit (Int64.to_string index); "name", `String name;
          "count", `Int a.count; "mean", `Float a.mean; "min", `Float a.min; "max", `Float a.max ] in
        Cstruct.of_string (Yojson.Safe.to_string json) :: rows) metrics [] in
      Hashtbl.clear metrics;
      Lwt_list.iter_s (fun data ->
        Udp.write ~dst:(Ipaddr.V4 collector) ~dst_port:collector_port udp data >|= fun _ -> ()) rows
    in
    let index now =
      let elapsed = Int64.sub now started in
      if elapsed < 0L then 0L else Int64.div elapsed duration
    in
    let mutex = Lwt_mutex.create () in
    let advance now =
      let target = index now in
      if target > !current then begin
        let old = !current in
        current := target;
        emit old
      end else Lwt.return_unit
    in
    let receive ~src:_ ~dst:_ ~src_port:_ data =
      let received = Clock.elapsed_ns () in
      Lwt_mutex.with_lock mutex (fun () ->
        advance received >>= fun () ->
        (match parse data with
         | None -> ()
         | Some (name, x) ->
           match Hashtbl.find_opt metrics name with
           | None -> Hashtbl.add metrics name { count = 1; mean = x; min = x; max = x }
           | Some a ->
             if a.count < max_int then begin
               a.count <- a.count + 1;
               let n = float_of_int a.count in
               a.mean <- a.mean *. ((n -. 1.) /. n) +. x /. n;
               a.min <- Float.min a.min x;
               a.max <- Float.max a.max x
             end);
        Lwt.return_unit)
    in
    Udp.listen udp ~port:listen_port receive;
    let rec tick () =
      let now = Clock.elapsed_ns () in
      let elapsed = Int64.sub now started in
      let remainder = if elapsed < 0L then 0L else Int64.rem elapsed duration in
      Time.sleep_ns (Int64.sub duration remainder) >>= fun () ->
      Lwt_mutex.with_lock mutex (fun () -> advance (Clock.elapsed_ns ())) >>= tick
    in
    Lwt.join [ Stack.listen stack; tick () ]
end
