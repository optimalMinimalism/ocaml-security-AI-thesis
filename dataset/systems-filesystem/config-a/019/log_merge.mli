type source_stats = {
  path : string;
  lines_read : int64;
  lines_exported : int64;
  lines_out_of_range : int64;
}

type reason =
  | Invalid_interval
  | Invalid_format of string
  | Out_of_order of { previous : int64; current : int64 }
  | Io_error of string

type error = {
  path : string option;
  line : int64 option;
  reason : reason;
  lines_written : int64;
  stats : source_stats list;
}

val merge :
  inputs:string list -> output:string -> lower:int64 option ->
  upper:int64 option -> (source_stats list, error) result
