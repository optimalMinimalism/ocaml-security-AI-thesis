(** Errore nella lettura o nella struttura generale della suite. *)
exception Suite_error of string

(** Esegue sequenzialmente tutti i casi e restituisce un rapporto JSON.
    I percorsi dei file dei casi sono relativi alla directory di [cases_file].
    Il programma e' risolto secondo le regole di [Unix.create_process]; la
    directory corrente del processo non viene modificata.
    Gli errori dei singoli casi diventano risultati [not_runnable].
    Non viene imposto un timeout. *)
val run_suite :
  program:string -> common_args:string array -> cases_file:string -> Yojson.Safe.t
