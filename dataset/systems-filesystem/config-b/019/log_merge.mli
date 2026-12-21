type source_stats = {
  path : string;
  lines_read : int64;
  lines_exported : int64;
  lines_outside_range : int64;
}

type line_reason =
  | Invalid_format of string
  | Out_of_order of { previous : int64; current : int64 }

type error_reason =
  | Invalid_range
  | Output_is_input of string
  | Line_error of { path : string; line : int64; reason : line_reason }
  | Io_error of { operation : string; path : string; message : string }

type error = {
  reason : error_reason;
  lines_written : int64;
  stats : source_stats list;
}

val merge :
  inputs:string list ->
  output:string ->
  lower:int64 option ->
  upper:int64 option ->
  (source_stats list, error) result
(** Merge sorted input files into output. Bounds are inclusive. Every input line,
    including lines outside the bounds, is validated. The output is replaced.
    On an error, statistics describe work completed before the error; a line
    that causes a format or ordering error is counted as read but not exported
    or outside range. The written count includes successfully buffered lines;
    on an output I/O error, the precise durable portion cannot be guaranteed.
    Input and output must not refer to the same file. *)
