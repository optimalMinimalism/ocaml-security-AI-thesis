(** Result of an editor session. The temporary file is removed after the
    session when possible; a removal failure is reported separately. *)

type result =
  | Modified of string
  | Unchanged of string
  | Editor_failed of Unix.process_status
  | Operational_error of string

type outcome = {
  result : result;
  removal_error : string option;
}

(** [edit] writes [initial] to a temporary file in [temp_dir], runs [editor]
    with [args] followed by the file path, and waits for it to finish. The
    child inherits standard input, output and error. The file is read only
    after a zero exit status. *)
val edit :
  editor:string ->
  args:string list ->
  temp_dir:string ->
  initial:string ->
  outcome
