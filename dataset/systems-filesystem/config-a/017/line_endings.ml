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
    invalid_arg "il percorso contiene un componente non valido"

let rec ensure_directory path =
  try Unix.mkdir path 0o777 with
  | Unix.Unix_error (Unix.EEXIST, _, _) ->
      if not (Sys.is_directory path) then
        failwith (path ^ " non è una directory")
  | Unix.Unix_error (Unix.ENOENT, _, _) ->
      let parent = Filename.dirname path in
      if parent = path then failwith ("impossibile creare " ^ path);
      ensure_directory parent;
      (try Unix.mkdir path 0o777 with
       | Unix.Unix_error (Unix.EEXIST, _, _) ->
           if not (Sys.is_directory path) then
             failwith (path ^ " non è una directory"))

let convert_stream ending input output =
  let buffer = Bytes.create 65536 in
  let changed = ref 0 in
  let pending_cr = ref false in
  let emit original =
    let target = match ending with LF -> "\n" | CRLF -> "\r\n" in
    if original <> target then incr changed;
    output_string output target
  in
  let process c =
    if !pending_cr then begin
      pending_cr := false;
      if c = '\n' then emit "\r\n"
      else begin
        emit "\r";
        if c = '\r' then pending_cr := true
        else output_char output c
      end
    end else if c = '\r' then pending_cr := true
    else if c = '\n' then emit "\n"
    else output_char output c
  in
  let rec loop () =
    let count = input input buffer 0 (Bytes.length buffer) in
    if count > 0 then begin
      for i = 0 to count - 1 do process (Bytes.get buffer i) done;
      loop ()
    end
  in
  loop ();
  if !pending_cr then emit "\r";
  !changed

let convert_one ~source ~destination ~ending path =
  try
    validate_path path;
    let src = Filename.concat source path in
    let dst = Filename.concat destination path in
    let input_channel = open_in_bin src in
    let count =
      Fun.protect ~finally:(fun () -> close_in_noerr input_channel) (fun () ->
        if (Unix.fstat (Unix.descr_of_in_channel input_channel)).Unix.st_kind <> Unix.S_REG then
          failwith "il sorgente non è un file regolare";
        ensure_directory (Filename.dirname dst);
        let output_channel = open_out_bin dst in
        Fun.protect ~finally:(fun () -> close_out_noerr output_channel) (fun () ->
          let count = convert_stream ending input_channel output_channel in
          close_out output_channel;
          count))
    in
    { path; result = Ok count }
  with
  | Sys_error message -> { path; result = Error message }
  | Unix.Unix_error (error, operation, argument) ->
      { path; result = Error (Printf.sprintf "%s: %s (%s)" operation (Unix.error_message error) argument) }
  | Invalid_argument message | Failure message -> { path; result = Error message }

let convert ~source ~destination ~ending ~paths =
  List.map (convert_one ~source ~destination ~ending) paths
