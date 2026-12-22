type config = {
  server : string;
  args : string list;
  cwd : string;
  files : string list;
  poll_interval_ms : int;
  quiet_interval_ms : int;
}

exception Config_error of string

let invalid fmt = Printf.ksprintf (fun s -> raise (Config_error s)) fmt

let absolute base path =
  if Filename.is_relative path then Filename.concat base path else path

let check_string name value =
  if String.contains value '\000' then invalid "%s contiene un byte NUL" name

let validate c =
  if c.poll_interval_ms <= 0 then invalid "poll_interval_ms deve essere positivo";
  if c.quiet_interval_ms < 0 then invalid "quiet_interval_ms deve essere non negativo";
  if c.server = "" then invalid "server non può essere vuoto";
  List.iter (fun (n, v) -> check_string n v)
    (("server", c.server) :: ("cwd", c.cwd) ::
     List.map (fun s -> "argomento", s) c.args @
     List.map (fun s -> "file", s) c.files);
  let stat path =
    try Unix.stat path with
    | Unix.Unix_error (e, _, _) -> invalid "%s: %s" path (Unix.error_message e)
  in
  if (stat c.cwd).Unix.st_kind <> Unix.S_DIR then
    invalid "cwd non è una directory: %s" c.cwd;
  List.iter (fun path ->
    if (stat path).Unix.st_kind <> Unix.S_REG then
      invalid "Il file osservato non è un file regolare: %s" path
  ) c.files

