(** Analizza un grafo di chiamate dirette.
    Gli archi JSON sono coppie [chiamante, chiamata].
    Solleva [Invalid_argument] per input non valido. *)
val analyze : Yojson.Basic.t -> Yojson.Basic.t
