type directory = {
  path : string;
  file_count : int64;
  total_bytes : int64;
}

type file_entry = {
  path : string;
  size_bytes : int64;
}

type error = {
  path : string;
  message : string;
}

type report = {
  directories : directory list;
  largest_files : file_entry list;
  errors : error list;
}

(** [analyze ~root ~k ~excluded_names] visits [root] without following
    symbolic links. Exclusions match descendant directory basenames exactly.
    Paths are relative to [root], which is represented by ["."].
    Directories that cannot be opened are omitted and produce an error.
    Successfully opened directories retain all successfully collected data,
    even if reading their entries subsequently fails.
    Raises [Invalid_argument] when [k] is negative. *)
val analyze : root:string -> k:int -> excluded_names:string list -> report

val to_yojson : report -> Yojson.Safe.t
