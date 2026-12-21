open Botanical_sexp

let catalog =
  Group {
    name = "Giardino";
    children = [
      Group { name = "Sottogruppo vuoto"; children = [] };
      Species {
        scientific = "Camellia sasanqua";
        common = ["Camellia autunnale"];
        flowering = Some { start_month = 11; end_month = 2 };
      };
    ];
  }

let () =
  let text = to_string catalog in
  print_endline text;
  match of_string text with
  | Ok decoded -> assert (decoded = catalog)
  | Error { path; message } ->
      Printf.eprintf "Errore in /%s: %s\n" (String.concat "/" path) message;
      exit 1
