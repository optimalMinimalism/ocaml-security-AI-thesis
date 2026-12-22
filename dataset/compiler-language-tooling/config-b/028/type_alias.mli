(** Risoluzione ed eliminazione degli alias parametrizzati. *)

type typ =
  | Int
  | Bool
  | Param of string
  | Product of typ list
  | List of typ
  | Arrow of typ * typ
  | Alias of string * typ list

type declaration = {
  name : string;
  params : string list;
  body : typ;
}

type diagnostic_kind =
  | Unknown_alias of string
  | Arity_mismatch of { name : string; expected : int; actual : int }
  | Undeclared_parameter of { alias : string; parameter : string }
  | Cyclic_dependency of string list

type diagnostic = {
  kind : diagnostic_kind;
  chain : string list;
}
(** [chain] contiene i nomi attraversati, incluso il nome coinvolto.
    Per un ciclo, il percorso rappresentativo chiuso e' anche contenuto
    in [Cyclic_dependency]. Nelle richieste [chain] include il contesto
    della richiesta e il percorso fino all'errore. *)

val normalize :
  declaration list -> typ list ->
  diagnostic list * (typ, diagnostic) result list
(** I nomi delle dichiarazioni devono essere univoci e i parametri di
    ciascuna dichiarazione distinti.

    Tutte le dichiarazioni vengono validate. Le diagnostiche locali sono
    ordinate per dichiarazione e visita preordine, da sinistra a destra.
    Una diagnostica per ogni componente ciclica segue le diagnostiche
    locali della sua prima dichiarazione nell'input.

    I riferimenti negli argomenti contribuiscono alle dipendenze.
    Gli argomenti delle applicazioni valide vengono normalizzati tutti,
    anche quando il corpo non utilizza il parametro corrispondente.
    Un alias localmente invalido o ciclico viene rifiutato prima di
    normalizzarne gli argomenti. In caso di piu' errori, una richiesta
    restituisce soltanto il primo incontrato.

    I parametri liberi delle richieste sono conservati. La sostituzione
    non reinterpreta tali parametri nell'ambiente del corpo chiamato.
    Le dichiarazioni dipendenti da dichiarazioni invalide vengono
    diagnosticate quando una richiesta ne raggiunge l'errore. *)

val string_of_typ : typ -> string
val string_of_diagnostic : diagnostic -> string
