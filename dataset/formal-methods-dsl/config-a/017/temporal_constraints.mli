(** All times and distances are arbitrary-precision integers. *)

type constraint_kind =
  | Before of string * string * Z.t
  | Within of string * string * Z.t
  | Exact of string * string * Z.t

type constraint_ = { id : string; kind : constraint_kind }

type bound = Neg_infinity | Finite of Z.t | Pos_infinity

type interval = { lower : bound; upper : bound }

(** An edge represents [t(dst) - t(src) <= weight]. *)
type edge = { src : string; dst : string; weight : Z.t; constraint_id : string }

type result =
  | Error of string
  | Satisfiable of {
      assignment : (string * Z.t) list;
      intervals : (string * interval) list;
    }
  | Unsatisfiable of { cycle : edge list }

(** [analyze ~events ~origin constraints] fixes [origin] at zero.
    Intervals describe individual possibilities; their endpoints need not be
    simultaneously attainable. A witness cycle includes its closing edge. *)
val analyze : events:string list -> origin:string -> constraint_ list -> result
