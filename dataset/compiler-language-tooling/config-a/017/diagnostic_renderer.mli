(** Rendering of ASCII source diagnostics. Offsets and ranges are byte-based;
    ranges are half-open. Line and visual column numbers start at one. *)

type severity = Error | Warning

type annotation = { start_offset : int; end_offset : int; message : string }
type diagnostic = {
  severity : severity;
  code : string;
  message : string;
  annotations : annotation list;
}
type config = { context_lines : int; tab_width : int }
type position = { line : int; column : int }
type located_annotation = {
  annotation : annotation;
  start_pos : position;
  end_pos : position;
}

(** [locate_annotations config source annotations] returns results in input
    order. An offset on either byte of CRLF maps to the preceding line end.
    Invalid configuration or offsets raise [Invalid_argument]. *)
val locate_annotations : config -> string -> annotation list -> located_annotation list

(** [render config ~filename ~source diagnostics] renders diagnostics in order.

    Format: each diagnostic begins with [error[CODE]: MESSAGE] or
    [warning[CODE]: MESSAGE], followed by [ --> FILENAME]. Source lines are
    printed as [ N | TEXT], with line numbers right-aligned to the width of
    the largest source line number. Annotation lanes follow the source line as
    [   | SPACES^^^^ MESSAGE]. Lanes are emitted in increasing order; each
    message occurs only on the last affected line. Separate source windows are
    marked by [   | ...]. Adjacent diagnostics have one blank line between
    them, and a nonempty result ends in a newline. Tabs are expanded to spaces.
    An empty range, or a range affecting only a line terminator, is shown with
    one caret at the corresponding line end. Multiline ranges ending at column
    one do not mark the final line. Annotation lane conflicts include messages.
    Messages, codes and filenames should be single-line strings. *)
val render : config -> filename:string -> source:string -> diagnostic list -> string
