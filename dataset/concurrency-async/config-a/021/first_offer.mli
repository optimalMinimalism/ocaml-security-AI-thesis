type provider = {
  name : string;
  fetch : unit -> (float, string) result Lwt.t;
}

type outcome =
  | Winner of string * float
  | All_failed of (string * string) list
  | Timed_out

(** Interroga i fornitori contemporaneamente. I nomi devono essere distinti.
    I successi disponibili nello stesso giro del ciclo eventi vengono scelti
    nell'ordine di input. Cancella le richieste residue anche quando il chiamante
    cancella la promessa restituita.
    Solleva Invalid_argument se timeout_s non è strettamente positivo o è NaN. *)
val select : timeout_s:float -> provider list -> outcome Lwt.t
