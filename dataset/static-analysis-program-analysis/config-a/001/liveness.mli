(** Analizza tutti i blocchi, inclusi quelli non raggiungibili.
    Gli identificatori e i nomi nell'output sono ordinati tramite String.compare.
    Solleva Invalid_argument se l'input non rispetta il formato previsto. *)
val analyze : Yojson.Basic.t -> Yojson.Basic.t
