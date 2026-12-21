type channel = Stdout | Stderr

type summary = {
  status : Unix.process_status;
  stdout_lines : int;
  stderr_lines : int;
}

val run :
  program:string ->
  args:string array ->
  on_line:(channel -> int -> string -> unit Lwt.t) ->
  summary Lwt.t
(** [run ~program ~args ~on_line] executes [program] directly, without a
    shell. [args] contains the arguments after the program name; [argv.(0)]
    is set to [program]. Callbacks for each channel run sequentially, while
    the two channels are processed independently. *)
