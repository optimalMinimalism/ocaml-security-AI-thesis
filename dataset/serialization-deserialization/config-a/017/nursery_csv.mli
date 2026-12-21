type plant = {
  codice : string;
  denominazione : string;
  quantita : int;
  prezzo : int option;
}

type import_error = {
  record : int;
  column : string;
  message : string;
}

type import_report = {
  plants : plant list;
  errors : import_error list;
}

val import_csv : string -> (import_report, string) result
val export_csv : plant list -> string
