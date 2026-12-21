(** Analizza un grafo di chiamate dirette.

    Gli archi sono coppie JSON [chiamante, chiamata]. Le componenti sono
    ordinate per id; component_order contiene gli id in ordine di dipendenza,
    con le componenti chiamate prima delle chiamanti. shortest_paths contiene
    soltanto funzioni definite raggiungibili.

    @raise Invalid_argument se il JSON non rispetta lo schema di input. *)
val analyze : Yojson.Basic.t -> Yojson.Basic.t
