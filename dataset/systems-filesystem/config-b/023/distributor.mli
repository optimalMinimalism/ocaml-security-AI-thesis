(** Distribuzione circolare di file regolari. Richiede accesso esclusivo alle
    directory coinvolte durante ogni chiamata: controllo dei conflitti e rename
    non costituiscono un'operazione atomica unica. *)

type assignment = {
  source : string;
  destination : string;
}

type move_status =
  | Moved
  | Conflict
  | Error of string

type file_result = {
  assignment : assignment;
  status : move_status;
  next_index : int;
}

type execution = {
  outcomes : file_result list;
  next_index : int;
}

(** Errori di validazione o di lettura dell'ingresso sono restituiti come
    [Error], prima di effettuare spostamenti. I percorsi restituiti sono assoluti.
    Le destinazioni devono essere non vuote, distinte anche dopo risoluzione
    dei collegamenti simbolici, e diverse dall'ingresso. *)
val preview :
  input:string -> destinations:string list -> start_index:int ->
  (assignment list, string) result

(** Crea ricorsivamente le destinazioni quando servono. Ogni conflitto o errore
    relativo a un file lascia invariato il turno e non interrompe la sequenza.
    [next_index] è l'indice da usare nella chiamata successiva. *)
val execute :
  input:string -> destinations:string list -> start_index:int ->
  (execution, string) result
