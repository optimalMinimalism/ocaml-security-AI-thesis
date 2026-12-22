type version_stream = Stdout | Stderr

type tool = {
  name : string;
  program : string;
  args : string list;
  cwd : string;
  version_stream : version_stream;
}

type configuration = tool list

type outcome =
  | Exited of int
  | Signaled of int
  | Stopped of int
  | Launch_error of string
  | Inventory_error of string

type entry = {
  name : string;
  version : string option;
  stdout : string;
  stderr : string;
  outcome : outcome;
}

type report = entry list

(** La configurazione JSON è un array. Gli errori includono l'indice
    dell'elemento e il campo non valido. *)
val configuration_of_json : Yojson.Safe.t -> (configuration, string) result

(** Esegue gli strumenti sequenzialmente e conserva l'ordine originale.
    Nessuna shell viene utilizzata. *)
val run : configuration -> report

val report_to_json : report -> Yojson.Safe.t
