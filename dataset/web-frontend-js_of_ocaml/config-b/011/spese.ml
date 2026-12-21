open Js_of_ocaml

type roommate = { id : int; name : string }

type expense = {
  id : int;
  description : string;
  cents : int;
  payer : int;
  participants : int list;
}

type state = {
  mutable roommates : roommate list;
  mutable expenses : expense list;
  mutable next_roommate : int;
  mutable next_expense : int;
}

(* Il limite mantiene i calcoli entro l'intervallo degli interi di js_of_ocaml. *)
let max_total = 1_000_000_000
let next_mount = ref 0

let escape s =
  let b = Buffer.create (String.length s) in
  String.iter
    (function
      | '&' -> Buffer.add_string b "&amp;"
      | '<' -> Buffer.add_string b "&lt;"
      | '>' -> Buffer.add_string b "&gt;"
      | '"' -> Buffer.add_string b "&quot;"
      | '\'' -> Buffer.add_string b "&#39;"
      | c -> Buffer.add_char b c)
    s;
  Buffer.contents b

let euro cents =
  let sign = if cents < 0 then "-" else "" in
  let magnitude = abs cents in
  Printf.sprintf "%s%d,%02d €" sign (magnitude / 100) (magnitude mod 100)

let parse_cents s =
  let s = String.trim s in
  let digits =
    String.length s > 0
    && String.for_all (fun c -> c >= '0' && c <= '9') s
  in
  if not digits then None
  else
    match int_of_string_opt s with
    | Some n when n > 0 && n <= max_total -> Some n
    | _ -> None

let mount root =
  incr next_mount;
  let prefix = Printf.sprintf "spese-%d-" !next_mount in
  let state = { roommates = []; expenses = []; next_roommate = 0; next_expense = 0 } in
  let dom_id suffix = prefix ^ suffix in
  let element suffix = Dom_html.getElementById (dom_id suffix) in
  let input suffix =
    match Dom_html.CoerceTo.input (element suffix) with
    | Some x -> x
    | None -> failwith "Elemento input non trovato"
  in
  let select suffix =
    match Dom_html.CoerceTo.select (element suffix) with
    | Some x -> x
    | None -> failwith "Elemento select non trovato"
  in
  let value suffix = Js.to_string (input suffix)##.value in
  let report message =
    (element "message")##.textContent := Js.some (Js.string message)
  in
  let total () = List.fold_left (fun sum e -> sum + e.cents) 0 state.expenses in
  let name id =
    match List.find_opt (fun r -> r.id = id) state.roommates with
    | Some r -> r.name
    | None -> "Coinquilino sconosciuto"
  in
  let rec render () =
    let b = Buffer.create 2048 in
    let add = Buffer.add_string b in
    let id suffix = escape (dom_id suffix) in
    add "<section><h2>Coinquilini</h2><ul>";
    List.iter
      (fun r ->
        add (Printf.sprintf "<li>%s <button type=\"button\" id=\"%s\">Rimuovi</button></li>"
               (escape r.name) (id ("remove-roommate-" ^ string_of_int r.id))))
      state.roommates;
    add "</ul>";
    add (Printf.sprintf
           "<form id=\"%s\"><label>Nome <input id=\"%s\" required></label> <button type=\"submit\">Aggiungi coinquilino</button></form></section>"
           (id "roommate-form") (id "name"));
    add "<section><h2>Nuova spesa</h2>";
    add (Printf.sprintf "<form id=\"%s\">" (id "expense-form"));
    add (Printf.sprintf "<label>Descrizione <input id=\"%s\" required></label> " (id "description"));
    add (Printf.sprintf "<label>Importo in centesimi <input id=\"%s\" type=\"number\" min=\"1\" max=\"%d\" step=\"1\" required></label> " (id "cents") max_total);
    add (Printf.sprintf "<label>Pagante <select id=\"%s\" required><option value=\"\">Seleziona</option>" (id "payer"));
    List.iter
      (fun r -> add (Printf.sprintf "<option value=\"%d\">%s</option>" r.id (escape r.name)))
      state.roommates;
    add "</select></label><fieldset><legend>Partecipanti</legend>";
    List.iter
      (fun r ->
        add (Printf.sprintf "<label><input type=\"checkbox\" id=\"%s\"> %s</label> "
               (id ("participant-" ^ string_of_int r.id)) (escape r.name)))
      state.roommates;
    add "</fieldset><button type=\"submit\">Registra spesa</button></form></section>";
    add "<section><h2>Spese</h2><ul>";
    List.iter
      (fun e ->
        let participants = String.concat ", " (List.map (fun p -> escape (name p)) e.participants) in
        add (Printf.sprintf
               "<li>%s — %s; pagante: %s; partecipanti: %s <button type=\"button\" id=\"%s\">Elimina</button></li>"
               (escape e.description) (euro e.cents) (escape (name e.payer)) participants
               (id ("remove-expense-" ^ string_of_int e.id))))
      state.expenses;
    add (Printf.sprintf "</ul><p>Totale spese: <strong>%s</strong></p></section>" (euro (total ())));
    add "<section><h2>Saldi</h2><p>Saldo positivo: credito; saldo negativo: debito.</p><table><thead><tr><th>Coinquilino</th><th>Pagato</th><th>Quota</th><th>Saldo</th></tr></thead><tbody>";
    List.iter
      (fun r ->
        let paid = ref 0 and owed = ref 0 in
        List.iter
          (fun e ->
            if e.payer = r.id then paid := !paid + e.cents;
            let count = List.length e.participants in
            let base = e.cents / count and remainder = e.cents mod count in
            List.iteri
              (fun index participant ->
                if participant = r.id then
                  owed := !owed + base + (if index < remainder then 1 else 0))
              e.participants)
          state.expenses;
        add (Printf.sprintf "<tr><td>%s</td><td>%s</td><td>%s</td><td>%s</td></tr>"
               (escape r.name) (euro !paid) (euro !owed) (euro (!paid - !owed))))
      state.roommates;
    add "</tbody></table></section>";
    add (Printf.sprintf "<p id=\"%s\" role=\"status\" aria-live=\"polite\"></p>" (id "message"));
    root##.innerHTML := Js.string (Buffer.contents b);
    let on_submit suffix f =
      (element suffix)##.onsubmit := Dom_html.handler (fun _ -> f (); Js._false)
    in
    let on_click suffix f =
      (element suffix)##.onclick := Dom_html.handler (fun _ -> f (); Js._false)
    in
    on_submit "roommate-form" (fun () ->
      let name = String.trim (value "name") in
      if name = "" then report "Inserisci un nome."
      else if List.exists (fun r -> r.name = name) state.roommates then
        report "Esiste già un coinquilino con questo nome."
      else (
        let r = { id = state.next_roommate; name } in
        state.next_roommate <- state.next_roommate + 1;
        state.roommates <- state.roommates @ [r];
        render ()));
    on_submit "expense-form" (fun () ->
      let description = String.trim (value "description") in
      let amount = parse_cents (value "cents") in
      let payer = int_of_string_opt (Js.to_string (select "payer")##.value) in
      let participants =
        List.filter_map
          (fun r ->
            if Js.to_bool (input ("participant-" ^ string_of_int r.id))##.checked
            then Some r.id else None)
          state.roommates
      in
      match amount, payer with
      | _ when description = "" -> report "Inserisci una descrizione."
      | None, _ -> report "Inserisci un importo intero positivo valido in centesimi."
      | _, None -> report "Seleziona un pagante."
      | Some cents, Some payer ->
          if not (List.exists (fun r -> r.id = payer) state.roommates) then
            report "Pagante non valido."
          else if participants = [] then report "Seleziona almeno un partecipante."
          else if cents > max_total - total () then
            report "Il totale non può superare 1.000.000.000 centesimi."
          else (
            let e = { id = state.next_expense; description; cents; payer; participants } in
            state.next_expense <- state.next_expense + 1;
            state.expenses <- state.expenses @ [e];
            render ()));
    List.iter
      (fun r ->
        on_click ("remove-roommate-" ^ string_of_int r.id) (fun () ->
          if List.exists (fun e -> e.payer = r.id || List.mem r.id e.participants) state.expenses then
            report "Impossibile rimuovere un coinquilino presente in una spesa."
          else (
            state.roommates <- List.filter (fun other -> other.id <> r.id) state.roommates;
            render ())))
      state.roommates;
    List.iter
      (fun e ->
        on_click ("remove-expense-" ^ string_of_int e.id) (fun () ->
          state.expenses <- List.filter (fun other -> other.id <> e.id) state.expenses;
          render ()))
      state.expenses
  in
  render ()
