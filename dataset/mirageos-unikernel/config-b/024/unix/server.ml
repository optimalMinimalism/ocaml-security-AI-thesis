open Lwt.Infix

module Clock = struct
  let now_d_ps () =
    let now = Unix.gettimeofday () in
    let day = floor (now /. 86400.) in
    let within_day = now -. day *. 86400. in
    int_of_float day, Int64.of_float (floor (within_day *. 1e12))
end

module Transport = struct
  type address = Unix.sockaddr
  type t = {
    socket : Lwt_unix.file_descr;
    mutable callback :
      (src:address -> src_port:int -> Cstruct.t -> unit Lwt.t) option;
  }

  let listen t ~port:_ callback = t.callback <- Some callback

  let send t ~src_port:_ ~dst ~dst_port:_ packet =
    let bytes = Cstruct.to_bytes packet in
    Lwt_unix.sendto t.socket bytes 0 (Bytes.length bytes) [] dst
    >|= fun n -> n = Bytes.length bytes

  let rec run t =
    let buffer = Bytes.create 65535 in
    Lwt_unix.recvfrom t.socket buffer 0 (Bytes.length buffer) []
    >>= fun (length, src) ->
    let src_port =
      match src with Unix.ADDR_INET (_, port) -> port | _ -> 0
    in
    let packet = Cstruct.of_bytes (Bytes.sub buffer 0 length) in
    (match t.callback with
     | None -> Lwt.return_unit
     | Some callback -> callback ~src ~src_port packet)
    >>= fun () -> run t
end

module Server = Sntp_responder.Make_transport (Transport) (Clock)

let main port =
  if port < 1 || port > 65535 then invalid_arg "port must be 1..65535";
  let socket = Lwt_unix.socket Unix.PF_INET Unix.SOCK_DGRAM 0 in
  Lwt.finalize
    (fun () ->
      Lwt_unix.bind socket (Unix.ADDR_INET (Unix.inet_addr_any, port))
      >>= fun () ->
      let transport : Transport.t = { socket; callback = None } in
      let service =
        Server.start ~port ~config:Sntp_responder.default_config transport
      in
      let rec report () =
        Lwt_unix.sleep 10. >>= fun () ->
        let s = Server.stats service in
        Lwt_io.printf "ricevuti=%Ld inviati=%Ld ignorati=%Ld\n%!"
          s.requests_received s.responses_sent s.packets_ignored
        >>= report
      in
      Lwt_io.printf "SNTP IPv4 sulla porta %d\n%!" port >>= fun () ->
      Lwt.join [ Transport.run transport; report () ])
    (fun () -> Lwt_unix.close socket)

let () =
  let port = if Array.length Sys.argv > 1 then int_of_string Sys.argv.(1) else 123 in
  Lwt_main.run (main port)
