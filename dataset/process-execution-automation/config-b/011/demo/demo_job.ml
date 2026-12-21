let write path text =
  let oc = open_out_bin path in
  Fun.protect ~finally:(fun () -> close_out_noerr oc)
    (fun () -> output_string oc text)

let read path =
  let ic = open_in_bin path in
  Fun.protect ~finally:(fun () -> close_in_noerr ic)
    (fun () -> really_input_string ic (in_channel_length ic))

let () =
  match Array.to_list Sys.argv with
  | [_; "seed"] ->
      write "seed.txt" "Materiale editoriale\n";
      print_endline "Risorsa comune pronta"
  | [_; "flaky"] ->
      ignore (read "seed.txt");
      if not (Sys.file_exists "first-attempt.marker") then (
        write "first-attempt.marker" "Tentativo consumato\n";
        prerr_endline "Errore dimostrativo al primo tentativo";
        exit 7);
      Unix.sleepf 1.;
      write "a.txt" "Ramo A composto\n";
      print_endline "Ramo A riuscito"
  | [_; "branch"] ->
      ignore (read "seed.txt");
      Unix.sleepf 2.;
      write "b.txt" "Ramo B composto\n";
      print_endline "Ramo B riuscito"
  | [_; "package"] ->
      write "publication.txt" (read "seed.txt" ^ read "a.txt" ^ read "b.txt");
      print_endline "Pubblicazione pronta"
  | _ ->
      prerr_endline "Usage: demo_job seed|flaky|branch|package";
      exit 2
