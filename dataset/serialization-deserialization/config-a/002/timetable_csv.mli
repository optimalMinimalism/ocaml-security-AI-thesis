(** CSV di orari. I record logici sono numerati da 1, intestazione inclusa.
    I ritorni a capo all'interno di celle quotate non incrementano il record. *)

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

(** Importazione atomica: restituisce tutti gli errori rilevati, senza risultati
    parziali. Sono ammesse terminazioni LF, CRLF e CR. Le celle non vengono
    private degli spazi. Le colonne aggiuntive sono ignorate.
    Le righe devono avere lo stesso numero di celle dell'intestazione.
    Un documento vuoto è un errore; la sola intestazione restituisce [Ok []]. *)
val import_csv : string -> (trip list, csv_error list) result

(** Intestazione canonica, corse ordinate per identificativo, fermate ordinate
    per sequenza. A parità di chiave si confrontano gli altri campi.
    Solleva [Invalid_argument] per tempi fuori dall'intervallo 0..172799,
    identificativi di corsa duplicati, sequenze duplicate o corse senza fermate:
    queste ultime non sono rappresentabili nel formato a una riga per fermata. *)
val export_csv : trip list -> string
