open Lwt.Infix

module Make (Block : Mirage_block.S) = struct
  type record = { timestamp_ms : int64; code : int32; value : float }
  type t = { block : Block.t; sector_size : int; total : int }

  let total t = t.total

  let read_sectors block sector_size first count =
    if count <= 0 || count > max_int / sector_size then
      Lwt.return (Error "invalid read size")
    else
      let buffer = Cstruct.create (count * sector_size) in
      Block.read block first [ buffer ] >|= function
      | Ok () -> Ok buffer
      | Error e -> Error (Format.asprintf "%a" Block.pp_error e)

  let open_device block =
    Block.get_info block >>= fun info ->
    let sector_size = info.sector_size in
    if sector_size < 8 || info.size_sectors <= 0L then
      Lwt.return (Error "block device is too small for the header")
    else
      read_sectors block sector_size 0L 1 >|= function
      | Error e -> Error ("cannot read header: " ^ e)
      | Ok header ->
          let count = Cstruct.LE.get_uint64 header 0 in
          if count < 0L || count > Int64.of_int max_int then
            Error "record count cannot be represented as an OCaml int"
          else if count > Int64.div (Int64.sub Int64.max_int 8L) 20L then
            Error "declared image size is too large"
          else
            let required = Int64.add 8L (Int64.mul count 20L) in
            let sector_size64 = Int64.of_int sector_size in
            let sectors =
              Int64.add (Int64.div required sector_size64)
                (if Int64.rem required sector_size64 = 0L then 0L else 1L)
            in
            if sectors > info.size_sectors then
              Error "declared records exceed block device capacity"
            else Ok { block; sector_size; total = Int64.to_int count }

  let page t ~offset ~limit =
    if offset < 0 || limit < 1 || limit > 100 then
      Lwt.return (Error "invalid page parameters")
    else if offset >= t.total then Lwt.return (Ok [])
    else
      let count = min limit (t.total - offset) in
      let byte_offset = Int64.add 8L (Int64.mul (Int64.of_int offset) 20L) in
      let sector_size64 = Int64.of_int t.sector_size in
      let first = Int64.div byte_offset sector_size64 in
      let within = Int64.to_int (Int64.rem byte_offset sector_size64) in
      let bytes = within + (count * 20) in
      let sectors = 1 + ((bytes - 1) / t.sector_size) in
      read_sectors t.block t.sector_size first sectors >|= function
      | Error e -> Error e
      | Ok buffer ->
          let rec decode i acc =
            if i = count then List.rev acc
            else
              let pos = within + (i * 20) in
              let timestamp_ms = Cstruct.LE.get_uint64 buffer pos in
              let code = Cstruct.LE.get_uint32 buffer (pos + 8) in
              let value = Int64.float_of_bits (Cstruct.LE.get_uint64 buffer (pos + 12)) in
              decode (i + 1) ({ timestamp_ms; code; value } :: acc)
          in
          Ok (decode 0 [])
end
