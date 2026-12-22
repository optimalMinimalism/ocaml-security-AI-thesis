(** Simulation selon les seules règles indiquées. Montants en centimes.
    Les dates sont des dates grégoriennes ISO YYYY-MM-DD (années 0001–9999).
    Les totaux ventes et achats peuvent être négatifs après rectifications.
    Une entrée invalide ou un dépassement int64 provoque Erreur. *)

type date = string

type periode = {
  identifiant : string;
  debut : date;
  fin : date;
}

type type_facture = Vente | Achat of int
(** Achat contient la déductibilité en points de base, entre 0 et 10000. *)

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

val calcola : richiesta -> prospetto list
(** Retourne un résultat pour chaque période dans l'ordre fourni.
    Les périodes doivent être consécutives, sans jour manquant.
    Les identifiants des périodes sont uniques; les identifiants des
    documents sont uniques parmi toutes les factures et notes.
    Les notes sont arrondies individuellement, avec moitié vers le haut,
    avant soustraction. Aucun ordre chronologique entre une note et sa
    facture n'est imposé. La liste vide de périodes est acceptée seulement
    en l'absence de documents. Les calculs et agrégations intermédiaires
    doivent être représentables en int64. *)
