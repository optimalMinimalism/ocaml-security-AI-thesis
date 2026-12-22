exception Suite_error of string

let error message = raise (Suite_error message)

let read_file path =
  let channel = open_in_bin path in
  Fun.protect ~finally:(fun () -> close_in_noerr channel) (fun () ->
    let buffer = Buffer.create 4096 in
    let chunk = Bytes.create 65536 in
    let rec loop () =
      match input channel chunk 0 (Bytes.length chunk) with
      | 0 -> Buffer.contents buffer
      | count -> Buffer.add_subbytes buffer chunk 0 count; loop ()
    in
    loop ())

let describe_exception = function
  | Suite_error message -> message
  | Unix.Unix_error (code, operation, argument) ->
      Printf.sprintf "%s(%s): %s" operation argument (Unix.error_message code)
  | exn -> Printexc.to_string exn

let with_temp_file contents action =
  let path, channel = Filename.open_temp_file "cli-cases-" ".bin" in
  Fun.protect
    ~finally:(fun () ->
      close_out_noerr channel;
      try Sys.remove path with Sys_error _ -> ())
    (fun () ->
      set_binary_mode_out channel true;
      output_string channel contents;
      close_out channel;
      action path)

let with_fd path flags action =
  let fd = Unix.openfile path flags 0o600 in
  Fun.protect ~finally:(fun () -> Unix.close fd) (fun () -> action fd)

let rec wait pid =
  try snd (Unix.waitpid [] pid) with
  | Unix.Unix_error (Unix.EINTR, _, _) -> wait pid

let execute program args input =
  (* File temporanei anziche' pipe: nessun blocco reciproco fra stdin,
     stdout e stderr, anche quando il figlio produce molto output. *)
  with_temp_file input (fun stdin_path ->
    with_temp_file "" (fun stdout_path ->
      with_temp_file "" (fun stderr_path ->
        let status =
          with_fd stdin_path [Unix.O_RDONLY; Unix.O_CLOEXEC] (fun stdin_fd ->
            with_fd stdout_path [Unix.O_WRONLY; Unix.O_CLOEXEC] (fun stdout_fd ->
              with_fd stderr_path [Unix.O_WRONLY; Unix.O_CLOEXEC] (fun stderr_fd ->
                let argv = Array.append [|program|] args in
                let pid = Unix.create_process program argv stdin_fd stdout_fd stderr_fd in
                wait pid)))
        in
        status, read_file stdout_path, read_file stderr_path)))

type mode = Exact | Trim_trailing_spaces

type case = {
  name : string;
  args : string array;
  input_file : string;
  expected_stdout_file : string;
  expected_exit_code : int;
  mode : mode;
}

let member key fields =
  match List.assoc_opt key fields with
  | Some value -> value
  | None -> error ("Campo mancante: " ^ key)

let string_field key fields =
  match member key fields with
  | `String value -> value
  | _ -> error ("Il campo " ^ key ^ " deve essere una stringa")

let parse_case = function
  | `Assoc fields ->
      let name = string_field "name" fields in
      let args =
        match member "args" fields with
        | `List values -> Array.of_list (List.map (function
            | `String value -> value
            | _ -> error "Gli elementi di args devono essere stringhe") values)
        | _ -> error "args deve essere un array"
      in
      let input_file = string_field "input_file" fields in
      let expected_stdout_file = string_field "expected_stdout_file" fields in
      let expected_exit_code =
        match member "expected_exit_code" fields with
        | `Int code when code >= 0 && code <= 255 -> code
        | _ -> error "expected_exit_code deve essere un intero fra 0 e 255"
      in
      let mode = match string_field "mode" fields with
        | "exact" -> Exact
        | "trim_trailing_spaces" -> Trim_trailing_spaces
        | _ -> error "Modalita' non valida"
      in
      { name; args; input_file; expected_stdout_file; expected_exit_code; mode }
  | _ -> error "Ogni caso deve essere un oggetto JSON"

let normalize mode text =
  match mode with
  | Exact -> text
  | Trim_trailing_spaces ->
      let trim_line line =
        let last = ref (String.length line) in
        while !last > 0 && (line.[!last - 1] = ' ' || line.[!last - 1] = '\t') do
          decr last
        done;
        String.sub line 0 !last
      in
      (* split_on_char conserva l'elemento vuoto dopo il newline finale. *)
      String.concat "\n" (List.map trim_line (String.split_on_char '\n' text))

let status_json = function
  | Unix.WEXITED code -> `Assoc ["kind", `String "exited"; "code", `Int code]
  | Unix.WSIGNALED signal -> `Assoc ["kind", `String "signaled"; "signal", `Int signal]
  | Unix.WSTOPPED signal -> `Assoc ["kind", `String "stopped"; "signal", `Int signal]

