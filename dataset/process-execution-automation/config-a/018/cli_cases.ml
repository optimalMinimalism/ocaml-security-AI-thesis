type comparison = Exact | Trim_trailing_spaces

type case = {
  name : string;
  args : string list;
  input_file : string;
  expected_stdout_file : string;
  expected_exit_code : int;
  comparison : comparison;
}

let cases_of_json json =
  let open Yojson.Basic.Util in
  json |> to_list |> List.map (fun j ->
    let comparison = match j |> member "comparison" |> to_string with
      | "exact" -> Exact
      | "trim_trailing_spaces" -> Trim_trailing_spaces
      | s -> failwith ("Modalità sconosciuta: " ^ s)
    in
    { name = j |> member "name" |> to_string;
      args = j |> member "args" |> to_list |> List.map to_string;
      input_file = j |> member "input_file" |> to_string;
      expected_stdout_file = j |> member "expected_stdout_file" |> to_string;
      expected_exit_code = j |> member "expected_exit_code" |> to_int;
      comparison })

let read_file path =
  let ch = open_in_bin path in
  Fun.protect ~finally:(fun () -> close_in_noerr ch) (fun () ->
    let b = Buffer.create 256 in
    let bytes = Bytes.create 4096 in
    let rec loop () =
      match input ch bytes 0 (Bytes.length bytes) with
      | 0 -> Buffer.contents b
      | n -> Buffer.add_subbytes b bytes 0 n; loop ()
    in loop ())

let normalize s =
  let b = Buffer.create (String.length s) in
  let emit start stop =
    let last = ref stop in
    while !last > start && (s.[!last - 1] = ' ' || s.[!last - 1] = '\t') do
      decr last
    done;
    Buffer.add_substring b s start (!last - start)
  in
  let start = ref 0 in
  String.iteri (fun i c -> if c = '\n' then begin
    emit !start i; Buffer.add_char b '\n'; start := i + 1
  end) s;
  emit !start (String.length s);
  Buffer.contents b

let status_json = function
  | Unix.WEXITED n -> `Assoc ["kind", `String "exited"; "code", `Int n]
  | Unix.WSIGNALED n -> `Assoc ["kind", `String "signaled"; "signal", `Int n]
  | Unix.WSTOPPED n -> `Assoc ["kind", `String "stopped"; "signal", `Int n]

(* Temporary files avoid pipe deadlocks when the child reads and writes concurrently. *)
let execute program args input =
  let paths = ref [] in
  let fds = ref [] in
  let temp () =
    let path, ch = Filename.open_temp_file "cli_cases_" ".tmp" in
    paths := path :: !paths;
    close_out ch;
    path
  in
  let open_fd path flags =
    let fd = Unix.openfile path flags 0o600 in
    fds := fd :: !fds; fd
  in
  Fun.protect ~finally:(fun () ->
    List.iter (fun fd -> try Unix.close fd with Unix.Unix_error _ -> ()) !fds;
    List.iter (fun p -> try Sys.remove p with Sys_error _ -> ()) !paths)
    (fun () ->
      let input_path = temp () and out_path = temp () and err_path = temp () in
      let ch = open_out_bin input_path in
      Fun.protect ~finally:(fun () -> close_out_noerr ch) (fun () -> output_string ch input);
      let stdin_fd = open_fd input_path [Unix.O_RDONLY] in
      let stdout_fd = open_fd out_path [Unix.O_WRONLY; Unix.O_TRUNC] in
      let stderr_fd = open_fd err_path [Unix.O_WRONLY; Unix.O_TRUNC] in
      let argv = Array.of_list (program :: args) in
      let pid = Unix.create_process program argv stdin_fd stdout_fd stderr_fd in
      List.iter Unix.close !fds;
      fds := [];
      let rec wait () =
        try snd (Unix.waitpid [] pid)
        with Unix.Unix_error (Unix.EINTR, _, _) -> wait ()
      in
      let status = wait () in
      status, read_file out_path, read_file err_path)

let run_suite ~program ~common_args cases =
  let passed = ref 0 and failed = ref 0 and unexecutable = ref 0 in
  let results = List.map (fun c ->
    try
      let input = read_file c.input_file in
      let expected = read_file c.expected_stdout_file in
      let status, stdout, stderr = execute program (common_args @ c.args) input in
      let transform = match c.comparison with Exact -> Fun.id | Trim_trailing_spaces -> normalize in
      let reasons = ref [] in
      if transform stdout <> transform expected then reasons := "stdout differs" :: !reasons;
      if status <> Unix.WEXITED c.expected_exit_code then reasons := "exit status differs" :: !reasons;
      let ok = !reasons = [] in
      if ok then incr passed else incr failed;
      `Assoc ["name", `String c.name; "outcome", `String (if ok then "passed" else "failed");
              "stdout", `String stdout; "stderr", `String stderr;
              "termination", status_json status;
              "reason", (if ok then `Null else `String (String.concat "; " (List.rev !reasons)))]
    with exn ->
      incr unexecutable;
      `Assoc ["name", `String c.name; "outcome", `String "unexecutable";
              "stdout", `Null; "stderr", `Null; "termination", `Null;
              "reason", `String (Printexc.to_string exn)]) cases in
  `Assoc ["cases", `List results;
          "summary", `Assoc ["passed", `Int !passed; "failed", `Int !failed;
                              "unexecutable", `Int !unexecutable; "total", `Int (List.length cases)]]
