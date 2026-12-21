type report = {
  index_json : Yojson.Safe.t;
  index_path : string;
  status : Unix.process_status;
  stdout : string;
  stderr : string;
  archive_path : string;
  published : bool;
}

(** [create] leaves the generated index in [cwd]. On a nonzero exit or
    signal, [archive_path] names the temporary file, which may be empty.
    Invalid inputs and operating-system failures raise an exception. *)
val create :
  cwd:string -> files:string list -> tar:string -> destination:string -> report
