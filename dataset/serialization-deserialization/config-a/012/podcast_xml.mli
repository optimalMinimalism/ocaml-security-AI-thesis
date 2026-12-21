type episode = {
  id : string;
  title : string;
  duration : int;
  link : string option;
}

type podcast = {
  id : string;
  title : string;
  description : string option;
  episodes : episode list;
}

type catalog = podcast list

(** [decode xml] reads a catalog. Element and attribute names must be
    unqualified. Unknown elements are ignored. *)
val decode : string -> (catalog, string) result

(** [encode catalog] validates and writes a catalog. Durations must be
    nonnegative, and IDs must be nonempty and unique in their scope. *)
val encode : catalog -> (string, string) result
