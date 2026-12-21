type provider = {
  name : string;
  fetch : unit -> (float, string) result Lwt.t;
}

type outcome =
  | Winner of string * float
  | All_failed of (string * string) list
  | Timed_out

(** Interroga tutti i fornitori e cancella le richieste residue alla fine.
    I successi disponibili nello stesso passaggio del ciclo eventi sono
    selezionati nell'ordine di input. Gli errori conservano tale ordine.
    La cancellazione della promessa restituita cancella anche le richieste.
    Solleva [Invalid_argument] se il timeout non è finito e positivo.
    I nomi dei fornitori devono essere distinti. *)
val select : timeout_s:float -> provider list -> outcome Lwt.t
