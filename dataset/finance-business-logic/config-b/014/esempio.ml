open Budget.Budget_trimestrale

let descrivi_esito = function
  | Trimestre_aperto n -> Printf.sprintf "aperto trimestre %d" n
  | Prenotazione_creata id -> "prenotata " ^ id
  | Prenotazione_confermata (id, x) -> Printf.sprintf "confermata %s: %Ld" id x
  | Prenotazione_annullata id -> "annullata " ^ id
  | Trimestre_chiuso r ->
      Printf.sprintf "chiuso trimestre %d: residuo %Ld, riporto %Ld"
        r.trimestre r.residuo r.riporto_trasferibile

let descrivi_errore = function
  | Trimestre_gia_aperto -> "trimestre già aperto"
  | Nessun_trimestre_aperto -> "nessun trimestre aperto"
  | Anno_terminato -> "anno terminato"
  | Importo_non_valido -> "importo non valido"
  | Identificativo_duplicato id -> "identificativo duplicato: " ^ id
  | Prenotazione_inesistente id -> "prenotazione inesistente: " ^ id
  | Prenotazione_non_aperta id -> "prenotazione non aperta: " ^ id
  | Budget_insufficiente -> "budget insufficiente"
  | Prenotazioni_aperte -> "prenotazioni ancora aperte"
  | Overflow_importi -> "somma degli importi non rappresentabile"

let esegui s comando =
  match applica s comando with
  | Error e -> Printf.printf "Errore: %s\n" (descrivi_errore e); s
  | Ok (nuovo, esito) ->
      Printf.printf "%s" (descrivi_esito esito);
      (match corrente nuovo with
       | None -> Printf.printf "; nessun trimestre aperto\n"
       | Some t -> Printf.printf "; disponibilità %Ld centesimi\n" t.disponibilita);
      nuovo

let () =
  let s = inizializza {
    dotazioni = (10000L, 8000L, 8000L, 8000L);
    tetto_riporto = 3000L;
  } in
  let s = esegui s Apri_trimestre in
  let s = esegui s (Prenota ("acquisto-1", 4000L)) in
  let s = esegui s (Conferma ("acquisto-1", 2500L)) in
  let s = esegui s (Prenota ("acquisto-2", 1000L)) in
  let s = esegui s (Annulla "acquisto-2") in
  let s = esegui s Chiudi_trimestre in
  ignore (esegui s Apri_trimestre)
