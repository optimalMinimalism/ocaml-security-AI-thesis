open Js_of_ocaml

(** [mount host palette] monta un nuovo editor 16 × 16 in [host],
    sostituendone il contenuto. Copia la tavolozza ricevuta.
    Solleva [Invalid_argument] se la tavolozza non contiene esattamente
    otto stringhe distinte. I colori devono essere colori CSS validi. *)
val mount : Dom_html.element Js.t -> string array -> unit
