(** Distribuzione circolare di file regolari, senza seguire i collegamenti
    simbolici presenti nella cartella di ingresso.

    Le destinazioni devono essere non vuote, diverse tra loro e dall'ingresso.
    [start_index] deve appartenere all'intervallo degli indici delle destinazioni.
    I percorsi restituiti sono assoluti.

    Argomenti non validi sollevano [Invalid_argument]. Gli errori di accesso,
    validazione e lettura iniziale delle cartelle possono sollevare
    [Unix.Unix_error] o [Sys_error], prima di qualsiasi spostamento.

    L'esecuzione richiede accesso esclusivo alle cartelle coinvolte: il controllo
    dei conflitti e [Unix.rename] non costituiscono un'operazione atomica. *)

type assignment = {
  source : string;
  destination : string;
  destination_index : int;
}

type filesystem_error = {
  code : Unix.error;
  operation : string;
  argument : string;
}

type outcome =
  | Moved
  | Conflict
  | Error of filesystem_error

type file_result = {
  assignment : assignment;
  outcome : outcome;
  next_index : int;
}

type execution = {
  results : file_result list;
  next_index : int;
}

(** Piano ordinato per nome del file sorgente; assume tutti gli spostamenti
    riusciti. Non crea cartelle e non modifica il filesystem. *)
val preview :
  input_dir:string ->
  destinations:string list ->
  start_index:int ->
  assignment list

(** Elabora i file nello stesso ordine di [preview], ricalcolando la
    destinazione dopo ogni esito. Solo [Moved] fa avanzare il turno.
    Gli errori relativi a un singolo spostamento sono restituiti nei risultati.
    Crea ricorsivamente le cartelle di destinazione quando necessarie.
    Un percorso di destinazione esistente, anche se collegamento simbolico
    interrotto o cartella, produce [Conflict]. *)
val execute :
  input_dir:string ->
  destinations:string list ->
  start_index:int ->
  execution
