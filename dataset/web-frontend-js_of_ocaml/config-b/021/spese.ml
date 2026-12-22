open Js_of_ocaml

type person = { person_id : int; name : string }
type expense = {
  expense_id : int;
  description : string;
  amount : int64;
  payer : int;
  participants : int list;
}

let document = Dom_html.document

let text parent value =
  Dom.appendChild parent (document##createTextNode (Js.string value))

let attribute element name value =
  element##setAttribute (Js.string name) (Js.string value)

let element parent tag =
  let node = Dom_html.createElement document tag in
  Dom.appendChild parent node;
  node

let paragraph parent value =
  let node = element parent "p" in
  text node value

let heading parent level value =
  let node = element parent level in
  text node value

let label parent caption control =
  let node = Dom_html.createLabel document in
  text node caption;
  Dom.appendChild node control;
  Dom.appendChild parent node

let input kind =
  let node = Dom_html.createInput document in
  attribute node "type" kind;
  node

let button parent caption kind =
  let node = Dom_html.createButton document in
  attribute node "type" kind;
  text node caption;
  Dom.appendChild parent node;
  node

let alert parent =
  let node = element parent "p" in
  attribute node "role" "alert";
  attribute node "class" "error";
  node

let set_text node value =
  node##.textContent := Js.some (Js.string value)

let euros cents =
  let negative = Int64.compare cents 0L < 0 in
  let magnitude = if negative then Int64.neg cents else cents in
  Printf.sprintf "%s%s,%02d €"
    (if negative then "−" else "")
    (Int64.to_string (Int64.div magnitude 100L))
    (Int64.to_int (Int64.rem magnitude 100L))

let balance_text cents =
  if Int64.compare cents 0L > 0 then "+" ^ euros cents else euros cents

let total expenses =
  List.fold_left (fun sum expense -> Int64.add sum expense.amount) 0L expenses

let share expense person_id =
  let count = List.length expense.participants in
  let divisor = Int64.of_int count in
  let base = Int64.div expense.amount divisor in
  let remainder = Int64.to_int (Int64.rem expense.amount divisor) in
  let rec find index = function
    | [] -> 0L
    | id :: rest ->
        if id = person_id then
          Int64.add base (if index < remainder then 1L else 0L)
        else find (index + 1) rest
  in
  find 0 expense.participants

let accounting expenses person_id =
  List.fold_left
    (fun (paid, owed) expense ->
      let paid =
        if expense.payer = person_id then Int64.add paid expense.amount
        else paid
      in
      (paid, Int64.add owed (share expense person_id)))
    (0L, 0L) expenses

let parse_amount value =
  if String.length value = 0
     || not (String.for_all (fun c -> c >= '0' && c <= '9') value)
  then failwith "Inserisci un importo composto soltanto da cifre intere.";
  let amount =
    try Int64.of_string value
    with Failure _ -> failwith "Importo troppo grande."
  in
  if Int64.compare amount 0L <= 0 then
    failwith "L'importo deve essere maggiore di zero.";
  amount

let mount root =
  let people : person list ref = ref [] in
  let expenses : expense list ref = ref [] in
  let next_person = ref 1 in
  let next_expense = ref 1 in
  let notice = ref "" in
  let name_of id =
    (List.find (fun person -> person.person_id = id) !people).name
  in
  let referenced id =
    List.exists
      (fun expense -> expense.payer = id || List.mem id expense.participants)
      !expenses
  in
  let rec render () =
    root##.innerHTML := Js.string "";
    attribute root "class" "spese";
    heading root "h1" "Spese dell'appartamento";
    let status = element root "p" in
    attribute status "role" "status";
    text status !notice;

    let residents = element root "section" in
    heading residents "h2" "Coinquilini";
    if !people = [] then paragraph residents "Nessun coinquilino inserito."
    else (
      let list = element residents "ul" in
      List.iter
        (fun person ->
          let item = element list "li" in
          text item (person.name ^ " ");
          let remove = button item "Rimuovi" "button" in
          let locked = referenced person.person_id in
          remove##.disabled := Js.bool locked;
          if locked then (
            attribute remove "title" "Compare in una spesa esistente";
            text item " — presente nelle spese"
          );
          remove##.onclick := Dom_html.handler (fun _ ->
            if referenced person.person_id then
              notice := "Elimina prima tutte le spese che coinvolgono questo coinquilino."
            else (
              people := List.filter
                (fun p -> p.person_id <> person.person_id) !people;
              notice := "Coinquilino rimosso."
            );
            render ();
            Js._false))
        !people
    );
    let person_form = Dom_html.createForm document in
    Dom.appendChild residents person_form;
    let name_input = input "text" in
    attribute name_input "required" "";
    attribute name_input "autocomplete" "off";
    label person_form "Nome del coinquilino" name_input;
    ignore (button person_form "Aggiungi coinquilino" "submit");
    let person_error = alert person_form in
    person_form##.onsubmit := Dom_html.handler (fun _ ->
      let name = String.trim (Js.to_string name_input##.value) in
      if name = "" then set_text person_error "Inserisci un nome non vuoto."
      else if List.exists (fun person -> person.name = name) !people then
        set_text person_error "Questo nome è già presente."
      else (
        people := !people @ [{ person_id = !next_person; name }];
        incr next_person;
        notice := "Coinquilino aggiunto.";
        render ()
      );
      Js._false);

    let entry = element root "section" in
    heading entry "h2" "Registra una spesa";
    let expense_form = Dom_html.createForm document in
    Dom.appendChild entry expense_form;
    let description_input = input "text" in
    attribute description_input "required" "";
    label expense_form "Descrizione" description_input;
    let amount_input = input "text" in
    attribute amount_input "required" "";
    attribute amount_input "inputmode" "numeric";
    attribute amount_input "pattern" "[0-9]+";
    attribute amount_input "placeholder" "Es. 1000 per 10,00 €";
    label expense_form "Importo in centesimi interi positivi" amount_input;
    let payer_select = Dom_html.createSelect document in
    attribute payer_select "required" "";
    List.iter
      (fun person ->
        let option = Dom_html.createOption document in
        option##.value := Js.string (string_of_int person.person_id);
        text option person.name;
        Dom.appendChild payer_select option)
      !people;
    label expense_form "Pagante" payer_select;
    let participants_field = element expense_form "fieldset" in
    heading participants_field "legend" "Partecipanti alla ripartizione";
    paragraph participants_field
      "Seleziona almeno un partecipante. I centesimi residui seguono l'ordine di inserimento dei coinquilini, non quello dei clic.";
    let checks = List.map
      (fun person ->
        let check = input "checkbox" in
        label participants_field person.name check;
        (person.person_id, check))
      !people
    in
    let save = button expense_form "Registra spesa" "submit" in
    save##.disabled := Js.bool (!people = []);
    if !people = [] then paragraph entry "Aggiungi prima almeno un coinquilino.";
    let expense_error = alert expense_form in
    expense_form##.onsubmit := Dom_html.handler (fun _ ->
      (try
        let description = String.trim (Js.to_string description_input##.value) in
        if description = "" then failwith "Inserisci una descrizione non vuota.";
        let amount = parse_amount (Js.to_string amount_input##.value) in
        let payer_value = Js.to_string payer_select##.value in
        let payer =
          match List.find_opt
            (fun person -> string_of_int person.person_id = payer_value) !people
          with
          | Some person -> person.person_id
          | None -> failwith "Seleziona un pagante valido."
        in
        let participants =
          List.filter_map
            (fun (id, check) -> if Js.to_bool check##.checked then Some id else None)
            checks
        in
        if participants = [] then failwith "Seleziona almeno un partecipante.";
        if Int64.compare amount (Int64.sub Int64.max_int (total !expenses)) > 0 then
          failwith "Il totale supererebbe il limite di rappresentazione in centesimi.";
        expenses := !expenses @ [{
          expense_id = !next_expense; description; amount; payer; participants
        }];
        incr next_expense;
        notice := "Spesa registrata.";
        render ()
      with Failure message -> set_text expense_error message);
      Js._false);

    let history = element root "section" in
    heading history "h2" "Spese registrate";
    if !expenses = [] then paragraph history "Nessuna spesa registrata."
    else (
      let list = element history "ul" in
      List.iter
        (fun expense ->
          let item = element list "li" in
          let title = element item "strong" in
          text title expense.description;
          text item (" — " ^ euros expense.amount ^ "; pagante: " ^ name_of expense.payer);
          paragraph item
            ("Quote: " ^ String.concat "; "
              (List.map
                (fun id -> name_of id ^ " " ^ euros (share expense id))
                expense.participants));
          let remove = button item "Elimina spesa" "button" in
          remove##.onclick := Dom_html.handler (fun _ ->
            expenses := List.filter
              (fun e -> e.expense_id <> expense.expense_id) !expenses;
            notice := "Spesa eliminata.";
            render ();
            Js._false))
        !expenses
    );

    let summary = element root "section" in
    heading summary "h2" "Riepilogo";
    paragraph summary ("Totale delle spese: " ^ euros (total !expenses));
    paragraph summary "Saldo positivo: credito. Saldo negativo: debito.";
    let table = element summary "table" in
    let caption = element table "caption" in
    text caption "Saldi personali in euro";
    let thead = element table "thead" in
    let header = element thead "tr" in
    List.iter
      (fun title ->
        let cell = element header "th" in
        attribute cell "scope" "col";
        text cell title)
      ["Coinquilino"; "Ha pagato"; "Gli compete"; "Saldo"];
    let tbody = element table "tbody" in
    List.iter
      (fun person ->
        let paid, owed = accounting !expenses person.person_id in
        let row = element tbody "tr" in
        let name_cell = element row "th" in
        attribute name_cell "scope" "row";
        text name_cell person.name;
        List.iter
          (fun value -> let cell = element row "td" in text cell value)
          [euros paid; euros owed; balance_text (Int64.sub paid owed)])
      !people
  in
  render ()
