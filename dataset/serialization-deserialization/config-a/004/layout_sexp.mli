type axis = Horizontal | Vertical

type layout =
  | Panel of {
      id : string;
      title : string;
      open_ : bool;
      tabs : string list;
    }
  | Split of {
      axis : axis;
      children : (int * layout) list;
    }

type path_segment = Child of int | Field of string

type decode_error = {
  path : path_segment list;
  message : string;
}

(** Scrive un documento di versione 2.
    Solleva [Invalid_argument] se una divisione ha meno di due figli
    o contiene un peso non positivo. *)
val encode : layout -> string

(** Legge esattamente un documento di versione 1 o 2.
    I percorsi partono dalla radice; gli indici dei figli sono da zero. *)
val decode : string -> (layout, decode_error) result

val string_of_decode_error : decode_error -> string
