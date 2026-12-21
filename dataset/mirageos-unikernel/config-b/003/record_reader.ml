open Lwt.Infix

module Make (B : Mirage_block.S) = struct
  type record = {
    timestamp_ms : int64;
    code : int32;
    value : float;
  }

  type t = {
    block : B.t;
    sector_size : int;
    capacity : Z.t;
    total : int;
  }

  type page = {
    total : int;
    records : record list;
    next_offset : int option;
  }

  let protect f =
    Lwt.catch f (fun exn ->
      Lwt.return (Error (Printexc.to_string exn)))

  (* All byte-address arithmetic uses arbitrary precision. Even an OCaml-int
     record count can describe more than Int64.max_int bytes. *)
  let read_bytes t ~position ~length =
    protect (fun () ->
      if length < 0 || Z.sign position < 0 then
        Lwt.return (Error "negative read range")
      else
        let finish = Z.add position (Z.of_int length) in
        if Z.gt finish t.capacity then
          Lwt.return (Error "read exceeds block-device capacity")
        else if length = 0 then Lwt.return (Ok Cstruct.empty)
        else
          let sector = Z.of_int t.sector_size in
          let first, displacement = Z.ediv_rem position sector in
          let after_last = Z.div (Z.add finish (Z.pred sector)) sector in
          let byte_count = Z.mul (Z.sub after_last first) sector in
          if Z.gt byte_count (Z.of_int Sys.max_string_length) then
            Lwt.return (Error "sector buffer is too large for this runtime")
          else (
            let byte_count = Z.to_int byte_count in
            (* Io_page supplies page-aligned backing storage. The buffer passed
               to the block driver always contains complete sectors. *)
            let pages = 1 + ((byte_count - 1) / 4096) in
            let backing = Io_page.to_cstruct (Io_page.get pages) in
            let buffer = Cstruct.sub backing 0 byte_count in
            B.read t.block (Z.to_int64 first) [ buffer ] >|= function
            | Error error ->
                Error (Format.asprintf "block read: %a" B.pp_error error)
            | Ok () ->
                Ok (Cstruct.sub buffer (Z.to_int displacement) length)))

  let unsigned_int64 bits =
    let n = Z.of_int64 bits in
    if Int64.compare bits 0L < 0 then Z.add n (Z.shift_left Z.one 64)
    else n

  let connect block =
    protect (fun () ->
      B.get_info block >>= fun info ->
      if info.sector_size <= 0 then
        Lwt.return (Error "invalid sector size")
      else if Int64.compare info.size_sectors 0L < 0 then
        Lwt.return (Error "invalid negative sector count")
      else
        let capacity =
          Z.mul (Z.of_int info.sector_size) (Z.of_int64 info.size_sectors)
        in
        if Z.lt capacity (Z.of_int 8) then
          Lwt.return (Error "device is smaller than the eight-byte header")
        else
          let provisional = {
            block; sector_size = info.sector_size; capacity; total = 0;
          } in
          read_bytes provisional ~position:Z.zero ~length:8 >|= function
          | Error error -> Error ("cannot read header: " ^ error)
          | Ok header ->
              let count = unsigned_int64 (Cstruct.LE.get_uint64 header 0) in
              if Z.gt count (Z.of_int max_int) then
                Error "record count is not representable as an OCaml int"
              else
                let required = Z.add (Z.of_int 8) (Z.mul count (Z.of_int 20)) in
                if Z.gt required capacity then
                  Error (Printf.sprintf
                    "header requires %s bytes, but device contains %s bytes"
                    (Z.to_string required) (Z.to_string capacity))
                else Ok { provisional with total = Z.to_int count })

  let page t ~offset ~limit =
    if offset < 0 || limit < 1 || limit > 100 then
      Lwt.return (Error "invalid pagination arguments")
    else if offset >= t.total then
      Lwt.return (Ok { total = t.total; records = []; next_offset = None })
    else
      let count = min limit (t.total - offset) in
      let position = Z.add (Z.of_int 8) (Z.mul (Z.of_int offset) (Z.of_int 20)) in
      read_bytes t ~position ~length:(count * 20) >|= function
      | Error error -> Error error
      | Ok bytes ->
          let rec decode index acc =
            if index = count then Ok (List.rev acc)
            else
              let base = index * 20 in
              let timestamp_ms = Cstruct.LE.get_uint64 bytes base in
              let code = Cstruct.LE.get_uint32 bytes (base + 8) in
              let value = Int64.float_of_bits (Cstruct.LE.get_uint64 bytes (base + 12)) in
              match classify_float value with
              | FP_nan | FP_infinite ->
                  Error (Printf.sprintf "non-finite value in record %d" (offset + index))
              | FP_normal | FP_subnormal | FP_zero ->
                  decode (index + 1) ({ timestamp_ms; code; value } :: acc)
          in
          match decode 0 [] with
          | Error error -> Error error
          | Ok records ->
              let following = offset + count in
              let next_offset = if following < t.total then Some following else None in
              Ok { total = t.total; records; next_offset }

  let page_to_json (page : page) : Yojson.Safe.t =
    let record_to_json (record : record) =
      `Assoc [
        "timestamp_ms", `String (Int64.to_string record.timestamp_ms);
        "code", `Intlit (Int32.to_string record.code);
        "value", `Float record.value;
      ]
    in
    `Assoc [
      "total", `Int page.total;
      "records", `List (List.map record_to_json page.records);
      "next_offset", (match page.next_offset with None -> `Null | Some n -> `Int n);
    ]
end
