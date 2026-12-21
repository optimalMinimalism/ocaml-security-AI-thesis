type part =
  | Text of { subtype : [ `Plain | `Html ]; content : string }
  | Attachment of { media_type : string; filename : string; content : string }
  | Multipart of { subtype : [ `Mixed | `Alternative ]; children : part list }

type message = {
  from : string;
  recipients : string list;
  subject : string;
  body : part;
}

type phase = Headers | Structure | Encoding | Serialization | Modification

type error = { path : int list; phase : phase; detail : string }

val parse : string -> (message, error) result
val render : message -> (string, error) result
val replace_leaf : message -> int list -> part -> (message, error) result
