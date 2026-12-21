(** Parses command-line arguments and writes one JSON report to stdout.
    Returns 0 after analysis, including when filesystem errors are reported,
    or 2 for invalid command-line arguments. *)
val main : unit -> int
