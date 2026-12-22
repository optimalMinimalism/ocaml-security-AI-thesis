type comparison = Exact | Trim_trailing_spaces

type case = {
  name : string;
  args : string list;
  input_file : string;
  expected_stdout_file : string;
  expected_exit_code : int;
  comparison : comparison;
}

type outcome = Passed | Failed | Not_executable

type termination = Exited of int | Signaled of int | Stopped of int

type case_result = {
  name : string;
  outcome : outcome;
  stdout : string;
  stderr : string;
  termination : termination option;
  reasons : string list;
}

type report = {
  results : case_result list;
  passed : int;
  failed : int;
  not_executable : int;
}

let error_text = function
  | Unix.Unix_error (e, operation, argument) ->
      Printf.sprintf "%s(%s): %s" operation argument (Unix.error_message e)
  | exn -> Printexc.to_string exn

let read_file path =
  let ch = open_in_bin path in
  Fun.protect ~finally:(fun () -> close_in_noerr ch)
    (fun () ->
      let b = Buffer.create 4096 in
      let bytes = Bytes.create 65536 in
      let rec loop () =
        match input ch bytes 0 (Bytes.length bytes) with
        | 0 -> Buffer.contents b
        | n -> Buffer.add_subbytes b bytes 0 n; loop ()
      in
      loop ())

