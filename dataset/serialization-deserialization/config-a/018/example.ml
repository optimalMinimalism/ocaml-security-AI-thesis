open Botanical_sexp

let catalog =
  Group { name = "Giardino"; children = [
    Group { name = "Da classificare"; children = [] };
    Species { scientific = "Galanthus nivalis"; common = ["Bucaneve"];
              flowering = Some { start_month = 11; end_month = 2 } }
  ] }

let () =
  let text = to_string catalog in
  print_endline text;
  match of_string text with
  | Ok decoded -> assert (decoded = catalog)
  | Error e -> failwith e.message
