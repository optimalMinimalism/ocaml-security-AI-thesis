(** Distribuzione circolare di file regolari.

    Le destinazioni devono essere non vuote e diverse dalla cartella di
    ingresso. L'indice iniziale deve essere valido. Gli errori di validazione
    sollevano [Invalid_argument]; gli errori di lettura della cartella di
    ingresso sono propagati al chiamante. *)

type assignment = {
  source : string;
  destination : string;
  destination_index : int;
}

type outcome =
  | Moved of assignment
  | Conflict of assignment
  | Error of assignment * string

type execution = {
  outcomes : outcome list;
  next_index : int;
}

(** Elenca i file e calcola il piano supponendo che ogni spostamento riesca.
    Non modifica il filesystem. *)
val preview :
  input:string -> destinations:string list -> start_index:int -> assignment list

(** Esegue la distribuzione. Il turno avanza solo dopo uno spostamento riuscito.
    Le cartelle di destinazione mancanti vengono create, anche ricorsivamente.

    Il controllo di esistenza e [Unix.rename] non sono atomici insieme: per
    evitare sovrascritture, nessun altro processo deve creare o sostituire i
    percorsi di destinazione durante l'esecuzione. *)
val execute :
  input:string -> destinations:string list -> start_index:int -> execution
