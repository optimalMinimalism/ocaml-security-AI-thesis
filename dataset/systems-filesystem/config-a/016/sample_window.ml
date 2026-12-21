type window = {
  samples : (int64 * int) list;
  trailing_byte : bool;
}

let read ~path ~start ~count ~step =
  if Int64.compare start 0L < 0 then Error "start deve essere non negativo"
  else if count < 0 then Error "count deve essere non negativo"
  else if step <= 0 then Error "step deve essere positivo"
  else
    try
      let fd = Unix.openfile path [Unix.O_RDONLY] 0 in
      Fun.protect
        ~finally:(fun () -> Unix.close fd)
        (fun () ->
          let size = (Unix.LargeFile.fstat fd).Unix.LargeFile.st_size in
          let trailing_byte = Int64.rem size 2L <> 0L in
          let sample_count = Int64.div size 2L in
          let buffer = Bytes.create 2 in
          let rec read_exact offset filled =
            if filled < 2 then begin
              ignore (Unix.LargeFile.lseek fd (Int64.add offset (Int64.of_int filled)) Unix.SEEK_SET);
              let n = Unix.read fd buffer filled (2 - filled) in
              if n = 0 then failwith "fine del file inattesa durante la lettura";
              read_exact offset (filled + n)
            end
          in
          let rec collect index remaining acc =
            if remaining <= 0 || Int64.compare index sample_count >= 0 then
              { samples = List.rev acc; trailing_byte }
            else begin
              read_exact (Int64.mul index 2L) 0;
              let unsigned = Char.code (Bytes.get buffer 0) lor (Char.code (Bytes.get buffer 1) lsl 8) in
              let value = if unsigned >= 0x8000 then unsigned - 0x10000 else unsigned in
              let acc = (index, value) :: acc in
              if step >= remaining then { samples = List.rev acc; trailing_byte }
              else
                let delta = Int64.of_int step in
                if Int64.compare index (Int64.sub Int64.max_int delta) > 0 then
                  { samples = List.rev acc; trailing_byte }
                else collect (Int64.add index delta) (remaining - step) acc
            end
          in
          Ok (collect start count []))
    with
    | Unix.Unix_error (error, operation, argument) ->
        Error (Printf.sprintf "%s: %s (%s): %s" path operation argument (Unix.error_message error))
    | Sys_error message -> Error (Printf.sprintf "%s: %s" path message)
    | Failure message -> Error (Printf.sprintf "%s: %s" path message)
