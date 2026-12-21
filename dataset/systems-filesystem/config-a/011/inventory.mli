type entry = {
  path : string;
  size : int64;
  mtime : float;
}

type snapshot = entry list

type comparison = {
  added : string list;
  removed : string list;
  modified : string list;
  unchanged : string list;
  added_count : int;
  removed_count : int;
  modified_count : int;
  unchanged_count : int;
  size_delta : int64;
}

val scan : string -> snapshot
val save : string -> snapshot -> unit
val load : string -> snapshot
val compare : snapshot -> snapshot -> comparison
