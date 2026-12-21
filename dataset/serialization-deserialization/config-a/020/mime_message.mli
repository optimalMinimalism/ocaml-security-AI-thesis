type part =
  | Text_plain of string
  | Text_html of string
  | Attachment of { content_type : string; filename : string; data : string }
  | Alternative of part list
  | Mixed of part list

type message = { from : string; recipients : string list; subject : string; body : part }

type error = { path : int list; phase : string; detail : string }

val parse : string -> (message, error) result
val render : message -> (string, error) result
val replace_leaf : message -> int list -> part -> (message, error) result
