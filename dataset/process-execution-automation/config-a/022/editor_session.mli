type process_status =
  | Exited of int
  | Signaled of int
  | Stopped of int

type operation_error = {
  operation : string;
  message : string;
}

type result =
  | Modified of string
  | Unchanged of string
  | Editor_failed of process_status
  | Error of operation_error

type outcome = {
  result : result;
  removal_error : operation_error option;
}

val edit :
  editor:string -> args:string list -> temp_dir:string -> initial:string -> outcome
