(** Declarative temporal constraints over integer event times. *)

type relation =
  | Before of string * string * Z.t
  | Within of string * string * Z.t
  | Exact of string * string * Z.t

type constraint_ = { id : string; relation : relation }

type bound = Neg_infinity | Finite of Z.t | Pos_infinity

type interval = { lower : bound; upper : bound }

type inequality = {
  constraint_id : string;
  source : string;
  target : string;
  weight : Z.t;
}
(** The inequality is [t(target) - t(source) <= weight]. *)

type satisfiable = {
  assignment : (string * Z.t) list;
  intervals : (string * interval) list;
}

type result =
  | Error of string
  | Satisfiable of satisfiable
  | Unsatisfiable of inequality list
(** An unsatisfiable witness is a nonempty, ordered, closed cycle of
    inequalities with strictly negative total weight. *)

val analyze :
  events:string list -> origin:string -> constraints:constraint_ list -> result
(** The origin must occur exactly once among distinct event names. Constraint
    identifiers must be distinct and all referenced events must be declared.
    The origin is fixed at zero. Each reported interval is individually tight;
    endpoints for different events need not be simultaneously attainable. *)
