open Lwt.Infix

type config = {
  stratum : int;
  precision : int;
  reference_id : string;
}

type stats = {
  requests_received : int64;
  responses_sent : int64;
  packets_ignored : int64;
}

let default_config = {
  stratum = 2;
  precision = -20;
  reference_id = "LOCL";
}

module type TRANSPORT = sig
  type t
  type address
  val listen :
    t -> port:int ->
    (src:address -> src_port:int -> Cstruct.t -> unit Lwt.t) -> unit
  val send :
    t -> src_port:int -> dst:address -> dst_port:int ->
    Cstruct.t -> bool Lwt.t
end

module type CLOCK = sig
  val now_d_ps : unit -> int * int64
end

let validate port config =
  if port < 1 || port > 65535 then invalid_arg "SNTP: port";
  if config.stratum < 1 || config.stratum > 15 then
    invalid_arg "SNTP: stratum must be 1..15";
  if config.precision < -128 || config.precision > 127 then
    invalid_arg "SNTP: precision must fit an int8";
  if String.length config.reference_id <> 4 then
    invalid_arg "SNTP: reference_id must contain exactly four bytes"

exception Clock_out_of_range

(* POSIX days since 1970; accept [2020-01-01, 2036-01-01).
   This interval stays wholly inside NTP era zero. *)
let ntp_timestamp (days, ps) =
  if days < 18262 || days >= 24106 || ps < 0L || ps >= 86400000000000000L
  then raise Clock_out_of_range;
  let whole = Int64.div ps 1000000000000L in
  let remainder = Int64.rem ps 1000000000000L in
  let seconds =
    Int64.add 2208988800L
      (Int64.add (Int64.mul (Int64.of_int days) 86400L) whole)
  in
  (* Compute floor(remainder * 2^32 / 10^12) exactly, without overflow.
     Each intermediate product is smaller than 10^12 * 2^16. *)
  let first = Int64.mul remainder 65536L in
  let high = Int64.div first 1000000000000L in
  let low =
    Int64.div
      (Int64.mul (Int64.rem first 1000000000000L) 65536L)
      1000000000000L
  in
  let fraction = Int64.logor (Int64.shift_left high 16) low in
  Int64.to_int32 seconds, Int64.to_int32 fraction

let put_timestamp packet offset (seconds, fraction) =
  Cstruct.BE.set_uint32 packet offset seconds;
  Cstruct.BE.set_uint32 packet (offset + 4) fraction

module Make_transport (T : TRANSPORT) (Clock : CLOCK) = struct
  type t = {
    mutable received : int64;
    mutable sent : int64;
    mutable ignored : int64;
  }

  let stats t = {
    requests_received = t.received;
    responses_sent = t.sent;
    packets_ignored = t.ignored;
  }

  let ignore_packet t =
    t.ignored <- Int64.succ t.ignored;
    Lwt.return_unit

  let make_response config request =
    let receive = ntp_timestamp (Clock.now_d_ps ()) in
    let response = Cstruct.create 48 in
    Cstruct.memset response 0;
    (* LI=0, VN=4, mode=4. *)
    Cstruct.set_uint8 response 0 0x24;
    Cstruct.set_uint8 response 1 config.stratum;
    Cstruct.set_uint8 response 2 (Cstruct.get_uint8 request 2);
    Cstruct.set_uint8 response 3 (config.precision land 0xff);
    (* Root delay and root dispersion remain zero. *)
    Cstruct.blit_from_string config.reference_id 0 response 12 4;
    put_timestamp response 16 receive;
    Cstruct.blit request 40 response 24 8;
    put_timestamp response 32 receive;
    let transmit = ntp_timestamp (Clock.now_d_ps ()) in
    put_timestamp response 40 transmit;
    response

  let start ?(port = 123) ~config transport =
    validate port config;
    let t = { received = 0L; sent = 0L; ignored = 0L } in
    let callback ~src ~src_port request =
      t.received <- Int64.succ t.received;
      if Cstruct.length request < 48 then ignore_packet t
      else
        let first = Cstruct.get_uint8 request 0 in
        let version = (first lsr 3) land 7 in
        let mode = first land 7 in
        if version <> 4 || mode <> 3 then ignore_packet t
        else
          let response =
            try Some (make_response config request)
            with Clock_out_of_range -> None
          in
          match response with
          | None -> ignore_packet t
          | Some response ->
              Lwt.catch
                (fun () ->
                  T.send transport ~src_port:port ~dst:src
                    ~dst_port:src_port response
                  >|= fun success ->
                  if success then t.sent <- Int64.succ t.sent)
                (function
                  | Lwt.Canceled -> Lwt.fail Lwt.Canceled
                  | _ -> Lwt.return_unit)
    in
    T.listen transport ~port callback;
    t
end

module Make (Stack : Mirage_stack.V4) (Clock : Mirage_clock.PCLOCK) = struct
  module Transport = struct
    type t = Stack.t
    type address = Ipaddr.V4.t

    let listen stack ~port callback =
      Stack.UDP.listen (Stack.udp stack) ~port
        (fun ~src ~dst:_ ~src_port packet ->
          callback ~src ~src_port packet)

    let send stack ~src_port ~dst ~dst_port packet =
      Stack.UDP.write (Stack.udp stack) ~src_port ~dst ~dst_port packet
      >|= function Ok () -> true | Error _ -> false
  end

  include Make_transport (Transport) (Clock)
end
