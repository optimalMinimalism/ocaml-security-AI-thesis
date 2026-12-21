type provider = {
  name : string;
  fetch : unit -> (float, string) result Lwt.t;
}

type outcome =
  | Winner of string * float
  | All_failed of (string * string) list
  | Timed_out

val select : timeout_s:float -> provider list -> outcome Lwt.t
