(** Incremental SMTP reply parser. Requires OCaml 5.x and only the standard
    library. Offsets count bytes from zero, across all calls to [feed]. *)

type reply = { code : int; texts : string list }

type error_reason =
  | Invalid_code
  | Invalid_separator
  | Bare_lf
  | Cr_not_followed_by_lf
  | Inconsistent_code of { expected : int; received : int }
  | Truncated_line
  | Unterminated_multiline of { code : int }

type parse_error = { reason : error_reason; offset : int }

type item = Reply of reply | Error of parse_error

type t

val create : unit -> t
val feed : t -> string -> item list
val finish : t -> item list

(** Error offsets identify the offending byte: a bare LF; the CR not followed
    by LF; the first invalid digit or out-of-range code's first byte; an invalid
    separator; or the first byte of an inconsistent code. At end of stream,
    truncation and unterminated multiline errors use the offset immediately
    after the last byte received. A partial line takes precedence over an
    unterminated multiline reply. After an error or [finish], subsequent calls
    return the empty list. *)
