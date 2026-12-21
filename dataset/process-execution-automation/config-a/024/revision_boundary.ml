type termination =
  | Exited of int
  | Signaled of int
  | Stopped of int
  | Start_error of string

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

let write_all fd s =
  let bytes = Bytes.of_string s in
  let rec loop offset =
    if offset < Bytes.length bytes then
      let n =
        try Unix.write fd bytes offset (Bytes.length bytes - offset)
        with Unix.Unix_error (Unix.EINTR, _, _) -> 0
      in
      loop (offset + n)
  in
  loop 0

let run ~revision ~directory ~program ~args =
  let opened = ref [] in
  let pipe () =
    let r, w = Unix.pipe ~cloexec:true () in
    opened := r :: w :: !opened;
    r, w
  in
  let make termination stdout stderr =
    { revision; directory; termination; stdout; stderr }
  in
  try
    let out_r, out_w = pipe () in
    let err_r, err_w = pipe () in
    let start_r, start_w = pipe () in
    match Unix.fork () with
    | 0 ->
        close_noerr out_r; close_noerr err_r; close_noerr start_r;
        (try
           Unix.chdir directory;
           Unix.dup2 out_w Unix.stdout;
           Unix.dup2 err_w Unix.stderr;
           close_noerr out_w; close_noerr err_w;
           Unix.execv program (Array.of_list (program :: args))
         with exn ->
           (try write_all start_w (Printexc.to_string exn) with _ -> ());
           Unix._exit 127)
    | pid ->
        close_noerr out_w; close_noerr err_w; close_noerr start_w;
        let output = Buffer.create 256 in
        let errors = Buffer.create 256 in
        let startup = Buffer.create 128 in
        let active = ref [out_r, output; err_r, errors; start_r, startup] in
        let bytes = Bytes.create 4096 in
        let rec drain () =
          match !active with
          | [] -> ()
          | streams ->
              let ready, _, _ =
                try Unix.select (List.map fst streams) [] [] (-1.)
                with Unix.Unix_error (Unix.EINTR, _, _) -> [], [], []
              in
              List.iter (fun fd ->
                let buffer = List.assoc fd !active in
                let n =
                  try Unix.read fd bytes 0 (Bytes.length bytes)
                  with Unix.Unix_error (Unix.EINTR, _, _) -> -1
                in
                if n = 0 then begin
                  close_noerr fd;
                  active := List.filter (fun (other, _) -> other <> fd) !active
                end else if n > 0 then Buffer.add_subbytes buffer bytes 0 n
              ) ready;
              drain ()
        in
        let rec wait () =
          try snd (Unix.waitpid [] pid)
          with Unix.Unix_error (Unix.EINTR, _, _) -> wait ()
        in
        (try
           drain ();
           let status = wait () in
           let termination =
             if Buffer.length startup > 0 then Start_error (Buffer.contents startup)
             else match status with
               | Unix.WEXITED n -> Exited n
               | Unix.WSIGNALED n -> Signaled n
               | Unix.WSTOPPED n -> Stopped n
           in
           make termination (Buffer.contents output) (Buffer.contents errors)
         with exn ->
           List.iter (fun (fd, _) -> close_noerr fd) !active;
           (try Unix.kill pid Sys.sigkill with Unix.Unix_error _ -> ());
           (try ignore (wait ()) with Unix.Unix_error _ -> ());
           make (Start_error (Printexc.to_string exn))
             (Buffer.contents output) (Buffer.contents errors))
  with exn ->
    List.iter close_noerr !opened;
    make (Start_error (Printexc.to_string exn)) "" ""

let describe check =
  let status = match check.termination with
    | Exited n -> Printf.sprintf "exit code %d" n
    | Signaled n -> Printf.sprintf "signal %d" n
    | Stopped n -> Printf.sprintf "stopped by signal %d" n
    | Start_error message -> "could not start or monitor: " ^ message
  in
  Printf.sprintf "Revision %S: %s" check.revision status

let find ~revisions ~program ~args =
  let items = Array.of_list revisions in
  let count = Array.length items in
  let log = ref [] in
  let finish outcome = { outcome; checks = List.rev !log } in
  let ids = Hashtbl.create count in
  let duplicate = ref false in
  Array.iter (fun (id, _) ->
    if Hashtbl.mem ids id then duplicate := true else Hashtbl.add ids id ()
  ) items;
  if count < 2 then finish (Inconclusive "At least two revisions are required")
  else if !duplicate then finish (Inconclusive "Revision identifiers must be unique")
  else if Filename.is_relative program then
    finish (Inconclusive "The verification program must have an absolute path")
  else begin
    let check index =
      let revision, directory = items.(index) in
      let entry = run ~revision ~directory ~program ~args in
      log := entry :: !log;
      entry
    in
    let first = check 0 in
    let last = check (count - 1) in
    match first.termination, last.termination with
    | Exited 0, Exited 1 ->
        let rec search low high =
          if high - low = 1 then
            let last_zero, _ = items.(low) in
            let first_one, _ = items.(high) in
            finish (Boundary { last_zero; first_one })
          else
            let mid = low + (high - low) / 2 in
            let entry = check mid in
            match entry.termination with
            | Exited 0 -> search mid high
            | Exited 1 -> search low mid
            | _ -> finish (Inconclusive (describe entry))
        in
        search 0 (count - 1)
    | _ ->
        finish (Inconclusive
          ("Endpoints must exit 0 and 1 respectively; " ^ describe first ^ "; " ^ describe last))
  end
