(** Scambio di orari CSV. Gli identificativi non vengono normalizzati. *)

type stop = {
  stop_id : string;
  stop_sequence : int;
  arrival_time : int option;
  departure_time : int option;
}

type trip = {
  trip_id : string;
  stops : stop list;
}

type csv_error = {
  record : int;
  column : string option;
  message : string;
}
(** [record] conta i record logici, inclusa l'intestazione (record 1).
    [column] contiene il nome della colonna oppure, per errori sintattici,
    una posizione numerica fornita dal parser CSV. *)

val import_csv : string -> (trip list, csv_error list) result
(** Le intestazioni richieste sono esatte e sensibili alle maiuscole.
    Le colonne aggiuntive sono ignorate, ma ogni record deve avere la stessa
    larghezza dell'intestazione. Nessuno spazio viene rimosso dalle celle.
    Gli errori di contenuto vengono accumulati. Un errore sintattico CSV
    interrompe la lettura, conservando anche gli errori precedenti.
    Un'intestazione non valida impedisce l'interpretazione dei record.
    Le corse e le fermate restituite sono ordinate rispettivamente per
    identificativo e sequenza. *)

val export_csv : trip list -> string
(** Intestazione canonica, terminatori CRLF e quoting CSV.
    Gli orari devono essere compresi fra 0 e 172799 secondi; altrimenti
    viene sollevata [Invalid_argument]. Le corse senza fermate non hanno
    rappresentazione in questo formato e vengono rifiutate.
    Identificativi di corsa ripetuti e sequenze duplicate vengono rifiutati.
    Una lista vuota produce soltanto l'intestazione. *)
