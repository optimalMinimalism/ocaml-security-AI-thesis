open Ricevitore_seriale

let () =
  let iniziale = crea { inattivita_ms = 10L } in
  (* Payload di tre byte, canale 7: il marcatore nel payload è normale. *)
  let s1, m1 = applica iniziale
      (Blocco (0L, Bytes.of_string "\xA5\x03")) in
  assert (m1 = [] && parziale s1);
  let s2, m2 = applica s1
      (Blocco (4L, Bytes.of_string "\x00\x07A\xA5B")) in
  (match m2 with
   | [m] ->
       assert (m.canale = 7);
       assert (Bytes.equal m.payload (Bytes.of_string "A\xA5B"));
       Printf.printf "Messaggio: canale=%d, payload=%S\n"
         m.canale (Bytes.to_string m.payload)
   | _ -> assert false);
  assert (not (parziale s2));
  (* Un nuovo messaggio resta incompleto. *)
  let s3, _ = applica s2
      (Blocco (5L, Bytes.of_string "\xA5\x02\x00\x09X")) in
  (* Il blocco vuoto non rinnova l'ultimo byte, ricevuto a 5 ms. *)
  let s4, _ = applica s3 (Blocco (12L, Bytes.empty)) in
  let s5, scaduti = applica s4 (Tick 15L) in
  assert (scaduti = [] && not (parziale s5));
  (* Un byte fuori messaggio, poi un messaggio a payload vuoto. *)
  let s6, m6 = applica s5
      (Blocco (16L, Bytes.of_string "Z\xA5\x00\x00\x02")) in
  assert (List.length m6 = 1);
  let s7, _ = applica s6 (Blocco (17L, Bytes.of_string "\xA5")) in
  let finale, _ = applica s7 Azzera in
  let st = statistiche finale in
  assert (st.messaggi_emessi = 2L);
  assert (st.byte_scartati = 7L);
  assert (st.scadenze = 1L);
  assert (not (parziale finale));
  (* Gli stati precedenti rimangono utilizzabili. *)
  assert (parziale s3);
  Printf.printf "Messaggi=%Ld, byte scartati=%Ld, scadenze=%Ld\n"
    st.messaggi_emessi st.byte_scartati st.scadenze
