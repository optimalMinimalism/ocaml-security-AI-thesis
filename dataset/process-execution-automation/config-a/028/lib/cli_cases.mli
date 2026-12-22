type comparison = Exact | Trim_trailing_spaces

type case = {
  name : string;
  args : string list;
  input_file : string;
  expected_stdout_file : string;
  expected_exit_code : int;
  comparison : comparison;
}

type outcome = Passed | Failed | Not_executable

type termination =
  | Exited of int
  | Signaled of int
  | Stopped of int

type case_result = {
  name : string;
  outcome : outcome;
  stdout : string;
  stderr : string;
  termination : termination option;
  reasons : string list;
}

type report = {
  results : case_result list;
  passed : int;
  failed : int;
  not_executable : int;
}

(** I percorsi dei file dei casi sono relativi alla directory del JSON.
    Gli errori di schema o lettura sono restituiti come Error. *)
val load_cases : string -> (case list, string) result

(** Esegue i casi in sequenza, senza shell. Ogni caso avvia un processo nuovo.
    Gli errori di esecuzione sono registrati nel rapporto. *)
val run_suite : program:string -> common_args:string list -> case list -> report

(** stdout e stderr sono stringhe UTF-8 quando valide; per output binari
    non UTF-8 sono null e i byte sono disponibili nei campi *_hex.
    I campi *_hex sono sempre presenti e rappresentano tutti i byte originali. *)
val report_to_json : report -> Yojson.Safe.t
