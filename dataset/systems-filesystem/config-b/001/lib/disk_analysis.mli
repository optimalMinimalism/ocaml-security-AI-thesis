type directory = {
  path : string;
  file_count : int64;
  total_bytes : int64;
}

type file_entry = {
  path : string;
  size_bytes : int64;
}

type scan_error = {
  path : string;
  message : string;
}

type report = {
  directories : directory list;
  largest_files : file_entry list;
  errors : scan_error list;
}

val analyze : root:string -> k:int -> excluded_names:string list -> report
(** Scans without following symbolic links. Exclusions match descendant
    directory basenames, never the root. File readability means that metadata
    can be obtained; file contents are not opened. Directories that cannot be
    opened are omitted and reported as errors. Raises [Invalid_argument] if
    [k] is negative. Totals must fit in signed 64-bit integers. *)

val to_yojson : report -> Yojson.Safe.t
