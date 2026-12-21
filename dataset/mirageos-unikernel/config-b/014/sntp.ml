type stats = {
  received : int64;
  sent : int64;
  ignored : int64;
}

type config = {
  port : int;
  stratum : int;
  precision : int;
  reference_id : string;
}

let default_config = {
  port = 123;
  stratum = 1;
  precision = -20;
  reference_id = "LOCL";
}

module Make (Stack : Mirage_stack.V4) (Clock : Mirage_clock.PCLOCK) = struct
  type t = {
    mutable received : int64;
    mutable sent : int64;
    mutable ignored : int64;
  }

  let stats t = {
    received = t.received;
    sent = t.sent;
    ignored = t.ignored;
  }

  let check_config c =
    if c.port < 1 || c.port > 65535 then invalid_arg "SNTP: invalid port";
    if c.stratum < 1 || c.stratum > 15 then invalid_arg "SNTP: invalid stratum";
    if c.precision < -128 || c.precision > 127 then
      invalid_arg "SNTP: invalid precision";
    if String.length c.reference_id <> 4 then
      invalid_arg "SNTP: reference_id must contain exactly four bytes"

  (* Mirage's clock reports days since 1970 and picoseconds within the day.
     Divide before multiplying so the fraction calculation stays within int64. *)
  let timestamp () =
    let days, ps = Clock.now_d_ps () in
    let ps_per_second = 1_000_000_000_000L in
    let seconds = Int64.add (Int64.mul (Int64.of_int days) 86400L)
        (Int64.div ps ps_per_second) in
    let remainder = Int64.rem ps ps_per_second in
    let fraction = Int64.div
        (Int64.mul (Int64.div remainder 1000L) 4_294_967_296L)
        1_000_000_000L in
    (Int64.add seconds 2_208_988_800L, fraction)

  let put_timestamp buf offset (seconds, fraction) =
    Cstruct.BE.set_uint32 buf offset (Int64.to_int32 seconds);
    Cstruct.BE.set_uint32 buf (offset + 4) (Int64.to_int32 fraction)

  let start ?(config = default_config) stack =
    check_config config;
    let t = { received = 0L; sent = 0L; ignored = 0L } in
    let udp = Stack.udp stack in
    Stack.UDP.listen udp ~port:config.port
      (fun ~src ~dst:_ ~src_port request ->
        t.received <- Int64.succ t.received;
        if Cstruct.length request < 48 ||
           (Cstruct.get_uint8 request 0 lsr 3) land 7 <> 4 ||
           Cstruct.get_uint8 request 0 land 7 <> 3 then begin
          t.ignored <- Int64.succ t.ignored;
          Lwt.return_unit
        end else begin
          let receive = timestamp () in
          let response = Cstruct.create 48 in
          Cstruct.memset response 0;
          Cstruct.set_uint8 response 0 ((4 lsl 3) lor 4);
          Cstruct.set_uint8 response 1 config.stratum;
          Cstruct.set_uint8 response 2 (Cstruct.get_uint8 request 2);
          Cstruct.set_uint8 response 3 (config.precision land 255);
          Cstruct.blit_from_string config.reference_id 0 response 12 4;
          put_timestamp response 16 receive;
          Cstruct.blit request 40 response 24 8;
          put_timestamp response 32 receive;
          put_timestamp response 40 (timestamp ());
          Lwt.bind
            (Stack.UDP.write udp ~src_port:config.port ~dst:src ~dst_port:src_port response)
            (function
              | Ok () -> t.sent <- Int64.succ t.sent; Lwt.return_unit
              | Error _ -> Lwt.return_unit)
        end);
    t
end
