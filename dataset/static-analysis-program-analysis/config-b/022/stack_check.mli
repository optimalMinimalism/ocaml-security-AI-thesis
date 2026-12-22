(** Verifica delle altezze dello stack, inizialmente vuoto. *)

type instruction =
  | Push of int
  | Pop
  | Dup
  | Add
  | Jump of int
  | Jump_if_zero of int
  | Return

type edge_kind =
  | Sequential
  | Unconditional_jump
  | Conditional_taken
  | Conditional_fallthrough

type edge = {
  source : int;
  target : int;
  kind : edge_kind;
}

type incoming = Entry | Via of edge

type contribution = {
  incoming : incoming;
  height : int;
}

type height_state =
  | Unreached
  | Known of int
  | Conflict

type diagnostic =
  | Underflow of {
      index : int;
      required : int;
      available : int;
    }
  | Height_conflict of {
      index : int;
      contributions : contribution list;
    }
  | Fallthrough_out_of_bounds of { index : int }

type report = {
  successors : edge list array;
  heights : height_state array;
  incoming_heights : contribution list array;
  diagnostics : diagnostic list;
  unreachable : int list;
  max_height : int option;
}

(** [check program] analizza un programma con ingresso all'indice zero.

    [successors] contiene solo archi interni all'array. Le prosecuzioni
    mancanti sono diagnostiche per le istruzioni strutturalmente raggiungibili.
    [unreachable] dipende esclusivamente dal grafo, non dagli errori di stack.

    [heights] descrive l'altezza in ingresso: [Unreached] significa assenza
    di contributi numerici, non necessariamente irraggiungibilita strutturale.
    Un conflitto e assorbente. I contributi gia emessi sono conservati, senza
    ritrattazione; dopo un conflitto non vengono emessi nuovi contributi.
    [incoming_heights] comprende anche il contributo iniziale [Entry] di zero.

    Le diagnostiche sono ordinate per indice, poi per tipo e contenuto.
    Per ogni altezza ricevuta insufficiente viene prodotto un [Underflow],
    anche se l'istruzione e in conflitto. Nessun consumo insufficiente propaga.
    [max_height] e presente solo in assenza di diagnostiche.

    @raise Invalid_argument se l'array e vuoto o un salto e fuori intervallo. *)
val check : instruction array -> report
