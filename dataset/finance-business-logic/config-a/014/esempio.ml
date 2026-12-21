open Budget_trimestrale

let descrivi = function
  | Trimestre_aperto n -> Printf.sprintf "Aperto trimestre %d" n
  | Prenotazione_creata id -> "Prenotata " ^ id
  | Prenotazione_confermata id -> "Confermata " ^ id
  | Prenotazione_annullata id -> "Annullata " ^ id
  | Trimestre_chiuso r ->
      Printf.sprintf "Chiuso trimestre %d: spesa %Ld, residuo %Ld, riporto %Ld"
        r.trimestre r.spesa_effettiva r.residuo r.riporto_trasferibile

let esegui stato comando =
  match applica stato comando with
  | Error _ -> failwith "Errore funzionale inatteso nell'esempio"
  | Ok (nuovo, esito) ->
      let saldo = match disponibilita nuovo with
        | None -> "nessun trimestre aperto"
        | Some x -> Printf.sprintf "%Ld centesimi" x in
      Printf.printf "%s; disponibilità: %s\n" (descrivi esito) saldo;
      nuovo

let () =
  let config = { dotazioni = (10000L, 8000L, 8000L, 8000L);
                 tetto_riporto = 3000L } in
  let stato = inizializza config in
  ignore (List.fold_left esegui stato
    [ Apri; Prenota ("A", 4000L); Conferma ("A", 2500L);
      Prenota ("B", 1000L); Annulla "B"; Chiudi; Apri ])
