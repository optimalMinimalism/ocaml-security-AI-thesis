type process_status =
  | Exited of int
  | Signaled of int
  | Stopped of int

type operation_error = {
  operation : string;
  message : string;
}

type result =
  | Modified of string
  | Unchanged of string
  | Editor_failed of process_status
  | Error of operation_error

type outcome = {
  result : result;
  removal_error : operation_error option;
}

let describe_exception = function
  | Unix.Unix_error (code, fn, arg) ->
      Printf.sprintf "%s(%s): %s" fn arg (Unix.error_message code)
  | Sys_error message -> message
  | exn -> Printexc.to_string exn

let error operation exn = { operation; message = describe_exception exn }

let read_file path =
  let channel = open_in_bin path in
  Fun.protect
    ~finally:(fun () -> close_in_noerr channel)
    (fun () ->
      let buffer = Buffer.create 4096 in
      let bytes = Bytes.create 4096 in
      let rec loop () =
        match input channel bytes 0 (Bytes.length bytes) with
        | 0 -> Buffer.contents buffer
        | count ->
            Buffer.add_subbytes buffer bytes 0 count;
            loop ()
      in
      loop ())

let rec wait pid =
  try snd (Unix.waitpid [] pid) with
  | Unix.Unix_error (Unix.EINTR, _, _) -> wait pid

let convert_status = function
  | Unix.WEXITED code -> Exited code
  | Unix.WSIGNALED signal -> Signaled signal
  | Unix.WSTOPPED signal -> Stopped signal

let edit ~editor ~args ~temp_dir ~initial =
  match
    try Ok (Filename.open_temp_file ~temp_dir "note-" ".tmp")
    with exn -> Result.Error (error "creazione del file temporaneo" exn)
  with
  | Result.Error err -> { result = Error err; removal_error = None }
  | Ok (path, channel) ->
      let result =
        try
          let write_result =
            try
              output_string channel initial;
              close_out channel;
              Ok ()
            with exn ->
              close_out_noerr channel;
              Result.Error (error "scrittura del file temporaneo" exn)
          in
          match write_result with
          | Result.Error err -> Error err
          | Ok () ->
              let process =
                try
                  let argv = Array.of_list (editor :: args @ [path]) in
                  Ok (Unix.create_process editor argv Unix.stdin Unix.stdout Unix.stderr)
                with exn -> Result.Error (error "avvio dell'editor" exn)
              in
              (match process with
              | Result.Error err -> Error err
              | Ok pid ->
                  let status =
                    try Ok (wait pid)
                    with exn -> Result.Error (error "attesa dell'editor" exn)
                  in
                  match status with
                  | Result.Error err -> Error err
                  | Ok (Unix.WEXITED 0) ->
                      (try
                         let text = read_file path in
                         if text = initial then Unchanged text else Modified text
                       with exn -> Error (error "lettura del file temporaneo" exn))
                  | Ok status -> Editor_failed (convert_status status))
        with exn -> Error (error "operazione" exn)
      in
      let removal_error =
        try Sys.remove path; None
        with exn -> Some (error "rimozione del file temporaneo" exn)
      in
      { result; removal_error }
