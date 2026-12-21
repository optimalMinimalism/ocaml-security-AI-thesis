type ending = LF | CRLF

type outcome = {
  path : string;
  result : (int, string) result;
}

let validate_path path =
  if path = "" || not (Filename.is_relative path) then
    invalid_arg "il percorso deve essere relativo e non vuoto";
  let components = String.split_on_char '/' path in
  if List.exists (fun part -> part = "" || part = "." || part = "..") components then
    invalid_arg "il percorso contiene componenti vuoti, . o .."

let rec ensure_directory path =
  try Unix.mkdir path 0o755 with
  | Unix.Unix_error (Unix.EEXIST, _, _) ->
      if not (Sys.is_directory path) then
        failwith (path ^ " non è una directory")
  | Unix.Unix_error (Unix.ENOENT, _, _) ->
      let parent = Filename.dirname path in
      if parent = path then failwith ("impossibile creare la directory " ^ path);
      ensure_directory parent;
      (try Unix.mkdir path 0o755 with
       | Unix.Unix_error (Unix.EEXIST, _, _) ->
           if not (Sys.is_directory path) then
             failwith (path ^ " non è una directory"))

let convert_stream input output ending =
  let buffer = Bytes.create 65536 in
  let pending_cr = ref false in
  let changed = ref 0 in
  let emit original =
    if original <> ending then incr changed;
    match ending with
    | LF -> output_char output '\n'
    | CRLF -> output_string output "\r\n"
  in
  let emit_cr () =
    incr changed;
    match ending with
    | LF -> output_char output '\n'
    | CRLF -> output_string output "\r\n"
  in
  let rec read_blocks () =
    let count = input input buffer 0 (Bytes.length buffer) in
    if count > 0 then begin
      for i = 0 to count - 1 do
        let c = Bytes.get buffer i in
        if !pending_cr then begin
          pending_cr := false;
          if c = '\n' then emit CRLF
          else begin
            emit_cr ();
            if c = '\r' then pending_cr := true
            else if c = '\n' then emit LF
            else output_char output c
          end
        end else if c = '\r' then pending_cr := true
        else if c = '\n' then emit LF
        else output_char output c
      done;
      read_blocks ()
    end
  in
  read_blocks ();
  if !pending_cr then emit_cr ();
  !changed

let error_message = function
  | Unix.Unix_error (error, operation, argument) ->
      Printf.sprintf "%s: %s (%s)" operation (Unix.error_message error) argument
  | Sys_error message -> message
  | Invalid_argument message -> message
  | Failure message -> message
  | exn -> Printexc.to_string exn

let convert_one ~source ~destination ~ending path =
  try
    validate_path path;
    let source_path = Filename.concat source path in
    let destination_path = Filename.concat destination path in
    let input_fd = Unix.openfile source_path [Unix.O_RDONLY; Unix.O_NONBLOCK] 0 in
    let input_channel =
      try
        if (Unix.fstat input_fd).Unix.st_kind <> Unix.S_REG then
          failwith (source_path ^ " non è un file regolare");
        Unix.in_channel_of_descr input_fd
      with exn -> Unix.close input_fd; raise exn
    in
    let count =
      Fun.protect ~finally:(fun () -> close_in_noerr input_channel) (fun () ->
        ensure_directory (Filename.dirname destination_path);
        let output_fd = Unix.openfile destination_path [Unix.O_WRONLY; Unix.O_CREAT] 0o666 in
        let output_channel =
          try
            let source_stat = Unix.fstat input_fd in
            let destination_stat = Unix.fstat output_fd in
            if destination_stat.Unix.st_kind <> Unix.S_REG then
              failwith (destination_path ^ " non è un file regolare");
            if source_stat.Unix.st_dev = destination_stat.Unix.st_dev &&
               source_stat.Unix.st_ino = destination_stat.Unix.st_ino then
              failwith "sorgente e destinazione identificano lo stesso file";
            Unix.ftruncate output_fd 0;
            Unix.out_channel_of_descr output_fd
          with exn -> Unix.close output_fd; raise exn
        in
        Fun.protect ~finally:(fun () -> close_out_noerr output_channel) (fun () ->
          let count = convert_stream input_channel output_channel ending in
          flush output_channel;
          count))
    in
    { path; result = Ok count }
  with exn ->
    { path; result = Error (error_message exn) }

let convert ~source ~destination ~ending ~paths =
  List.map (convert_one ~source ~destination ~ending) paths
