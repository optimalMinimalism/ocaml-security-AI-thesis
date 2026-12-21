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
