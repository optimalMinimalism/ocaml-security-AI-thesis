(** Tutte le distanze e i tempi sono interi a precisione arbitraria. *)
type relation =
  | Before of string * string * Z.t
  | Within of string * string * Z.t
  | Exact of string * string * Z.t

type constraint_ = {
  id : string;
  relation : relation;
}

(** Un arco rappresenta t(target) - t(source) <= weight. *)
type inequality = {
  source : string;
  target : string;
  weight : Z.t;
  constraint_id : string;
}

type bound = Neg_infinity | Finite of Z.t | Pos_infinity

type interval = {
  lower : bound;
  upper : bound;
}

type solution = {
  assignment : (string * Z.t) list;
  intervals : (string * interval) list;
}

type witness = {
  cycle : inequality list;
  total_weight : Z.t;
  constraint_ids : string list;
}

type result =
  | Error of string
  | Satisfiable of solution
  | Unsatisfiable of witness

(** [analyze ~events ~origin constraints] valida le dichiarazioni e analizza
    il sistema. Le liste della soluzione seguono l'ordine di [events].

    L'origine deve appartenere a [events] e il suo tempo è fissato a zero.
    Gli intervalli sono le proiezioni esatte sulle singole coordinate:
    combinazioni arbitrarie dei loro estremi possono essere incompatibili.

    Un testimone contiene un ciclo non vuoto di archi consecutivi, incluso
    l'arco di chiusura. [constraint_ids] elenca gli identificatori distinti
    nell'ordine della loro prima apparizione nel ciclo. *)
val analyze :
  events:string list -> origin:string -> constraint_ list -> result
