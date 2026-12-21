type report = {
  index : Yojson.Safe.t;
  index_path : string;
  status : Unix.process_status;
  stdout : string;
  stderr : string;
  archive_path : string option;
  partial_path : string option;
}

(** [create] raises an exception if preparation, process creation, output
    collection, or publication fails. On a nonzero process status it returns
    the partial archive path when the temporary file still exists. The index
    remains in [cwd]. *)
val create :
  cwd:string -> files:string list -> tar:string -> destination:string -> report
