type t

type phase = Read | Finalization | Resolution

type error = {
  phase : phase;
  message : string;
  language : string option;
  key : string option;
}

val create : unit -> t
val begin_import : t -> string -> (unit, error) result
val load_catalog : t -> language:string -> string -> (unit, error) result
val finalize : t -> (unit, error) result
val resolve :
  t -> language:string -> key:string -> count:int option ->
  params:(string * string) list -> (string, error) result
val export : t -> ((string * (string * string) list), error) result

(** Import operations preserve the active package until successful finalization.
    Calls on one instance must be serialized by the caller when using domains.
    Language codes and keys are case-sensitive. Duplicate JSON object members
    are rejected. For duplicate parameter names, the first value wins.
    Export without an active package returns a Resolution error. *)
