type source_stats = {
  path : string;
  lines_read : int64;
  lines_exported : int64;
  lines_outside_range : int64;
}

type line_reason =
  | Invalid_format of string
  | Out_of_order of { previous : int64; current : int64 }

type error_reason =
  | Invalid_range
  | Output_is_input of string
  | Line_error of { path : string; line : int64; reason : line_reason }
  | Io_error of { operation : string; path : string; message : string }

type error = {
  reason : error_reason;
  lines_written : int64;
  stats : source_stats list;
}

type source = {
  path : string;
  index : int;
  mutable channel : in_channel option;
  mutable lines_read : int64;
  mutable lines_exported : int64;
  mutable lines_outside_range : int64;
  mutable previous : int64 option;
  mutable current : (int64 * string) option;
}

exception Stop of error_reason

let message_of_exn = function
  | Sys_error message -> message
  | Unix.Unix_error (code, fn, arg) ->
      Printf.sprintf "%s: %s(%s)" (Unix.error_message code) fn arg
  | exn -> Printexc.to_string exn

let io operation path f =
  try f () with
  | (Sys_error _ | Unix.Unix_error _) as exn ->
      raise (Stop (Io_error { operation; path; message = message_of_exn exn }))

let parse_timestamp line =
  match String.index_opt line '\t' with
  | None -> Error "separatore TAB mancante"
  | Some tab ->
      let start = if tab > 0 && line.[0] = '-' then 1 else 0 in
      if start = tab then Error "timestamp vuoto o non valido"
      else
        let rec digits i =
          i = tab ||
          (line.[i] >= '0' && line.[i] <= '9' && digits (i + 1))
        in
        if not (digits start) then Error "timestamp non decimale"
        else
          match Int64.of_string_opt (String.sub line 0 tab) with
          | Some timestamp -> Ok timestamp
          | None -> Error "timestamp fuori dall'intervallo int64"

let merge ~inputs ~output ~lower ~upper =
  let sources =
    Array.of_list (List.mapi (fun index path ->
      { path; index; channel = None; lines_read = 0L; lines_exported = 0L;
        lines_outside_range = 0L; previous = None; current = None }) inputs)
  in
  let written = ref 0L in
  let out = ref None in
  let stats () =
    Array.to_list (Array.map (fun s ->
      { path = s.path; lines_read = s.lines_read;
        lines_exported = s.lines_exported;
        lines_outside_range = s.lines_outside_range }) sources)
  in
  let close_inputs () =
    Array.iter (fun s -> match s.channel with
      | None -> ()
      | Some ch -> close_in_noerr ch; s.channel <- None) sources
  in
  let close_output_noerr () =
    match !out with None -> () | Some ch -> close_out_noerr ch; out := None
  in
  let fail_line s reason =
    raise (Stop (Line_error { path = s.path; line = s.lines_read; reason }))
  in
  let within t =
    (match lower with None -> true | Some x -> Int64.compare t x >= 0) &&
    (match upper with None -> true | Some x -> Int64.compare t x <= 0)
  in
  let refill s =
    let ch = match s.channel with Some ch -> ch | None -> assert false in
    s.current <- None;
    let rec loop () =
      let line =
        try Some (input_line ch) with
        | End_of_file -> None
        | Sys_error message ->
            raise (Stop (Io_error { operation = "read"; path = s.path; message }))
      in
      match line with
      | None -> ()
      | Some line ->
          s.lines_read <- Int64.succ s.lines_read;
          let timestamp = match parse_timestamp line with
            | Ok t -> t
            | Error message -> fail_line s (Invalid_format message)
          in
          (match s.previous with
           | Some previous when Int64.compare timestamp previous < 0 ->
               fail_line s (Out_of_order { previous; current = timestamp })
           | _ -> ());
          s.previous <- Some timestamp;
          if within timestamp then s.current <- Some (timestamp, line)
          else begin
            s.lines_outside_range <- Int64.succ s.lines_outside_range;
            loop ()
          end
    in
    loop ()
  in
  try
    (match lower, upper with
     | Some l, Some u when Int64.compare l u > 0 -> raise (Stop Invalid_range)
     | _ -> ());
    Array.iter (fun s ->
      s.channel <- Some (io "open input" s.path (fun () -> open_in_bin s.path))
    ) sources;
    (* Open without truncation, then compare file identities before truncating.
       This also catches symlinks and hard links to an input. *)
    let fd = io "open output" output (fun () ->
      Unix.openfile output [Unix.O_WRONLY; Unix.O_CREAT] 0o666) in
    let fd_owned = ref true in
    (try
       let output_stat = io "stat output" output (fun () -> Unix.fstat fd) in
       Array.iter (fun s ->
         let ch = match s.channel with Some ch -> ch | None -> assert false in
         let input_stat = io "stat input" s.path (fun () ->
           Unix.fstat (Unix.descr_of_in_channel ch)) in
         if input_stat.Unix.st_dev = output_stat.Unix.st_dev &&
            input_stat.Unix.st_ino = output_stat.Unix.st_ino then
           raise (Stop (Output_is_input s.path))
       ) sources;
       io "truncate output" output (fun () -> Unix.ftruncate fd 0);
       let ch = io "open output channel" output (fun () -> Unix.out_channel_of_descr fd) in
       fd_owned := false;
       out := Some ch
     with exn ->
       if !fd_owned then (try Unix.close fd with Unix.Unix_error _ -> ());
       raise exn);
    Array.iter refill sources;
    let rec emit () =
      let best = ref None in
      Array.iter (fun s -> match s.current with
        | None -> ()
        | Some (timestamp, _) ->
            (match !best with
             | None -> best := Some s
             | Some b ->
                 let bt = match b.current with Some (t, _) -> t | None -> assert false in
                 let c = Int64.compare timestamp bt in
                 if c < 0 || (c = 0 && s.index < b.index) then best := Some s)
      ) sources;
      match !best with
      | None -> ()
      | Some s ->
          let line = match s.current with Some (_, line) -> line | None -> assert false in
          let ch = match !out with Some ch -> ch | None -> assert false in
          io "write output" output (fun () -> output_string ch line; output_char ch '\n');
          written := Int64.succ !written;
          s.lines_exported <- Int64.succ s.lines_exported;
          refill s;
          emit ()
    in
    emit ();
    (match !out with
     | None -> ()
     | Some ch ->
         io "flush output" output (fun () -> flush ch);
         io "close output" output (fun () -> close_out ch);
         out := None);
    close_inputs ();
    Ok (stats ())
  with
  | Stop reason ->
      close_output_noerr ();
      close_inputs ();
      Error { reason; lines_written = !written; stats = stats () }
  | exn ->
      close_output_noerr ();
      close_inputs ();
      raise exn
