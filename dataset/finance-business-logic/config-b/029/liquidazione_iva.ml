type date = string

type periode = {
  identifiant : string;
  debut : date;
  fin : date;
}

type type_facture = Vente | Achat of int

type facture = {
  id_facture : string;
  date_facture : date;
  type_facture : type_facture;
  iva : int64;
}

type note_credit = {
  id_note : string;
  date_note : date;
  reference_facture : string;
  iva_rectifiee : int64;
}

type richiesta = {
  periodes : periode list;
  factures : facture list;
  notes_credit : note_credit list;
  credit_initial : int64;
  dette_initiale : int64;
  seuil_versement : int64;
}

type prospetto = {
  periode : periode;
  iva_ventes : int64;
  iva_achats_deductible : int64;
  credit_initial : int64;
  dette_initiale : int64;
  solde_avant_versement : int64;
  versement : int64;
  credit_a_reporter : int64;
  dette_a_reporter : int64;
}

exception Erreur of string

let erreur message = raise (Erreur message)

let addition a b =
  if (b > 0L && a > Int64.sub Int64.max_int b)
     || (b < 0L && a < Int64.sub Int64.min_int b)
  then erreur "Dépassement int64 lors d'une addition";
  Int64.add a b

let oppose a =
  if a = Int64.min_int then erreur "Dépassement int64 lors d'une négation";
  Int64.neg a

let non_negatif nom montant =
  if montant < 0L then erreur (nom ^ " doit être non négatif")

let bissextile annee =
  annee mod 4 = 0 && (annee mod 100 <> 0 || annee mod 400 = 0)

let numero_jour texte =
  let invalide () = erreur ("Date ISO invalide : " ^ texte) in
  if String.length texte <> 10 then invalide ();
  if texte.[4] <> '-' || texte.[7] <> '-' then invalide ();
  let entier debut longueur =
    let valeur = ref 0 in
    for i = debut to debut + longueur - 1 do
      let c = texte.[i] in
      if c < '0' || c > '9' then invalide ();
      valeur := !valeur * 10 + Char.code c - Char.code '0'
    done;
    !valeur
  in
  let annee = entier 0 4 in
  let mois = entier 5 2 in
  let jour = entier 8 2 in
  if annee < 1 || mois < 1 || mois > 12 then invalide ();
  let longueurs =
    [|31; (if bissextile annee then 29 else 28); 31; 30; 31; 30;
      31; 31; 30; 31; 30; 31|]
  in
  if jour < 1 || jour > longueurs.(mois - 1) then invalide ();
  let precedent = annee - 1 in
  let total = ref
    (365 * precedent + precedent / 4 - precedent / 100 + precedent / 400)
  in
  for i = 0 to mois - 2 do
    total := !total + longueurs.(i)
  done;
  !total + jour

let inscrire table identifiant =
  if Hashtbl.mem table identifiant then
    erreur ("Identifiant dupliqué : " ^ identifiant);
  Hashtbl.add table identifiant ()

(* Décomposition avant multiplication : même max_int à 10000 points
   de base est calculable sans débordement. *)
let deductible montant points =
  let p = Int64.of_int points in
  let quotient = Int64.div montant 10000L in
  let reste = Int64.rem montant 10000L in
  let partie_entiere = Int64.mul quotient p in
  let partie_arrondie =
    Int64.div (Int64.add (Int64.mul reste p) 5000L) 10000L
  in
  addition partie_entiere partie_arrondie

