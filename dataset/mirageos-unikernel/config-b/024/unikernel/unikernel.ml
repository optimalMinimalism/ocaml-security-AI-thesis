open Lwt.Infix

module Main
    (Stack : Mirage_stack.V4V6)
    (Clock : Mirage_clock.PCLOCK) = struct
  (* MirageOS 4 configurations normally construct a dual-stack device.
     This adapter exposes only its IPv4 traffic to the SNTP engine. *)
  module IPv4_transport = struct
    type t = Stack.t
    type address = Ipaddr.V4.t

    let listen stack ~port callback =
      Stack.UDP.listen (Stack.udp stack) ~port
        (fun ~src ~dst:_ ~src_port packet ->
          match src with
          | Ipaddr.V4 src -> callback ~src ~src_port packet
          | Ipaddr.V6 _ -> Lwt.return_unit)

    let send stack ~src_port ~dst ~dst_port packet =
      Stack.UDP.write (Stack.udp stack) ~src_port
        ~dst:(Ipaddr.V4 dst) ~dst_port packet
      >|= function Ok () -> true | Error _ -> false
  end

  module Server = Sntp_responder.Make_transport (IPv4_transport) (Clock)

  let start stack _clock =
    let config : Sntp_responder.config = {
      stratum = 2;
      precision = -20;
      reference_id = "LOCL";
    } in
    let service = Server.start ~port:123 ~config stack in
    let snapshot = Server.stats service in
    Logs.info (fun m ->
      m "SNTP IPv4 :123; ricevuti=%Ld inviati=%Ld ignorati=%Ld"
        snapshot.requests_received snapshot.responses_sent
        snapshot.packets_ignored);
    Stack.listen stack
end
