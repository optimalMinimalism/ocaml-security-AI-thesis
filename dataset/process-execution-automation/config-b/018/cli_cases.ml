type comparison = Exact | Trim_trailing_spaces

type case = {
  name : string;
  args : string list;
  input_file : string;
  expected_stdout_file : string;
  expected_exit_code : int;
  comparison : comparison;
}

type outcome = Passed | Failed | Unrunnable

type termination = Exited of int | Signaled of int | Stopped of int

type result = {
  name : string;
  outcome : outcome;
  stdout : string;
  stderr : string;
  termination : termination option;
  reason : string option;
}

type report = {
  results : result list;
  passed : int;
  failed : int;
  unrunnable : int;
}

let cases_of_json json =
  let open Yojson.Safe.Util in
  let parse_case j =
    let comparison =
      match j |> member "comparison" |> to_string with
      | "exact" -> Exact
      | "trim_trailing_spaces" -> Trim_trailing_spaces
      | s -> invalid_arg ("unknown comparison mode: " ^ s)
    in
    {
      name = j |> member "name" |> to_string;
      args = j |> member "args" |> to_list |> List.map to_string;
      input_file = j |> member "input_file" |> to_string;
      expected_stdout_file = j |> member "expected_stdout_file" |> to_string;
      expected_exit_code = j |> member "expected_exit_code" |> to_int;
      comparison;
    }
  in
  json |> to_list |> List.map parse_case

let read_file path =
  let ic = open_in_bin path in
  Fun.protect ~finally:(fun () -> close_in_noerr ic) (fun () ->
      let b = Buffer.create 4096 in
      let bytes = Bytes.create 4096 in
      let rec loop () =
        match input ic bytes 0 (Bytes.length bytes) with
        | 0 -> Buffer.contents b
        | n -> Buffer.add_subbytes b bytes 0 n; loop ()
      in
      loop ())

let normalize s =
  let out = Buffer.create (String.length s) in
  let add_line start stop =
    let last = ref stop in
    while !last > start && (s.[!last - 1] = ' ' || s.[!last - 1] = '\t') do
      decr last
    done;
    Buffer.add_substring out s start (!last - start)
  in
  let rec loop start i =
    if i = String.length s then add_line start i
    else if s.[i] = '\n' then (add_line start i; Buffer.add_char out '\n'; loop (i + 1) (i + 1))
    else loop start (i + 1)
  in
  loop 0 0;
  Buffer.contents out

let close_noerr fd = try Unix.close fd with Unix.Unix_error _ -> ()

let run_process program args input =
  let owned = ref [] in
  let own fd = owned := fd :: !owned; fd in
  let close fd = close_noerr fd; owned := List.filter ((<>) fd) !owned in
  let cleanup () = List.iter close_noerr !owned; owned := [] in
  Fun.protect ~finally:cleanup (fun () ->
      let pipe () = let r, w = Unix.pipe ~cloexec:true () in (own r, own w) in
      let stdin_r, stdin_w = pipe () in
      let stdout_r, stdout_w = pipe () in
      let stderr_r, stderr_w = pipe () in
      let argv = Array.of_list (program :: args) in
      let pid = Unix.create_process program argv stdin_r stdout_w stderr_w in
      let reaped = ref false in
      Fun.protect
        ~finally:(fun () ->
          cleanup ();
          if not !reaped then (
            (try Unix.kill pid Sys.sigkill with Unix.Unix_error _ -> ());
            let rec wait () =
              try ignore (Unix.waitpid [] pid) with
              | Unix.Unix_error (Unix.EINTR, _, _) -> wait ()
              | Unix.Unix_error _ -> ()
            in
            wait ()))
        (fun () ->
          close stdin_r; close stdout_w; close stderr_w;
          Unix.set_nonblock stdin_w;
          Unix.set_nonblock stdout_r;
          Unix.set_nonblock stderr_r;
          let in_open = ref true and out_open = ref true and err_open = ref true in
          let offset = ref 0 in
          let out = Buffer.create 4096 and err = Buffer.create 4096 in
          let scratch = Bytes.create 8192 in
          let close_input () = if !in_open then (in_open := false; close stdin_w) in
          if input = "" then close_input ();
          let read_one fd flag buffer =
            try
              let n = Unix.read fd scratch 0 (Bytes.length scratch) in
              if n = 0 then (flag := false; close fd)
              else Buffer.add_subbytes buffer scratch 0 n
            with
            | Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK | Unix.EINTR), _, _) -> ()
          in
          while !in_open || !out_open || !err_open do
            let reads = (if !out_open then [stdout_r] else []) @ (if !err_open then [stderr_r] else []) in
            let writes = if !in_open then [stdin_w] else [] in
            let ready_r, ready_w, _ =
              try Unix.select reads writes [] (-1.) with
              | Unix.Unix_error (Unix.EINTR, _, _) -> ([], [], [])
            in
            if !out_open && List.mem stdout_r ready_r then read_one stdout_r out_open out;
            if !err_open && List.mem stderr_r ready_r then read_one stderr_r err_open err;
            if !in_open && List.mem stdin_w ready_w then (
              try
                let n = Unix.write_substring stdin_w input !offset (String.length input - !offset) in
                offset := !offset + n;
                if !offset = String.length input then close_input ()
              with
              | Unix.Unix_error (Unix.EPIPE, _, _) -> close_input ()
              | Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK | Unix.EINTR), _, _) -> ())
          done;
          let rec wait () =
            try snd (Unix.waitpid [] pid) with Unix.Unix_error (Unix.EINTR, _, _) -> wait ()
          in
          let status = wait () in
          reaped := true;
          let termination = match status with
            | Unix.WEXITED n -> Exited n
            | Unix.WSIGNALED n -> Signaled n
            | Unix.WSTOPPED n -> Stopped n
          in
          (Buffer.contents out, Buffer.contents err, termination)))

