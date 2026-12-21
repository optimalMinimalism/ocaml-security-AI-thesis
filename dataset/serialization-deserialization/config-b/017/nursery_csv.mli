type plant = {
  codice : string;
  denominazione : string;
  quantita : int;
  prezzo : int option;
}

type import_error = {
  record : int;
  colonna : string;
  messaggio : string;
}

type import_report = {
  piante : plant list;
  errori : import_error list;
}

val import_csv : string -> (import_report, string) result
val export_csv : plant list -> string
