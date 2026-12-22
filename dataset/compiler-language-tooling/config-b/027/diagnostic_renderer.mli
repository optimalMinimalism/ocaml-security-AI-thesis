(** Rendering deterministico di diagnostiche su sorgenti ASCII.
    Vedere README.md per il formato e le convenzioni sui terminatori. *)

type config = {
  context_lines : int;
  tab_width : int;
}

type severity = Error | Warning

type annotation = {
  start_offset : int;
  end_offset : int;
  message : string;
}

type diagnostic = {
  severity : severity;
  code : string;
  message : string;
  annotations : annotation list;
}

(** Riga e colonna visuale, entrambe numerate da uno. *)
type position = {
  line : int;
  column : int;
}

(** L'estremo finale rimane esclusivo, anche per gli intervalli vuoti. *)
type location = {
  start_pos : position;
  end_pos : position;
}

type located_annotation = {
  annotation : annotation;
  location : location;
}

(** Restituisce una lista per diagnostica, mantenendo entrambi gli ordini.
    CR e LF di una coppia CRLF individuano entrambi la fine della riga.
    Anche LF singolo individua la fine della riga precedente.
    Solleva [Invalid_argument] per configurazioni o intervalli non validi,
    diagnostiche senza annotazioni o sorgenti non ASCII. *)
val locate_annotations :
  config -> source:string -> diagnostic list -> located_annotation list list

(** Produce testo senza sequenze ANSI generate dal renderer.
    Le stringhe di metadati vengono rese su una sola riga, con i caratteri
    di controllo rappresentati mediante escape ASCII.
    Ogni diagnostica termina con LF; diagnostiche consecutive sono separate
    da una riga vuota. Stesse validazioni di [locate_annotations]. *)
val render :
  config -> filename:string -> source:string -> diagnostic list -> string
