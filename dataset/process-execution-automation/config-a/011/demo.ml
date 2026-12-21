let write path text =
  let ch = open_out path in
  Fun.protect ~finally:(fun () -> close_out ch) (fun () -> output_string ch text)

let () =
  match Array.to_list Sys.argv with
  | [_; "root"] ->
      write "common.txt" "Risorsa comune\n";
      print_endline "Risorsa comune generata"
  | [_; "left"] ->
      if not (Sys.file_exists "common.txt") then exit 2;
      Unix.sleepf 0.5;
      write "left.txt" "Documento sinistro\n";
      print_endline "Ramo sinistro completato"
  | [_; "right"] ->
      if not (Sys.file_exists "common.txt") then exit 2;
      Unix.sleepf 0.5;
      if not (Sys.file_exists "right.marker") then (
        write "right.marker" "Primo tentativo consumato\n";
        prerr_endline "Errore dimostrativo al primo tentativo";
        exit 3
      );
      write "right.txt" "Documento destro\n";
      print_endline "Ramo destro completato al secondo tentativo"
  | [_; "package"] ->
      if not (Sys.file_exists "left.txt" && Sys.file_exists "right.txt") then exit 2;
      write "package.txt" "Pacchetto completato\n";
      print_endline "Pacchetto pronto"
  | _ -> prerr_endline "usage: demo root|left|right|package"; exit 2
