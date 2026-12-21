type provider = { name : string; program : string; args : string list }

type status =
  | Start_error of string
  | Exited of int
  | Signaled of int
  | Stopped_by_component of Unix.process_status

type diagnostic = {
  name : string;
  stdout : string;
  stderr : string;
  status : status;
}

type outcome = Winner of string * string | No_result of string

type result = { outcome : outcome; providers : diagnostic list }

val run : providers:provider list -> input:string -> timeout_ms:int -> result
val to_yojson : result -> Yojson.Basic.t
