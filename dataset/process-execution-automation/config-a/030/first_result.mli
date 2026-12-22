type provider = { name : string; program : string; args : string list }

type final_status =
  | Start_error of string
  | Natural of Unix.process_status
  | Stopped of { reason : string; status : Unix.process_status; sigkill_sent : bool }

type diagnostic = {
  name : string;
  stdout : string;
  stderr : string;
  status : final_status;
}

type outcome = Winner of { name : string; stdout : string } | No_result of string

type result = { outcome : outcome; providers : diagnostic list }

(** POSIX implementation. Commands are executed directly, without a shell.
    Call from a single controlling thread, with exclusive ownership of SIGPIPE
    handling and of the spawned children's wait statuses. Stops target the
    provider processes themselves; providers must not leave background children.
    Output is retained in memory. *)
val run : timeout_ms:int -> input:string -> provider list -> result
val providers_of_json : Yojson.Safe.t -> provider list
val to_json : result -> Yojson.Safe.t