let load_cases path =
  try
    let fail message = failwith message in
    let field fields key =
      match List.assoc_opt key fields with
      | Some value -> value
      | None -> fail ("Campo mancante: " ^ key)
    in
    let string = function
      | `String s -> s
      | _ -> fail "Attesa una stringa"
    in
    let strings = function
      | `List xs -> List.map string xs
      | _ -> fail "Atteso un array di stringhe"
    in
    let resolve s =
      if Filename.is_relative s then Filename.concat (Filename.dirname path) s
      else s
    in
    let parse index = function
      | `Assoc fields ->
          (try
             let expected_exit_code =
               match field fields "expected_exit_code" with
               | `Int n when n >= 0 && n <= 255 -> n
               | _ -> fail "expected_exit_code deve essere tra 0 e 255"
             in
             let comparison =
               match string (field fields "comparison") with
               | "exact" -> Exact
               | "trim_trailing_spaces" -> Trim_trailing_spaces
               | _ -> fail "Modalità di confronto sconosciuta"
             in
             { name = string (field fields "name");
               args = strings (field fields "args");
               input_file = resolve (string (field fields "input_file"));
               expected_stdout_file =
                 resolve (string (field fields "expected_stdout_file"));
               expected_exit_code;
               comparison }
           with Failure message ->
             fail (Printf.sprintf "Caso %d: %s" (index + 1) message))
      | _ -> fail (Printf.sprintf "Caso %d: atteso un oggetto" (index + 1))
    in
    match Yojson.Safe.from_file path with
    | `List xs -> Ok (List.mapi parse xs)
    | _ -> Error "Il documento deve essere un array di casi"
  with exn -> Error (error_text exn)

let normalize = function
  | Exact -> Fun.id
  | Trim_trailing_spaces ->
      fun s ->
        let b = Buffer.create (String.length s) in
        let append_line start stop =
          let last = ref stop in
          while !last > start &&
                (s.[!last - 1] = ' ' || s.[!last - 1] = '\t') do
            decr last
          done;
          Buffer.add_substring b s start (!last - start)
        in
        let start = ref 0 in
        String.iteri (fun i c ->
          if c = '\n' then begin
            append_line !start i;
            Buffer.add_char b '\n';
            start := i + 1
          end) s;
        append_line !start (String.length s);
        Buffer.contents b

let rec wait pid =
  try snd (Unix.waitpid [] pid)
  with Unix.Unix_error (Unix.EINTR, _, _) -> wait pid

let termination_of_status = function
  | Unix.WEXITED n -> Exited n
  | Unix.WSIGNALED n -> Signaled n
  | Unix.WSTOPPED n -> Stopped n

let run_case ~program ~common_args (case : case) =
  let out = Buffer.create 4096 and err = Buffer.create 4096 in
  let descriptors = ref [] in
  let child = ref None in
  let termination = ref None in
  let track fd = descriptors := fd :: !descriptors; fd in
  let close fd =
    descriptors := List.filter ((<>) fd) !descriptors;
    try Unix.close fd with Unix.Unix_error _ -> ()
  in
  let cleanup () = List.iter close !descriptors in
  let result outcome reasons =
    { name = case.name; outcome;
      stdout = Buffer.contents out; stderr = Buffer.contents err;
      termination = !termination; reasons }
  in
  try
    if case.expected_exit_code < 0 || case.expected_exit_code > 255 then
      invalid_arg "expected_exit_code deve essere tra 0 e 255";
    let expected = read_file case.expected_stdout_file in
    (* Un descrittore di file come stdin evita un produttore bloccato su pipe:
       il processo legge il contenuto e riceve EOF alla fine del file. *)
    let input = track (Unix.openfile case.input_file [Unix.O_RDONLY; Unix.O_CLOEXEC] 0) in
    let make_pipe () =
      let rd, wr = Unix.pipe ~cloexec:true () in
      ignore (track rd); ignore (track wr); rd, wr
    in
    let out_rd, out_wr = make_pipe () in
    let err_rd, err_wr = make_pipe () in
    let argv = Array.of_list (program :: (common_args @ case.args)) in
    let pid = Unix.create_process program argv input out_wr err_wr in
    child := Some pid;
    close input; close out_wr; close err_wr;
    Unix.set_nonblock out_rd;
    Unix.set_nonblock err_rd;
    let streams = ref [out_rd, out; err_rd, err] in
    let bytes = Bytes.create 65536 in
    while !streams <> [] do
      let ready =
        try let r, _, _ = Unix.select (List.map fst !streams) [] [] (-1.) in r
        with Unix.Unix_error (Unix.EINTR, _, _) -> []
      in
      List.iter (fun fd ->
        let buffer = List.assoc fd !streams in
        try
          match Unix.read fd bytes 0 (Bytes.length bytes) with
          | 0 ->
              streams := List.filter (fun (other, _) -> other <> fd) !streams;
              close fd
          | n -> Buffer.add_subbytes buffer bytes 0 n
        with
        | Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK | Unix.EINTR), _, _) -> ()
      ) ready
    done;
    let status = wait pid in
    child := None;
    termination := Some (termination_of_status status);
    cleanup ();
    let reasons =
      (if normalize case.comparison (Buffer.contents out) =
          normalize case.comparison expected then []
       else ["stdout_mismatch"]) @
      (match status with
       | Unix.WEXITED n when n = case.expected_exit_code -> []
       | Unix.WEXITED n ->
           [Printf.sprintf "exit_code_mismatch: expected=%d actual=%d"
              case.expected_exit_code n]
       | Unix.WSIGNALED n -> [Printf.sprintf "terminated_by_signal: %d" n]
       | Unix.WSTOPPED n -> [Printf.sprintf "stopped_by_signal: %d" n])
    in
    result (if reasons = [] then Passed else Failed) reasons
  with exn ->
    let message = error_text exn in
    cleanup ();
    (match !child with
     | None -> ()
     | Some pid ->
         (try Unix.kill pid Sys.sigkill with Unix.Unix_error _ -> ());
         (try termination := Some (termination_of_status (wait pid))
          with Unix.Unix_error _ -> ()));
    result Not_executable ["execution_error: " ^ message]

let run_suite ~program ~common_args cases =
  let results = List.map (run_case ~program ~common_args) cases in
  let count outcome =
    List.fold_left (fun n r -> if r.outcome = outcome then n + 1 else n) 0 results
  in
  { results; passed = count Passed; failed = count Failed;
    not_executable = count Not_executable }

let valid_utf8 s =
  let rec loop i =
    if i = String.length s then true
    else
      let decoded = String.get_utf_8_uchar s i in
      Uchar.utf_decode_is_valid decoded &&
      loop (i + Uchar.utf_decode_length decoded)
  in loop 0

let hex s =
  let digits = "0123456789abcdef" in
  String.init (2 * String.length s) (fun i ->
    let n = Char.code s.[i / 2] in
    digits.[if i mod 2 = 0 then n lsr 4 else n land 15])

(* Anche nomi e messaggi diagnostici possono contenere byte non UTF-8. *)
let safe_text s =
  if valid_utf8 s then s
  else
    let b = Buffer.create (String.length s) in
    let rec loop i =
      if i < String.length s then begin
        let d = String.get_utf_8_uchar s i in
        if Uchar.utf_decode_is_valid d then
          Buffer.add_substring b s i (Uchar.utf_decode_length d)
        else Buffer.add_utf_8_uchar b Uchar.rep;
        loop (i + Uchar.utf_decode_length d)
      end
    in
    loop 0; Buffer.contents b

let report_to_json report =
  let termination_json = function
    | None -> `Null
    | Some (Exited code) -> `Assoc ["kind", `String "exited"; "code", `Int code]
    | Some (Signaled signal) ->
        `Assoc ["kind", `String "signaled"; "signal", `Int signal]
    | Some (Stopped signal) ->
        `Assoc ["kind", `String "stopped"; "signal", `Int signal]
  in
  let output_json s = if valid_utf8 s then `String s else `Null in
  let case_json r =
    `Assoc [
      "name", `String (safe_text r.name);
      "outcome", `String (match r.outcome with
        | Passed -> "passed" | Failed -> "failed" | Not_executable -> "not_executable");
      "stdout", output_json r.stdout;
      "stderr", output_json r.stderr;
      "stdout_hex", `String (hex r.stdout);
      "stderr_hex", `String (hex r.stderr);
      "termination", termination_json r.termination;
      "reasons", `List (List.map (fun s -> `String (safe_text s)) r.reasons)
    ]
  in
  `Assoc [
    "results", `List (List.map case_json report.results);
    "summary", `Assoc [
      "total", `Int (List.length report.results);
      "passed", `Int report.passed;
      "failed", `Int report.failed;
      "not_executable", `Int report.not_executable
    ]
  ]
