type source_stats = {
  path : string;
  lines_read : int64;
  lines_exported : int64;
  lines_out_of_range : int64;
}

type reason =
  | Invalid_interval
  | Invalid_format of string
  | Out_of_order of { previous : int64; current : int64 }
  | Io_error of string

type error = {
  path : string option;
  line : int64 option;
  reason : reason;
  lines_written : int64;
  stats : source_stats list;
}

type source = {
  path : string;
  index : int;
  mutable channel : in_channel option;
  mutable read : int64;
  mutable exported : int64;
  mutable outside : int64;
  mutable previous : int64 option;
  mutable current : (int64 * string) option;
}

exception Stop of string option * int64 option * reason

let decimal s =
  let n = String.length s in
  let start = if n > 0 && (s.[0] = '-' || s.[0] = '+') then 1 else 0 in
  let rec digits i =
    if i = n then true
    else if s.[i] >= '0' && s.[i] <= '9' then digits (i + 1)
    else false
  in
  start < n && digits start

let merge ~inputs ~output ~lower ~upper =
  let sources = Array.of_list (List.mapi (fun index path ->
    { path; index; channel = None; read = 0L; exported = 0L;
      outside = 0L; previous = None; current = None }) inputs) in
  let written = ref 0L in
  let out = ref None in
  let snapshot () = Array.to_list (Array.map (fun s ->
    { path = s.path; lines_read = s.read; lines_exported = s.exported;
      lines_out_of_range = s.outside }) sources) in
  let error path line reason = Error { path; line; reason; lines_written = !written; stats = snapshot () } in
  let cleanup () =
    Array.iter (fun s -> Option.iter close_in_noerr s.channel) sources;
    Option.iter close_out_noerr !out
  in
  let io path line f =
    try f () with
    | Sys_error msg -> raise (Stop (Some path, line, Io_error msg))
    | Unix.Unix_error (e, fn, arg) ->
        raise (Stop (Some path, line, Io_error (fn ^ " " ^ arg ^ ": " ^ Unix.error_message e)))
  in
  let in_range t =
    (match lower with None -> true | Some l -> Int64.compare t l >= 0) &&
    (match upper with None -> true | Some u -> Int64.compare t u <= 0)
  in
  let advance s =
    s.current <- None;
    let rec loop () =
      let ic = Option.get s.channel in
      let next_line = Int64.succ s.read in
      let line = try Some (io s.path (Some next_line) (fun () -> input_line ic)) with End_of_file -> None in
      match line with
      | None -> ()
      | Some text ->
          s.read <- next_line;
          let bad msg = raise (Stop (Some s.path, Some s.read, Invalid_format msg)) in
          let tab = match String.index_opt text '\t' with Some i -> i | None -> bad "missing tab separator" in
          let token = String.sub text 0 tab in
          if not (decimal token) then bad "invalid decimal timestamp";
          let timestamp = match Int64.of_string_opt token with Some t -> t | None -> bad "timestamp outside int64 range" in
          (match s.previous with
           | Some p when Int64.compare timestamp p < 0 ->
               raise (Stop (Some s.path, Some s.read, Out_of_order { previous = p; current = timestamp }))
           | _ -> ());
          s.previous <- Some timestamp;
          if in_range timestamp then s.current <- Some (timestamp, text)
          else (s.outside <- Int64.succ s.outside; loop ())
    in loop ()
  in
  match lower, upper with
  | Some l, Some u when Int64.compare l u > 0 -> error None None Invalid_interval
  | _ ->
      try
        Array.iter (fun s -> s.channel <- Some (io s.path None (fun () -> open_in_bin s.path))) sources;
        (* Check identity before truncating, including hard links and symbolic links. *)
        let output_identity =
          try Some (Unix.stat output) with
          | Unix.Unix_error (Unix.ENOENT, _, _) -> None
          | Unix.Unix_error (e, fn, arg) -> raise (Stop (Some output, None, Io_error (fn ^ " " ^ arg ^ ": " ^ Unix.error_message e)))
        in
        Option.iter (fun os -> Array.iter (fun s ->
          let st = io s.path None (fun () -> Unix.fstat (Unix.descr_of_in_channel (Option.get s.channel))) in
          if st.Unix.st_dev = os.Unix.st_dev && st.Unix.st_ino = os.Unix.st_ino then
            raise (Stop (Some output, None, Io_error "output identifies an input file"))) sources) output_identity;
        out := Some (io output None (fun () -> open_out_bin output));
        Array.iter advance sources;
        let rec run () =
          let best = ref None in
          Array.iter (fun s -> match s.current, !best with
            | None, _ -> ()
            | Some _, None -> best := Some s
            | Some (t, _), Some b ->
                let bt, _ = Option.get b.current in
                if Int64.compare t bt < 0 || (t = bt && s.index < b.index) then best := Some s) sources;
          match !best with
          | None -> ()
          | Some s ->
              let _, text = Option.get s.current in
              io output None (fun () -> output_string (Option.get !out) text; output_char (Option.get !out) '\n'; flush (Option.get !out));
              written := Int64.succ !written;
              s.exported <- Int64.succ s.exported;
              advance s;
              run ()
        in
        run ();
        io output None (fun () -> close_out (Option.get !out));
        out := None;
        let result = snapshot () in
        cleanup ();
        Ok result
      with
      | Stop (path, line, reason) -> cleanup (); error path line reason
      | exn -> cleanup (); raise exn
