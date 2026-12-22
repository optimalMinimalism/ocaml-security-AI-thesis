(** Vincoli temporali su interi arbitrariamente grandi. *)

type relation =
  | Before of string * string * Z.t
  | Within of string * string * Z.t
  | Exact of string * string * Z.t

type constraint_ = {
  id : string;
  relation : relation;
}

type bound = Neg_infinity | Finite of Z.t | Pos_infinity

type interval = {
  lower : bound;
  upper : bound;
}

(** Un arco rappresenta t(target) - t(source) <= weight. *)
type edge = {
  source : string;
  target : string;
  weight : Z.t;
  constraint_id : string;
}

type solution = {
  assignment : (string * Z.t) list;
  intervals : (string * interval) list;
}

type witness = {
  cycle : edge list;
  constraint_ids : string list;
  total_weight : Z.t;
}

type analysis =
  | Error of string
  | Satisfiable of solution
  | Unsatisfiable of witness

(** [analyze ~events ~origin constraints] valida le dichiarazioni e risolve
    il sistema. Le liste della soluzione seguono l'ordine di [events].
    Il tempo dell'origine vale zero.

    Gli intervalli sono i limiti individuali esatti, non un prodotto di
    scelte indipendenti. Ogni estremo finito è raggiungibile individualmente.

    Un ciclo testimone è non vuoto, ordinato e chiuso: il target di ogni
    arco coincide con il source del successivo, incluso ultimo/primo.
    [constraint_ids] contiene gli identificatori senza duplicati, nell'ordine
    della prima apparizione nel ciclo; ogni arco conserva anche il proprio id.
    [total_weight] è strettamente negativo.

    Nomi di eventi e identificatori sono confrontati come stringhe esatte.
    Non si impongono restrizioni sul loro contenuto. *)
val analyze :
  events:string list -> origin:string -> constraint_ list -> analysis
