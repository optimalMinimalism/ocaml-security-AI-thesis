type summary = { part_count : int64; total_bytes : int64 }

exception Error of string * string
(** [Error (path, message)] identifica il percorso interessato. *)

val split : source:string -> output_dir:string -> max_bytes:int64 -> summary
(** Crea una directory nuova, le parti e index.json. Non rimuove i file
    già scritti in caso di errore. *)

val join : index_path:string -> destination:string -> summary
(** Valida indice, somma delle dimensioni e dimensioni effettive di tutte
    le parti prima di creare la destinazione con creazione esclusiva. *)

val summary_json : summary -> Yojson.Safe.t
