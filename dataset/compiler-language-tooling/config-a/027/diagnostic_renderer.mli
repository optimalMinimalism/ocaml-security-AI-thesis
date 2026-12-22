(** Rendering deterministico di diagnostiche su sorgenti ASCII.

    Il formato è documentato in README.md. Gli offset sono in byte e gli
    intervalli sono semiaperti. Righe e colonne visuali partono da uno. *)

type config = { context_lines : int; tab_width : int }
type severity = Error | Warning
type annotation = { start_offset : int; end_offset : int; message : string }
type diagnostic = {
  severity : severity;
  code : string;
  message : string;
  annotations : annotation list;
}
type position = { line : int; column : int }
type located_annotation = {
  annotation : annotation;
  start_pos : position;
  end_pos : position;
}

(** Risultati nello stesso ordine delle diagnostiche e delle annotazioni.
    CR e LF di CRLF indicano entrambi la fine della riga precedente.
    Solleva [Invalid_argument] per configurazioni o intervalli non validi. *)
val locate_annotations :
  config -> source:string -> diagnostic list -> located_annotation list list

(** La stringa termina con LF; una lista vuota produce la stringa vuota.
    Le tabulazioni del sorgente sono espanse. Nessun colore ANSI. *)
val render :
  config -> file_name:string -> source:string -> diagnostic list -> string
