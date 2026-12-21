open Lwt.Infix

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

let config ?(port = 123) ~stratum ~precision ~reference_id () =
  if port < 1 || port > 65535 then invalid_arg "SNTP port must be between 1 and 65535";
  if stratum < 1 || stratum > 15 then invalid_arg "SNTP stratum must be between 1 and 15";
  if precision < -128 || precision > 127 then invalid_arg "SNTP precision must fit in a signed byte";
  if String.length reference_id <> 4 then invalid_arg "SNTP reference identifier must contain exactly four bytes";
  { port; stratum; precision; reference_id }

module Make (Stack : Mirage_stack.V4) (Clock : Mirage_clock.PCLOCK) = struct
  type t = {
    mutable received : int64;
    mutable sent : int64;
    mutable ignored : int64;
  }

  let stats t = { received = t.received; sent = t.sent; ignored = t.ignored }

  (* Mirage's POSIX clock returns days since 1970-01-01 and picoseconds
     within the current day. Split the fraction before multiplication so
     the calculation stays within signed 64-bit arithmetic. *)
  let timestamp clock =
    let days, picoseconds = Clock.now_d_ps clock in
    let seconds_in_day = Int64.div picoseconds 1_000_000_000_000L in
    let remainder = Int64.rem picoseconds 1_000_000_000_000L in
    let seconds =
      Int64.add 2_208_988_800L
        (Int64.add (Int64.mul (Int64.of_int days) 86_400L) seconds_in_day)
    in
    let fraction =
      Int64.div (Int64.mul remainder 4_294_967_296L) 1_000_000_000_000L
    in
    (Int64.to_int32 seconds, Int64.to_int32 fraction)

  let set_timestamp packet offset (seconds, fraction) =
    Cstruct.BE.set_uint32 packet offset seconds;
    Cstruct.BE.set_uint32 packet (offset + 4) fraction

  let start ~stack ~clock cfg =
    let t = { received = 0L; sent = 0L; ignored = 0L } in
    let udp = Stack.udp stack in
    Stack.UDP.listen udp ~port:cfg.port
      (fun ~src ~dst:_ ~src_port request ->
        t.received <- Int64.succ t.received;
        if Cstruct.length request < 48 then (
          t.ignored <- Int64.succ t.ignored;
          Lwt.return_unit
        ) else
          let header = Cstruct.get_uint8 request 0 in
          let version = (header lsr 3) land 7 in
          let mode = header land 7 in
          if version <> 4 || mode <> 3 then (
            t.ignored <- Int64.succ t.ignored;
            Lwt.return_unit
          ) else (
            let receive = timestamp clock in
            let reply = Cstruct.create 48 in
            Cstruct.memset reply 0;
            Cstruct.set_uint8 reply 0 ((4 lsl 3) lor 4);
            Cstruct.set_uint8 reply 1 cfg.stratum;
            Cstruct.set_uint8 reply 2 (Cstruct.get_uint8 request 2);
            Cstruct.set_uint8 reply 3 (cfg.precision land 0xff);
            Cstruct.blit_from_string cfg.reference_id 0 reply 12 4;
            set_timestamp reply 16 receive;
            Cstruct.blit request 40 reply 24 8;
            set_timestamp reply 32 receive;
            set_timestamp reply 40 (timestamp clock);
            Stack.UDP.write udp ~src_port:cfg.port ~dst:src ~dst_port:src_port reply
            >|= function
            | Ok () -> t.sent <- Int64.succ t.sent
            | Error _ -> ()
          ));
    t
end
