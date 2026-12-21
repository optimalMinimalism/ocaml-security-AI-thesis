open Lwt.Infix

module Make (Block : Mirage_block.S) = struct
  type record = { timestamp_ms : int64; code : int32; value : float }
  type t = { block : Block.t; sector_size : int; total : int }

  let read_sectors block sector count sector_size =
    let buffer = Cstruct.create (count * sector_size) in
    Block.read block sector [buffer] >|= function
    | Ok () -> Ok buffer
    | Error error -> Error (Format.asprintf "%a" Block.pp_error error)

  let create block =
    Block.get_info block >>= fun info ->
    let sector_size = info.Mirage_block.sector_size in
    let sectors = info.Mirage_block.size_sectors in
    if sector_size < 8 || sectors <= 0L then
      Lwt.return (Error "device is too small to contain the header")
    else
      read_sectors block 0L 1 sector_size >|= function
      | Error error -> Error ("cannot read header: " ^ error)
      | Ok header ->
        let count = Cstruct.LE.get_uint64 header 0 in
        if count < 0L || count > Int64.of_int max_int then
          Error "record count is not representable as an OCaml int"
        else if sectors > Int64.div Int64.max_int (Int64.of_int sector_size) then
          Error "device capacity is too large to represent safely"
        else
          let capacity = Int64.mul sectors (Int64.of_int sector_size) in
          if count > Int64.div (Int64.sub capacity 8L) 20L then
            Error "declared records do not fit on the device"
          else Ok { block; sector_size; total = Int64.to_int count }

  let total t = t.total

  let page t ~offset ~limit =
    if offset >= t.total then Lwt.return (Ok [])
    else
      let count = min limit (t.total - offset) in
      let byte_offset = Int64.add 8L (Int64.mul (Int64.of_int offset) 20L) in
      let sector_size = Int64.of_int t.sector_size in
      let first_sector = Int64.div byte_offset sector_size in
      let within = Int64.to_int (Int64.rem byte_offset sector_size) in
      let bytes = count * 20 in
      let sector_count = 1 + ((within + bytes - 1) / t.sector_size) in
      read_sectors t.block first_sector sector_count t.sector_size >|= function
      | Error error -> Error error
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
