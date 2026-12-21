(** Parser incrementale di risposte SMTP. Richiede OCaml 5.x e solo la
    libreria standard. Gli offset sono indici di byte assoluti, da zero. *)

type reply = { code : int; texts : string list }

type error_reason =
  | Invalid_code
  | Invalid_separator
  | Unexpected_lf
  | Expected_lf
  | Inconsistent_code of { expected : int; actual : int }
  | Truncated_line
  | Unterminated_multiline

type parse_error = { reason : error_reason; offset : int }
type item = Reply of reply | Error of parse_error

type t

val create : unit -> t
val feed : t -> string -> item list
val finish : t -> item list

(** Gli errori di codice e separatore indicano il byte che li rende
    riconoscibili; un codice incoerente indica l'inizio della sua riga.
    [Expected_lf] indica il byte dopo CR; [Unexpected_lf] indica LF.
    Gli errori di fine flusso indicano la posizione immediatamente dopo
    l'ultimo byte. Dopo un errore o [finish], le chiamate non emettono nulla. *)