let load_config filename =
  let filename = absolute (Sys.getcwd ()) filename in
  let json =
    try Yojson.Basic.from_file filename with
    | Sys_error s | Yojson.Json_error s -> invalid "%s" s
  in
  let fields = match json with
    | `Assoc fields -> fields
    | _ -> invalid "La configurazione deve essere un oggetto JSON"
  in
  let field key = match List.assoc_opt key fields with
    | Some value -> value
    | None -> invalid "Campo mancante: %s" key
  in
  let string key = match field key with
    | `String s -> s
    | _ -> invalid "%s deve essere una stringa" key
  in
  let strings key = match field key with
    | `List values -> List.map (function
        | `String s -> s
        | _ -> invalid "%s deve essere un elenco di stringhe" key) values
    | _ -> invalid "%s deve essere un elenco di stringhe" key
  in
  let integer key = match field key with
    | `Int n -> n
    | _ -> invalid "%s deve essere un intero" key
  in
  let cwd = absolute (Filename.dirname filename) (string "cwd") in
  let config = {
    server = absolute cwd (string "server");
    args = strings "args";
    cwd;
    files = List.sort_uniq String.compare
      (List.map (absolute cwd) (strings "files"));
    poll_interval_ms = integer "poll_interval_ms";
    quiet_interval_ms = integer "quiet_interval_ms";
  } in
  validate config;
  config

let log fmt =
  Printf.ksprintf (fun message ->
    let now = Unix.gettimeofday () in
    let tm = Unix.localtime now in
    Printf.eprintf "[%04d-%02d-%02d %02d:%02d:%02d.%03d] %s\n%!"
      (tm.Unix.tm_year + 1900) (tm.Unix.tm_mon + 1) tm.Unix.tm_mday
      tm.Unix.tm_hour tm.Unix.tm_min tm.Unix.tm_sec
      (int_of_float ((now -. floor now) *. 1000.)) message
  ) fmt

let pause seconds =
  if seconds > 0. then
    try ignore (Unix.select [] [] [] seconds) with
    | Unix.Unix_error (Unix.EINTR, _, _) -> ()

let rec wait flags pid =
  try Unix.waitpid flags pid with
  | Unix.Unix_error (Unix.EINTR, _, _) -> wait flags pid

let status_text = function
  | Unix.WEXITED n -> Printf.sprintf "codice=%d" n
  | Unix.WSIGNALED n -> Printf.sprintf "segnale=%d" n
  | Unix.WSTOPPED n -> Printf.sprintf "sospeso=%d" n

let signal pid value =
  try Unix.kill pid value with
  | Unix.Unix_error (Unix.ESRCH, _, _) -> ()

let spawn c =
  flush_all ();
  match Unix.fork () with
  | 0 ->
      (try
         Sys.set_signal Sys.sigint Sys.Signal_default;
         Sys.set_signal Sys.sigterm Sys.Signal_default;
         Unix.chdir c.cwd;
         Unix.execv c.server (Array.of_list (c.server :: c.args))
       with exn ->
         (try Printf.eprintf "dev_watch: avvio fallito: %s\n%!"
            (Printexc.to_string exn) with _ -> ());
         Unix._exit 127)
  | pid -> pid

type snapshot =
  | Present of float * float * int * int * int
  | Unavailable of Unix.error

let snapshot path =
  try
    let s = Unix.stat path in
    Present (s.Unix.st_mtime, s.Unix.st_ctime, s.Unix.st_size,
             s.Unix.st_ino, s.Unix.st_dev)
  with Unix.Unix_error (error, _, _) -> Unavailable error

let run input =
  let cwd = absolute (Sys.getcwd ()) input.cwd in
  let c = { input with
    cwd;
    server = absolute cwd input.server;
    files = List.sort_uniq String.compare (List.map (absolute cwd) input.files);
  } in
  validate c;
  let observed = List.map (fun p -> p, ref (snapshot p)) c.files in
  let interrupted = ref false in
  let current = ref None in
  let pending = ref None in
  let previous_handler = Sys.signal Sys.sigint
    (Sys.Signal_handle (fun _ -> interrupted := true)) in
  let report_exit pid status spontaneous =
    log "%s pid=%d %s"
      (if spontaneous then "Uscita spontanea" else "Arrestato")
      pid (status_text status)
  in
  let reap () =
    match !current with
    | None -> ()
    | Some pid ->
        let result, status = wait [Unix.WNOHANG] pid in
        if result <> 0 then begin
          current := None;
          report_exit pid status true
        end
  in
  let stop () =
    match !current with
    | None -> ()
    | Some pid ->
        log "Arresto pid=%d: SIGTERM" pid;
        let deadline = Unix.gettimeofday () +. 1.0 in
        signal pid Sys.sigterm;
        let rec await () =
          let result, status = wait [Unix.WNOHANG] pid in
          if result <> 0 then status
          else if Unix.gettimeofday () >= deadline then begin
            log "Arresto pid=%d: timeout, SIGKILL" pid;
            signal pid Sys.sigkill;
            snd (wait [] pid)
          end else begin
            pause (min 0.02 (max 0. (deadline -. Unix.gettimeofday ())));
            await ()
          end
        in
        let status = await () in
        current := None;
        report_exit pid status false
  in
  let start () =
    if not !interrupted then begin
      let pid = spawn c in
      current := Some pid;
      log "Avvio pid=%d programma=%S" pid c.server
    end
  in
  Fun.protect
    ~finally:(fun () ->
      Fun.protect
        ~finally:(fun () -> Sys.set_signal Sys.sigint previous_handler)
        (fun () -> stop ()))
    (fun () ->
      start ();
      let poll_seconds = float_of_int c.poll_interval_ms /. 1000. in
      let quiet_seconds = float_of_int c.quiet_interval_ms /. 1000. in
      while not !interrupted do
        reap ();
        let changed = ref false in
        List.iter (fun (path, old) ->
          let fresh = snapshot path in
          if fresh <> !old then begin
            old := fresh;
            changed := true;
            match fresh with
            | Present _ -> log "Modifica %S" path
            | Unavailable error ->
                log "Modifica %S: non disponibile (%s)" path (Unix.error_message error)
          end
        ) observed;
        let now = Unix.gettimeofday () in
        if !changed then pending := Some now;
        (match !pending with
         | Some last when now -. last >= quiet_seconds && not !interrupted ->
             pending := None;
             log "Quiete raggiunta: riavvio richiesto";
             reap ();
             stop ();
             start ()
         | _ -> ());
        if not !interrupted then begin
          let delay = match !pending with
            | None -> poll_seconds
            | Some last ->
                min poll_seconds
                  (max 0. (last +. quiet_seconds -. Unix.gettimeofday ()))
          in
          pause delay
        end
      done;
      log "SIGINT ricevuto: chiusura osservatore")