let calcola (demande : richiesta) : prospetto list =
  non_negatif "Crédit initial" demande.credit_initial;
  non_negatif "Dette initiale" demande.dette_initiale;
  non_negatif "Seuil de versement" demande.seuil_versement;
  if demande.credit_initial > 0L && demande.dette_initiale > 0L then
    erreur "Crédit et dette initiaux ne peuvent être simultanément positifs";
  let periodes = Array.of_list demande.periodes in
  let nombre = Array.length periodes in
  let debuts = Array.make nombre 0 in
  let fins = Array.make nombre 0 in
  let ids_periodes = Hashtbl.create 16 in
  Array.iteri (fun i (p : periode) ->
    inscrire ids_periodes p.identifiant;
    let debut = numero_jour p.debut in
    let fin = numero_jour p.fin in
    if debut > fin then erreur "Période inversée";
    if i > 0 && debut <> fins.(i - 1) + 1 then
      erreur "Les périodes doivent être ordonnées et consécutives";
    debuts.(i) <- debut;
    fins.(i) <- fin
  ) periodes;
  let index_periode date =
    let jour = numero_jour date in
    let rec chercher gauche droite =
      if gauche > droite then erreur ("Document hors périodes : " ^ date);
      let milieu = gauche + (droite - gauche) / 2 in
      if jour < debuts.(milieu) then chercher gauche (milieu - 1)
      else if jour > fins.(milieu) then chercher (milieu + 1) droite
      else milieu
    in
    chercher 0 (nombre - 1)
  in
  let ventes = Array.make nombre 0L in
  let achats = Array.make nombre 0L in
  let ids_documents = Hashtbl.create 32 in
  let factures = Hashtbl.create 32 in
  let corrections = Hashtbl.create 32 in
  let ajouter index nature montant rectification =
    let tableau, valeur = match nature with
      | Vente -> ventes, montant
      | Achat points -> achats, deductible montant points
    in
    let valeur = if rectification then oppose valeur else valeur in
    tableau.(index) <- addition tableau.(index) valeur
  in
  List.iter (fun (f : facture) ->
    inscrire ids_documents f.id_facture;
    non_negatif "IVA facture" f.iva;
    (match f.type_facture with
     | Achat points when points < 0 || points > 10000 ->
         erreur "Déductibilité hors de l'intervalle 0..10000"
     | _ -> ());
    let index = index_periode f.date_facture in
    Hashtbl.add factures f.id_facture f;
    Hashtbl.add corrections f.id_facture 0L;
    ajouter index f.type_facture f.iva false
  ) demande.factures;
  List.iter (fun (note : note_credit) ->
    inscrire ids_documents note.id_note;
    non_negatif "IVA note de crédit" note.iva_rectifiee;
    let facture = match Hashtbl.find_opt factures note.reference_facture with
      | Some f -> f
      | None -> erreur ("Facture référencée absente : " ^ note.reference_facture)
    in
    let deja = Hashtbl.find corrections note.reference_facture in
    if note.iva_rectifiee > Int64.sub facture.iva deja then
      erreur "Les rectifications dépassent l'IVA de la facture";
    Hashtbl.replace corrections note.reference_facture
      (addition deja note.iva_rectifiee);
    let index = index_periode note.date_note in
    ajouter index facture.type_facture note.iva_rectifiee true
  ) demande.notes_credit;
  let credit = ref demande.credit_initial in
  let dette = ref demande.dette_initiale in
  let resultats = ref [] in
  for i = 0 to nombre - 1 do
    let credit_initial = !credit in
    let dette_initiale = !dette in
    let solde =
      addition
        (addition (addition ventes.(i) (oppose achats.(i))) dette_initiale)
        (oppose credit_initial)
    in
    let versement, prochain_credit, prochaine_dette =
      if solde < 0L then 0L, oppose solde, 0L
      else if solde = 0L then 0L, 0L, 0L
      else if solde < demande.seuil_versement then 0L, 0L, solde
      else solde, 0L, 0L
    in
    let resultat : prospetto = {
      periode = periodes.(i);
      iva_ventes = ventes.(i);
      iva_achats_deductible = achats.(i);
      credit_initial;
      dette_initiale;
      solde_avant_versement = solde;
      versement;
      credit_a_reporter = prochain_credit;
      dette_a_reporter = prochaine_dette;
    } in
    resultats := resultat :: !resultats;
    credit := prochain_credit;
    dette := prochaine_dette
  done;
  List.rev !resultats
