open Js_of_ocaml

type coinquilino = { id : int; nome : string }
type spesa = {
  id : int;
  descrizione : string;
  centesimi : int64;
  pagante : int;
  partecipanti : int list;
}

let document = Dom_html.document
let append parent child = Dom.appendChild parent child
let text parent value = append parent (document##createTextNode (Js.string value))
let element tag = document##createElement (Js.string tag)
let attribute (el : #Dom_html.element Js.t) name value =
  el##setAttribute (Js.string name) (Js.string value)

let euro value =
  let negative = Int64.compare value 0L < 0 in
  let magnitude = if negative then Int64.neg value else value in
  Printf.sprintf "%s%s,%02d €"
    (if negative then "-" else "")
    (Int64.to_string (Int64.div magnitude 100L))
    (Int64.to_int (Int64.rem magnitude 100L))

let shares expense =
  let count = Int64.of_int (List.length expense.partecipanti) in
  let base = Int64.div expense.centesimi count in
  let remainder = Int64.to_int (Int64.rem expense.centesimi count) in
  List.mapi
    (fun index id -> id, Int64.add base (if index < remainder then 1L else 0L))
    expense.partecipanti

let total expenses =
  List.fold_left (fun sum expense -> Int64.add sum expense.centesimi) 0L expenses

let positive_cents raw =
  let raw = String.trim raw in
  if raw = "" || not (String.for_all (fun c -> c >= '0' && c <= '9') raw) then
    failwith "L'importo deve contenere soltanto cifre decimali.";
  let value =
    try Int64.of_string raw
    with Failure _ -> failwith "Importo troppo grande: supera il limite Int64."
  in
  if Int64.compare value 0L <= 0 then
    failwith "L'importo deve essere un numero intero positivo di centesimi.";
  value

let mount root =
  let people : coinquilino list ref = ref [] in
  let expenses : spesa list ref = ref [] in
  let next_person = ref 0 in
  let next_expense = ref 0 in
  let notice = element "p" in
  attribute notice "role" "alert";
  let error message =
    notice##.textContent := Js.some (Js.string message)
  in
  let guarded action =
    try action () with Failure message -> error message
  in
  let name id =
    match List.find_opt (fun (p : coinquilino) -> p.id = id) !people with
    | Some p -> p.nome
    | None -> "Coinquilino sconosciuto"
  in
  let used id =
    List.exists
      (fun expense -> expense.pagante = id || List.mem id expense.partecipanti)
      !expenses
  in
  let heading parent level title =
    let h = element level in
    text h title;
    append parent h
  in
  let input parent caption input_type =
    let label = element "label" in
    text label (caption ^ " ");
    let field = Dom_html.createInput document in
    attribute field "type" input_type;
    append label field;
    append parent label;
    append parent (element "br");
    field
  in
  let button parent caption action =
    let b = Dom_html.createButton document in
    attribute b "type" "button";
    text b caption;
    b##.onclick := Dom_html.handler (fun _ -> guarded action; Js._false);
    append parent b;
    b
  in
  let submit parent caption =
    let b = Dom_html.createButton document in
    attribute b "type" "submit";
    text b caption;
    append parent b
  in
  let rec render () =
    root##.textContent := Js.some (Js.string "");
    error "";
    heading root "h1" "Spese dell'appartamento";
    append root notice;
    heading root "h2" "Coinquilini";
    let roster = element "ul" in
    List.iter
      (fun (person : coinquilino) ->
        let row = element "li" in
        text row (person.nome ^ " ");
        let remove = button row "Rimuovi" (fun () ->
          if used person.id then
            failwith "Questo coinquilino compare in una spesa esistente.";
          people := List.filter (fun (p : coinquilino) -> p.id <> person.id) !people;
          render ())
        in
        remove##.disabled := Js.bool (used person.id);
        if used person.id then
          attribute remove "title" "Elimina prima le spese che coinvolgono questo coinquilino";
        append roster row)
      !people;
    append root roster;
    let person_form = Dom_html.createForm document in
    let person_name = input person_form "Nome" "text" in
    attribute person_name "required" "required";
    submit person_form "Aggiungi coinquilino";
    person_form##.onsubmit := Dom_html.handler (fun _ ->
      guarded (fun () ->
        let nome = String.trim (Js.to_string person_name##.value) in
        if nome = "" then failwith "Inserisci un nome.";
        if List.exists (fun (p : coinquilino) -> p.nome = nome) !people then
          failwith "Esiste già un coinquilino con questo nome.";
        let person = { id = !next_person; nome } in
        incr next_person;
        people := !people @ [person];
        render ());
      Js._false);
    append root person_form;
    heading root "h2" "Nuova spesa";
    if !people = [] then text root "Aggiungi almeno un coinquilino per registrare una spesa."
    else begin
      let form = Dom_html.createForm document in
      let description = input form "Descrizione" "text" in
      attribute description "required" "required";
      let amount = input form "Importo in centesimi interi" "text" in
      attribute amount "inputmode" "numeric";
      attribute amount "pattern" "[0-9]+";
      attribute amount "required" "required";
      let payer_label = element "label" in
      text payer_label "Pagante ";
      let payer = Dom_html.createSelect document in
      List.iter
        (fun (p : coinquilino) ->
          let option = element "option" in
          attribute option "value" (string_of_int p.id);
          text option p.nome;
          append payer option)
        !people;
      append payer_label payer;
      append form payer_label;
      let participants_box = element "fieldset" in
      let legend = element "legend" in
      text legend "Partecipanti (almeno uno)";
      append participants_box legend;
      let choices = List.map
        (fun (p : coinquilino) ->
          let label = element "label" in
          let checkbox = Dom_html.createInput document in
          attribute checkbox "type" "checkbox";
          append label checkbox;
          text label (" " ^ p.nome);
          append participants_box label;
          append participants_box (element "br");
          p.id, checkbox)
        !people
      in
      append form participants_box;
      text form "I centesimi residui seguono l'ordine di inserimento dei coinquilini.";
      append form (element "br");
      submit form "Registra spesa";
      form##.onsubmit := Dom_html.handler (fun _ ->
        guarded (fun () ->
          let descrizione = String.trim (Js.to_string description##.value) in
          if descrizione = "" then failwith "Inserisci una descrizione.";
          let centesimi = positive_cents (Js.to_string amount##.value) in
          let pagante = int_of_string (Js.to_string payer##.value) in
          let partecipanti = List.filter_map
            (fun (id, checkbox) -> if Js.to_bool checkbox##.checked then Some id else None)
            choices
          in
          if partecipanti = [] then failwith "Seleziona almeno un partecipante.";
          if Int64.compare centesimi (Int64.sub Int64.max_int (total !expenses)) > 0 then
            failwith "Il totale delle spese supererebbe il limite Int64.";
          let expense = { id = !next_expense; descrizione; centesimi; pagante; partecipanti } in
          incr next_expense;
          expenses := !expenses @ [expense];
          render ());
        Js._false);
      append root form
    end;
    heading root "h2" "Spese registrate";
    let expense_list = element "ul" in
    List.iter
      (fun expense ->
        let row = element "li" in
        let allocation = shares expense |> List.map
          (fun (id, cents) -> name id ^ ": " ^ euro cents) |> String.concat "; "
        in
        text row (expense.descrizione ^ " — " ^ euro expense.centesimi ^
                  " — pagante: " ^ name expense.pagante ^ " — quote: " ^ allocation ^ " ");
        ignore (button row "Elimina spesa" (fun () ->
          expenses := List.filter (fun e -> e.id <> expense.id) !expenses;
          render ()));
        append expense_list row)
      !expenses;
    append root expense_list;
    let total_line = element "p" in
    text total_line ("Totale spese: " ^ euro (total !expenses));
    append root total_line;
    heading root "h2" "Saldi";
    text root "Saldo positivo: credito. Saldo negativo: debito.";
    let table = element "table" in
    let header = element "tr" in
    List.iter (fun title ->
      let cell = element "th" in
      attribute cell "scope" "col";
      text cell title;
      append header cell)
      ["Coinquilino"; "Pagato"; "Quota dovuta"; "Saldo"];
    append table header;
    List.iter
      (fun (person : coinquilino) ->
        let paid, owed = List.fold_left
          (fun (paid, owed) expense ->
            let paid = if expense.pagante = person.id then
                Int64.add paid expense.centesimi else paid in
            let share = match List.assoc_opt person.id (shares expense) with
              | Some cents -> cents | None -> 0L in
            paid, Int64.add owed share)
          (0L, 0L) !expenses
        in
        let row = element "tr" in
        List.iter (fun value ->
          let cell = element "td" in
          text cell value;
          append row cell)
          [person.nome; euro paid; euro owed; euro (Int64.sub paid owed)];
        append table row)
      !people;
    append root table
  in
  render ()
