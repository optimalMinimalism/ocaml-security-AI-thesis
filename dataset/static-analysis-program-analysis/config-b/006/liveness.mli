val analyze : Yojson.Basic.t -> Yojson.Basic.t
(** Analizza tutti i blocchi, compresi quelli non raggiungibili. Solleva
    [Invalid_argument] se il programma JSON non rispetta il formato. *)
