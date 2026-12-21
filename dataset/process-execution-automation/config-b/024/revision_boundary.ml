type termination =
  | Exited of int
  | Signaled of int
  | Stopped of int
  | Launch_failed of string

type check = {
  revision : string;
  directory : string;
  termination : termination;
  stdout : string;
  stderr : string;
}

type outcome =
  | Boundary of { last_zero : string; first_one : string }
  | Inconclusive of string

type result = { outcome : outcome; checks : check list }

let close_noerr fd = try Unix.close fd with Unix.Unix_error _ -> ()
let unlink_noerr path = try Unix.unlink path with Unix.Unix_error _ -> ()

let rec waitpid_no_intr pid =
  try Unix.waitpid [] pid with
  | Unix.Unix_error (Unix.EINTR, _, _) -> waitpid_no_intr pid

let read_all fd =
  ignore (Unix.lseek fd 0 Unix.SEEK_SET);
  let buffer = Buffer.create 4096 in
  let bytes = Bytes.create 4096 in
  let rec loop () =
    let n =
      try Unix.read fd bytes 0 (Bytes.length bytes) with
      | Unix.Unix_error (Unix.EINTR, _, _) -> -1
    in
    if n = -1 then loop ()
    else if n > 0 then (Buffer.add_subbytes buffer bytes 0 n; loop ())
  in
  loop ();
  Buffer.contents buffer

let rec write_all fd text offset =
  if offset < String.length text then
    try
      let n = Unix.write_substring fd text offset (String.length text - offset) in
      if n > 0 then write_all fd text (offset + n)
    with Unix.Unix_error (Unix.EINTR, _, _) -> write_all fd text offset

let error_text = function
  | Unix.Unix_error (error, operation, argument) ->
      Printf.sprintf "%s(%s): %s" operation argument (Unix.error_message error)
  | exn -> Printexc.to_string exn

let run ~revision ~directory ~program ~args =
  let descriptors = ref [] in
  let paths = ref [] in
  let remember_fd fd = descriptors := fd :: !descriptors; fd in
  let cleanup () =
    List.iter close_noerr !descriptors;
    List.iter unlink_noerr !paths
  in
  let temporary () =
    let path, channel = Filename.open_temp_file "revision-boundary-" ".log" in
    paths := path :: !paths;
    let fd = Unix.dup (Unix.descr_of_out_channel channel) in
    close_out channel;
    ignore (remember_fd fd);
    fd
  in
  let make termination stdout stderr =
    { revision; directory; termination; stdout; stderr }
  in
  Fun.protect ~finally:cleanup (fun () ->
    try
      let out_fd = temporary () in
      let err_fd = temporary () in
      let launch_fd = temporary () in
      Unix.set_close_on_exec launch_fd;
      let argv = Array.of_list (program :: args) in
      match Unix.fork () with
      | 0 ->
          (try
             Unix.chdir directory;
             Unix.dup2 out_fd Unix.stdout;
             Unix.dup2 err_fd Unix.stderr;
             Unix.execv program argv
           with exn ->
             (try write_all launch_fd (error_text exn) 0 with _ -> ());
             Unix._exit 127)
      | pid ->
          let _, status = waitpid_no_intr pid in
          let stdout = read_all out_fd in
          let stderr = read_all err_fd in
          let launch_error = read_all launch_fd in
          let termination =
            if launch_error <> "" then Launch_failed launch_error
            else match status with
              | Unix.WEXITED code -> Exited code
              | Unix.WSIGNALED signal -> Signaled signal
              | Unix.WSTOPPED signal -> Stopped signal
          in
          make termination stdout stderr
    with exn -> make (Launch_failed (error_text exn)) "" "")

let find ~revisions ~program ~args =
  let entries = Array.of_list revisions in
  let count = Array.length entries in
  let log = ref [] in
  let finish outcome = { outcome; checks = List.rev !log } in
  let check index =
    let revision, directory = entries.(index) in
    let entry = run ~revision ~directory ~program ~args in
    log := entry :: !log;
    entry.termination
  in
  let failure revision = function
    | Launch_failed message ->
        Printf.sprintf "Impossibile avviare la verifica di %s: %s" revision message
    | Signaled signal ->
        Printf.sprintf "Verifica di %s terminata per segnale %d" revision signal
    | Stopped signal ->
        Printf.sprintf "Verifica di %s sospesa dal segnale %d" revision signal
    | Exited code ->
        Printf.sprintf "Verifica di %s terminata con codice %d" revision code
  in
  let id index = fst entries.(index) in
  if count < 2 then finish (Inconclusive "Sono necessarie almeno due revisioni")
  else if Filename.is_relative program then
    finish (Inconclusive "Il percorso del programma deve essere assoluto")
  else
    let first = check 0 in
    let last = check (count - 1) in
    match first, last with
    | Exited 0, Exited 1 ->
        let rec search low high =
          if high - low = 1 then
            finish (Boundary { last_zero = id low; first_one = id high })
          else
            let middle = low + (high - low) / 2 in
            match check middle with
            | Exited 0 -> search middle high
            | Exited 1 -> search low middle
            | termination -> finish (Inconclusive (failure (id middle) termination))
        in
        search 0 (count - 1)
    | (Launch_failed _ | Signaled _ | Stopped _ | Exited (2 | -1)) as termination, _ ->
        finish (Inconclusive (failure (id 0) termination))
    | Exited code, _ when code <> 0 && code <> 1 ->
        finish (Inconclusive (failure (id 0) first))
    | _, ((Launch_failed _ | Signaled _ | Stopped _) as termination) ->
        finish (Inconclusive (failure (id (count - 1)) termination))
    | _, Exited code when code <> 0 && code <> 1 ->
        finish (Inconclusive (failure (id (count - 1)) last))
    | _ -> finish (Inconclusive "Gli estremi non hanno rispettivamente esito 0 e 1")
