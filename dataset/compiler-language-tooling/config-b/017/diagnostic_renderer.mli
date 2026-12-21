(** Rendering of ASCII source diagnostics. Offsets and ranges are byte-based.
    A range is half-open. Positions are one-based visual coordinates; a tab
    advances to the next multiple of [tab_width] measured from column zero.
    CRLF is one line break, and offsets at either byte map to the end of the
    preceding line. A standalone CR is an ordinary source character.

    Each diagnostic is rendered as [severity[code]: message], followed by
    [ --> filename:line:column], then numbered source lines and underline
    rows. Line-number fields are right-aligned to the width of the largest
    displayed line number. An underline row has the form [   |   ^^^ message].
    Each annotation gets its own row for each affected source line, in input
    order; this is equivalent to assigning the first available lane when a
    lane remains occupied by its underline and message. Messages occur only
    on the last affected line. Empty ranges and newline-only portions have a
    single caret. Context windows are merged when adjacent or overlapping;
    separated windows have a [   | ...] row between them. Diagnostics are
    separated by one blank line. The result ends in a newline. *)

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
  start_position : position;
  end_position : position;
}

(** [locate_annotations config source diagnostic] preserves annotation order.
    Raises [Invalid_argument] for an invalid configuration, a reversed or
    out-of-bounds interval, or a diagnostic without annotations. *)
val locate_annotations : config -> string -> diagnostic -> located_annotation list

(** [render config ~filename ~source diagnostics] renders diagnostics in order.
    The empty diagnostic list renders as the empty string. The same validation
    as [locate_annotations] applies. *)
val render : config -> filename:string -> source:string -> diagnostic list -> string