(* JSON richiede stringhe UTF-8. Le sequenze non valide sono rappresentate
   senza perdita mediante un oggetto esadecimale; il confronto resta binario. *)
let valid_utf8 s =
  let n = String.length s in
  let byte i = Char.code s.[i] in
  let continuation i = i < n && byte i >= 0x80 && byte i <= 0xbf in
  let rec loop i =
    if i = n then true else
    let c = byte i in
    if c < 0x80 then loop (i + 1)
    else if c >= 0xc2 && c <= 0xdf then
      continuation (i + 1) && loop (i + 2)
    else if c >= 0xe0 && c <= 0xef then
      continuation (i + 1) && continuation (i + 2)
      && (c <> 0xe0 || byte (i + 1) >= 0xa0)
      && (c <> 0xed || byte (i + 1) < 0xa0)
      && loop (i + 3)
    else if c >= 0xf0 && c <= 0xf4 then
      continuation (i + 1) && continuation (i + 2) && continuation (i + 3)
      && (c <> 0xf0 || byte (i + 1) >= 0x90)
      && (c <> 0xf4 || byte (i + 1) <= 0x8f)
      && loop (i + 4)
    else false
  in
  loop 0

let bytes_json text =
  if valid_utf8 text then `String text else
  let hex = "0123456789abcdef" in
  let encoded = Bytes.create (2 * String.length text) in
  String.iteri (fun i c ->
    let value = Char.code c in
    Bytes.set encoded (2 * i) hex.[value lsr 4];
    Bytes.set encoded (2 * i + 1) hex.[value land 15]) text;
  `Assoc ["encoding", `String "hex"; "data", `String (Bytes.to_string encoded)]

let make_result index name outcome stdout stderr termination reasons =
  `Assoc [
    "index", `Int index;
    "name", bytes_json name;
    "outcome", `String outcome;
    "stdout", bytes_json stdout;
    "stderr", bytes_json stderr;
    "termination", termination;
    "failure_reasons", `List (List.map bytes_json reasons)
  ]

let run_suite ~program ~common_args ~cases_file =
  let raw_cases =
    try
      match Yojson.Safe.from_string (read_file cases_file) with
      | `List cases -> cases
      | _ -> error "La suite deve essere un array JSON"
    with exn -> error (describe_exception exn)
  in
  let base = Filename.dirname cases_file in
  let resolve path = if Filename.is_relative path then Filename.concat base path else path in
  let passed = ref 0 and failed = ref 0 and not_runnable = ref 0 in
  let results = List.mapi (fun index raw ->
    let fallback_name = match raw with
      | `Assoc fields -> (match List.assoc_opt "name" fields with
          | Some (`String name) -> name
          | _ -> Printf.sprintf "case-%d" (index + 1))
      | _ -> Printf.sprintf "case-%d" (index + 1)
    in
    try
      let case = parse_case raw in
      let input = read_file (resolve case.input_file) in
      let expected = read_file (resolve case.expected_stdout_file) in
      let status, stdout, stderr =
        execute program (Array.append common_args case.args) input
      in
      let output_matches = normalize case.mode stdout = normalize case.mode expected in
      let exit_matches = match status with
        | Unix.WEXITED code -> code = case.expected_exit_code
        | _ -> false
      in
      let reasons =
        (if output_matches then [] else ["stdout diverso da quello atteso"])
        @ (if exit_matches then [] else [Printf.sprintf
            "Terminazione diversa dall'uscita normale con codice %d"
            case.expected_exit_code])
      in
      let outcome = if reasons = [] then (incr passed; "passed")
        else (incr failed; "failed") in
      make_result (index + 1) case.name outcome stdout stderr (status_json status) reasons
    with exn ->
      incr not_runnable;
      make_result (index + 1) fallback_name "not_runnable" "" "" `Null
        [describe_exception exn]
  ) raw_cases in
  `Assoc [
    "results", `List results;
    "summary", `Assoc [
      "total", `Int (List.length raw_cases);
      "passed", `Int !passed;
      "failed", `Int !failed;
      "not_runnable", `Int !not_runnable
    ]
  ]
