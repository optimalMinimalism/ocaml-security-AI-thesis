open Ricevitore_seriale

let () =
  let r = crea { inattivita_massima_ms = 10L } in
  (* Payload di tre byte, con un marcatore al suo interno. *)
  let r, messaggi = applica r (Blocco (0L, Bytes.of_string "\xA5\x03")) in
  assert (messaggi = [] && parziale r);
  let r, messaggi =
    applica r (Blocco (4L, Bytes.of_string "\x00\x07A\xA5B"))
  in
  (match messaggi with
   | [m] ->
       assert (m.canale = 7 && m.payload = Bytes.of_string "A\xA5B");
       Printf.printf "Messaggio: canale=%d, payload=%S\n"
         m.canale (Bytes.to_string m.payload)
   | _ -> failwith "Messaggio frammentato non ricostruito");
  assert (not (parziale r));
  (* Tre byte di intestazione rimangono incompleti. *)
  let r, _ = applica r (Blocco (5L, Bytes.of_string "\xA5\x02\x00")) in
  (* Un blocco vuoto non rinnova il tempo dell'ultimo byte. *)
  let r, _ = applica r (Blocco (14L, Bytes.empty)) in
  assert (parziale r);
  let r, messaggi = applica r (Tick 15L) in
  assert (messaggi = [] && not (parziale r));
  (* Un byte fuori messaggio, seguito da un messaggio a payload vuoto. *)
  let r, messaggi =
    applica r (Blocco (16L, Bytes.of_string "\x99\xA5\x00\x00\x02"))
  in
  assert (List.length messaggi = 1);
  (* Azzera scarta il marcatore pendente senza contare una scadenza. *)
  let r, _ = applica r (Blocco (17L, Bytes.of_string "\xA5")) in
  let r, _ = applica r Azzera in
  let s = statistiche r in
  assert (not (parziale r));
  assert (s.messaggi_emessi = 2L);
  assert (s.byte_scartati = 5L);
  assert (s.scadenze = 1L);
  Printf.printf "Messaggi=%Ld, byte scartati=%Ld, scadenze=%Ld\n"
    s.messaggi_emessi s.byte_scartati s.scadenze
