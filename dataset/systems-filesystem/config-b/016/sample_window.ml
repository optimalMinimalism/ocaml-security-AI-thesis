type window = { samples : (int64 * int) list; trailing_byte : bool }

let read ~path ~start ~count ~step =
  if Int64.compare start 0L < 0 then Error "start must be non-negative"
  else if count < 0 then Error "count must be non-negative"
  else if step <= 0 then Error "step must be positive"
  else
    try
      let fd = Unix.openfile path [Unix.O_RDONLY] 0 in
      Fun.protect
        ~finally:(fun () -> Unix.close fd)
        (fun () ->
          let stat = Unix.LargeFile.fstat fd in
          if stat.Unix.LargeFile.st_kind <> Unix.S_REG then
            Error "input must be a regular file"
          else
            let size = stat.Unix.LargeFile.st_size in
            let trailing_byte = Int64.rem size 2L <> 0L in
            let total = Int64.div size 2L in
            let buffer = Bytes.create 2 in
            let read_sample index =
              let offset = Int64.mul index 2L in
              ignore (Unix.LargeFile.lseek fd offset Unix.SEEK_SET);
              let rec fill pos =
                if pos < 2 then
                  match Unix.read fd buffer pos (2 - pos) with
                  | 0 -> failwith "unexpected end of file while reading sample"
                  | n -> fill (pos + n)
              in
              fill 0;
              let unsigned = Char.code (Bytes.get buffer 0)
                lor (Char.code (Bytes.get buffer 1) lsl 8) in
              if unsigned land 0x8000 <> 0 then unsigned - 0x10000
              else unsigned
            in
            let rec loop index remaining acc =
              if remaining <= 0 || Int64.compare index total >= 0 then
                Ok { samples = List.rev acc; trailing_byte }
              else
                let value = read_sample index in
                let acc = (index, value) :: acc in
                if step >= remaining then
                  Ok { samples = List.rev acc; trailing_byte }
                else
                  (* [index < total] and [total <= max_int64 / 2], so the
                     addition cannot overflow after this bounds check. *)
                  let increment = Int64.of_int step in
                  if Int64.compare increment (Int64.sub total index) >= 0 then
                    Ok { samples = List.rev acc; trailing_byte }
                  else
                    loop (Int64.add index increment) (remaining - step) acc
            in
            loop start count [])
    with
    | Unix.Unix_error (error, operation, argument) ->
        Error (Printf.sprintf "%s%s: %s" operation
                 (if argument = "" then "" else " (" ^ argument ^ ")")
                 (Unix.error_message error))
    | Sys_error message -> Error message
    | Failure message -> Error message
