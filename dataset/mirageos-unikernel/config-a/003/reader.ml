open Lwt.Infix

module Make (Block : Mirage_block.S) = struct
  type record = {
    timestamp_ms : int64;
    code : int32;
    value : float;
  }

  type t = {
    block : Block.t;
    sector_size : int;
    capacity : Z.t;
    total : int;
  }

  let error_of_block e = Format.asprintf "%a" Block.pp_error e

  (* Arithmetic involving image sizes uses Z: even an OCaml int record
     count can describe more than Int64.max_int bytes. *)
  let read_bytes block sector_size capacity offset length =
    Lwt.catch
      (fun () ->
        let open Z in
        let finish = add offset (of_int length) in
        if sign offset < 0 || length < 0 || compare finish capacity > 0 then
          Lwt.return (Error "lettura oltre la capacità del dispositivo")
        else if length = 0 then Lwt.return (Ok (Cstruct.create 0))
        else
          let sector = of_int sector_size in
          let first, displacement = ediv_rem offset sector in
          let span = add displacement (of_int length) in
          let sectors = div (add span (pred sector)) sector in
          let bytes = mul sectors sector in
          let pages = div (add bytes (of_int 4095)) (of_int 4096) in
          let allocation = mul pages (of_int 4096) in
          if compare allocation (of_int Sys.max_string_length) > 0 then
            Lwt.return (Error "buffer di lettura non rappresentabile")
          else
            let backing = Io_page.(to_cstruct (get (Z.to_int pages))) in
            let buffer = Cstruct.sub backing 0 (Z.to_int bytes) in
            Block.read block (Z.to_int64 first) [buffer] >|= function
            | Error e -> Error (error_of_block e)
            | Ok () ->
                Ok (Cstruct.sub buffer (Z.to_int displacement) length))
      (fun exn -> Lwt.return (Error (Printexc.to_string exn)))

  let unsigned_int64 x =
    if Int64.compare x 0L >= 0 then Z.of_int64 x
    else Z.add (Z.of_int64 x) (Z.shift_left Z.one 64)

  let connect block =
    Lwt.catch
      (fun () ->
        Block.get_info block >>= fun info ->
        if info.sector_size <= 0 || Int64.compare info.size_sectors 0L <= 0 then
          Lwt.return (Error "geometria del dispositivo non valida")
        else
          let capacity =
            Z.mul (Z.of_int info.sector_size) (Z.of_int64 info.size_sectors)
          in
          read_bytes block info.sector_size capacity Z.zero 8 >|= function
          | Error e -> Error ("intestazione illeggibile: " ^ e)
          | Ok header ->
              let count = unsigned_int64 (Cstruct.LE.get_uint64 header 0) in
              if Z.compare count (Z.of_int max_int) > 0 then
                Error "numero di record non rappresentabile da un int OCaml"
              else
                let required = Z.add (Z.of_int 8) (Z.mul count (Z.of_int 20)) in
                if Z.compare required capacity > 0 then
                  Error "dimensione dichiarata superiore alla capacità del dispositivo"
                else
                  Ok { block; sector_size = info.sector_size;
                       capacity; total = Z.to_int count })
      (fun exn -> Lwt.return (Error (Printexc.to_string exn)))

  let page t ~offset ~limit =
    if offset < 0 || limit < 1 || limit > 100 then
      Lwt.return (Error "parametri di paginazione non validi")
    else if offset >= t.total then Lwt.return (Ok ([], None))
    else
      let count = min limit (t.total - offset) in
      let byte_offset = Z.add (Z.of_int 8) (Z.mul (Z.of_int offset) (Z.of_int 20)) in
      read_bytes t.block t.sector_size t.capacity byte_offset (count * 20)
      >|= function
      | Error e -> Error e
      | Ok buffer ->
          let records =
            List.init count (fun i ->
              let p = i * 20 in
              { timestamp_ms = Cstruct.LE.get_uint64 buffer p;
                code = Cstruct.LE.get_uint32 buffer (p + 8);
                value = Int64.float_of_bits
                    (Cstruct.LE.get_uint64 buffer (p + 12)) })
          in
          let following = offset + count in
          let next = if following < t.total then Some following else None in
          Ok (records, next)
end
