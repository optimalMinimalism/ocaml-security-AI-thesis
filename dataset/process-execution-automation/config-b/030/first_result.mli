type provider = {
  name : string;
  program : string;
  args : string list;
}

type termination =
  | Exited of int
  | Signaled of int
  | Suspended of int

type stop_reason = Winner_selected | Deadline

type final_status =
  | Start_error of string
  | Natural of termination
  | Stopped of stop_reason * termination

type diagnostic = {
  provider : provider;
  stdout : string;
  stderr : string;
  status : final_status;
}

type outcome =
  | Winner of { name : string; stdout : string }
  | No_result of [ `All_failed | `Timeout ]

type result = { outcome : outcome; providers : diagnostic list }

(** POSIX implementation. Starts every direct child before entering the I/O
    loop. The monotonic deadline includes all startup time. Calls must not run
    concurrently: SIGPIPE handling is temporarily changed process-wide.
    All captured output is retained in memory. *)
val run : timeout_ms:int -> input:string -> provider list -> result

val providers_of_json : Yojson.Safe.t -> provider list
val result_to_json : result -> Yojson.Safe.t
