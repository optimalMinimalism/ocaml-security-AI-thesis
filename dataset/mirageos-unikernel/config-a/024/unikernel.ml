open Lwt.Infix

module Sntp = struct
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

  module Make (S : Mirage_stack.V4) (Clock : Mirage_clock.PCLOCK) = struct
    type t = {
      stack : S.t;
      port : int;
      config : config;
      mutable requests_received : int64;
      mutable responses_sent : int64;
      mutable packets_ignored : int64;
    }

    let stats (t : t) : stats = {
      requests_received = t.requests_received;
      responses_sent = t.responses_sent;
      packets_ignored = t.packets_ignored;
    }

    let picoseconds_per_second = 1_000_000_000_000L
    let seconds_per_day = 86_400L
    let epoch_offset = 2_208_988_800L

    (* Binary long division computes floor(ps * 2^32 / 10^12)
       without overflowing an int64 or discarding clock precision. *)
    let fraction_of_picoseconds ps =
      let rec loop bits remainder quotient =
        if bits = 0 then quotient
        else
          let doubled = Int64.mul remainder 2L in
          let quotient = Int64.shift_left quotient 1 in
          if Int64.compare doubled picoseconds_per_second >= 0 then
            loop (bits - 1)
              (Int64.sub doubled picoseconds_per_second)
              (Int64.logor quotient 1L)
          else loop (bits - 1) doubled quotient
      in
      loop 32 ps 0L

    let timestamp () =
      let days, ps = Clock.now_d_ps () in
      (* Days since 1970-01-01: [2020-01-01, 2036-01-01). *)
      if days < 18_262 || days >= 24_106
         || Int64.compare ps 0L < 0
         || Int64.compare ps 86_400_000_000_000_000L >= 0
      then None
      else
        let whole_seconds = Int64.div ps picoseconds_per_second in
        let remainder = Int64.rem ps picoseconds_per_second in
        let seconds =
          Int64.add epoch_offset
            (Int64.add
               (Int64.mul (Int64.of_int days) seconds_per_day)
               whole_seconds)
        in
        Some (Int64.to_int32 seconds,
              Int64.to_int32 (fraction_of_picoseconds remainder))

    let put_timestamp packet offset (seconds, fraction) =
      Cstruct.BE.set_uint32 packet offset seconds;
      Cstruct.BE.set_uint32 packet (offset + 4) fraction

    let ignore_packet t =
      t.packets_ignored <- Int64.succ t.packets_ignored;
      Lwt.return_unit

    let handle t ~src ~dst:_ ~src_port request =
      t.requests_received <- Int64.succ t.requests_received;
      if Cstruct.length request < 48 then ignore_packet t
      else
        let flags = Cstruct.get_uint8 request 0 in
        let version = (flags lsr 3) land 7 in
        let mode = flags land 7 in
        if version <> 4 || mode <> 3 then ignore_packet t
        else
          match timestamp () with
          | None -> ignore_packet t
          | Some receive ->
              let response = Cstruct.create 48 in
              Cstruct.memset response 0;
              (* LI = 0, VN = 4, mode = 4 (server). *)
              Cstruct.set_uint8 response 0 0x24;
              Cstruct.set_uint8 response 1 t.config.stratum;
              Cstruct.set_uint8 response 2 (Cstruct.get_uint8 request 2);
              Cstruct.set_uint8 response 3 (t.config.precision land 0xff);
              Cstruct.blit_from_string t.config.reference_id 0 response 12 4;
              put_timestamp response 16 receive;
              Cstruct.blit request 40 response 24 8;
              put_timestamp response 32 receive;
              match timestamp () with
              | None -> ignore_packet t
              | Some transmit ->
                  put_timestamp response 40 transmit;
                  S.UDP.write (S.udp t.stack) ~src_port:t.port
                    ~dst:src ~dst_port:src_port response
                  >>= function
                  | Ok () ->
                      t.responses_sent <- Int64.succ t.responses_sent;
                      Lwt.return_unit
                  | Error _ -> Lwt.return_unit

    (* Registers the listener. The caller must run S.listen afterwards. *)
    let start ?(port = 123) ~config stack =
      if port < 1 || port > 65_535 then
        invalid_arg "SNTP: port must be between 1 and 65535";
      if config.stratum < 1 || config.stratum > 15 then
        invalid_arg "SNTP: stratum must be between 1 and 15";
      if config.precision < -128 || config.precision > 127 then
        invalid_arg "SNTP: precision must fit a signed byte";
      if String.length config.reference_id <> 4 then
        invalid_arg "SNTP: reference_id must contain exactly four bytes";
      let t = {
        stack; port; config;
        requests_received = 0L;
        responses_sent = 0L;
        packets_ignored = 0L;
      } in
      S.UDP.listen (S.udp stack) ~port (handle t);
      t
  end
end

module Main (S : Mirage_stack.V4) (Clock : Mirage_clock.PCLOCK) = struct
  module Server = Sntp.Make (S) (Clock)

  (* Accessible to other code in this functor as Server.stats service. *)
  let service : Server.t option ref = ref None

  let start stack _clock =
    let config : Sntp.config = {
      stratum = 2;
      precision = -20;
      reference_id = "LOCL";
    } in
    (* Use an unprivileged port for the Unix example.
       Omitting ~port selects the component's default port, 123. *)
    let server = Server.start ~port:8123 ~config stack in
    service := Some server;
    let snapshot = Server.stats server in
    Printf.printf "SNTP listening on UDP 8123; received=%Ld\n%!"
      snapshot.requests_received;
    S.listen stack
end
