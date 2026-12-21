(** Esegue al massimo una copia. Restituisce la coda e l'ID selezionato.
    Gli errori di copia/pubblicazione diventano uno stato failed persistente. *)
val step : string -> Model.t -> Model.t * string option