let run_case ~program ~common_args (c : case) =
  try
    let input = read_file c.input_file in
    let expected = read_file c.expected_stdout_file in
    let stdout, stderr, termination = run_process program (common_args @ c.args) input in
    let comparable = match c.comparison with Exact -> (fun s -> s) | Trim_trailing_spaces -> normalize in
    let reasons = ref [] in
    if comparable stdout <> comparable expected then reasons := "stdout differs" :: !reasons;
    (match termination with
     | Exited n when n = c.expected_exit_code -> ()
     | Exited n -> reasons := Printf.sprintf "exit code %d, expected %d" n c.expected_exit_code :: !reasons
     | Signaled n -> reasons := Printf.sprintf "terminated by signal %d" n :: !reasons
     | Stopped n -> reasons := Printf.sprintf "stopped by signal %d" n :: !reasons);
    let reason = match List.rev !reasons with [] -> None | xs -> Some (String.concat "; " xs) in
    { name = c.name; outcome = (if reason = None then Passed else Failed); stdout; stderr; termination = Some termination; reason }
  with
  | Sys_error msg -> { name = c.name; outcome = Unrunnable; stdout = ""; stderr = ""; termination = None; reason = Some msg }
  | Unix.Unix_error (error, fn, arg) ->
      { name = c.name; outcome = Unrunnable; stdout = ""; stderr = ""; termination = None;
        reason = Some (Printf.sprintf "%s(%s): %s" fn arg (Unix.error_message error)) }

let run_suite ~program ~common_args cases =
  let previous_sigpipe = Sys.signal Sys.sigpipe Sys.Signal_ignore in
  Fun.protect ~finally:(fun () -> ignore (Sys.signal Sys.sigpipe previous_sigpipe)) (fun () ->
      let results = List.map (run_case ~program ~common_args) cases in
      let passed, failed, unrunnable =
        List.fold_left (fun (p, f, u) r -> match r.outcome with
          | Passed -> (p + 1, f, u) | Failed -> (p, f + 1, u) | Unrunnable -> (p, f, u + 1)) (0, 0, 0) results
      in
      { results; passed; failed; unrunnable })

let report_to_json report =
  let termination_json = function
    | None -> `Null
    | Some (Exited n) -> `Assoc ["kind", `String "exited"; "code", `Int n]
    | Some (Signaled n) -> `Assoc ["kind", `String "signaled"; "signal", `Int n]
    | Some (Stopped n) -> `Assoc ["kind", `String "stopped"; "signal", `Int n]
  in
  let result_json r =
    `Assoc [
      "name", `String r.name;
      "outcome", `String (match r.outcome with Passed -> "passed" | Failed -> "failed" | Unrunnable -> "unrunnable");
      "stdout", `String r.stdout;
      "stderr", `String r.stderr;
      "termination", termination_json r.termination;
      "reason", (match r.reason with None -> `Null | Some s -> `String s)
    ]
  in
  `Assoc ["results", `List (List.map result_json report.results);
          "summary", `Assoc ["passed", `Int report.passed; "failed", `Int report.failed; "unrunnable", `Int report.unrunnable]]
