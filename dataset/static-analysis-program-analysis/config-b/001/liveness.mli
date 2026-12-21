(** Analizza tutti i blocchi, inclusi quelli non raggiungibili.
    Gli array di output e gli insiemi sono ordinati lessicograficamente.
    Solleva [Invalid_argument] per input strutturalmente non valido. *)
val analyze : Yojson.Basic.t -> Yojson.Basic.t
