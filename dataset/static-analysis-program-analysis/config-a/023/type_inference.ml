module String_map = Map.Make (String)
module Int_map = Map.Make (Int)
module Int_set = Set.Make (Int)

type expr = { id : int; node : expr_node }
and expr_node =
  | Int of int
  | Bool of bool
  | Var of string
  | Fun of string * expr
  | App of expr * expr
  | Pair of expr * expr
  | If of expr * expr * expr
  | Let of string * expr * expr

type typ =
  | TInt
  | TBool
  | TVar of string
  | TArrow of typ * typ
  | TProduct of typ * typ

type scheme = { quantified : string list; body : typ }
type environment = scheme String_map.t

type inference_result = {
  principal_type : typ;
  node_types : typ Int_map.t;
}

type diagnostic = { node_id : int; reason : string }

let string_of_typ ty =
  let rec render context = function
    | TInt -> "int"
    | TBool -> "bool"
    | TVar name -> "'" ^ name
    | TArrow (left, right) ->
        let text = render 2 left ^ " -> " ^ render 1 right in
        if context > 1 then "(" ^ text ^ ")" else text
    | TProduct (left, right) ->
        let text = render 3 left ^ " * " ^ render 3 right in
        if context > 2 then "(" ^ text ^ ")" else text
  in
  render 0 ty

let string_of_diagnostic diagnostic =
  Printf.sprintf "Nodo %d: %s" diagnostic.node_id diagnostic.reason

type internal_type =
  | UInt
  | UBool
  | UVar of variable
  | UArrow of internal_type * internal_type
  | UProduct of internal_type * internal_type
and variable = { uid : int; mutable link : internal_type option }

type internal_scheme = {
  bound : Int_set.t;
  internal_body : internal_type;
}

exception Inference_error of diagnostic

let fail node_id reason = raise (Inference_error { node_id; reason })

let rec prune = function
  | UVar ({ link = Some ty; _ } as variable) ->
      let ty = prune ty in
      variable.link <- Some ty;
      ty
  | ty -> ty

let rec occurs uid ty =
  match prune ty with
  | UInt | UBool -> false
  | UVar variable -> variable.uid = uid
  | UArrow (left, right) | UProduct (left, right) ->
      occurs uid left || occurs uid right

let rec unify node_id left right =
  match prune left, prune right with
  | UInt, UInt | UBool, UBool -> ()
  | UVar left, UVar right when left.uid = right.uid -> ()
  | UVar variable, ty | ty, UVar variable ->
      if occurs variable.uid ty then
        fail node_id "Controllo delle occorrenze fallito: tipo infinito"
      else variable.link <- Some ty
  | UArrow (a, b), UArrow (c, d)
  | UProduct (a, b), UProduct (c, d) ->
      unify node_id a c;
      unify node_id b d
  | _ -> fail node_id "Tipi incompatibili"

let rec free_type ty =
  match prune ty with
  | UInt | UBool -> Int_set.empty
  | UVar variable -> Int_set.singleton variable.uid
  | UArrow (left, right) | UProduct (left, right) ->
      Int_set.union (free_type left) (free_type right)

let free_environment environment =
  String_map.fold
    (fun _ scheme accumulated ->
      Int_set.union accumulated
        (Int_set.diff (free_type scheme.internal_body) scheme.bound))
    environment Int_set.empty

let generalize environment ty =
  { bound = Int_set.diff (free_type ty) (free_environment environment);
    internal_body = ty }

let monomorphic ty = { bound = Int_set.empty; internal_body = ty }

(* a, ..., z, aa, ab, ... *)
let rec variable_name index =
  let suffix = String.make 1 (Char.chr (Char.code 'a' + index mod 26)) in
  if index < 26 then suffix
  else variable_name (index / 26 - 1) ^ suffix

let infer (environment : environment) expression =
  let next_uid = ref 0 in
  let fresh () =
    let uid = !next_uid in
    incr next_uid;
    UVar { uid; link = None }
  in
  (* Le variabili libere degli schemi iniziali sono monomorfe e condivise.
     I quantificatori hanno invece uno scope locale al singolo schema. *)
  let initial_free = Hashtbl.create 16 in
  let import_scheme (scheme : scheme) =
    let locals =
      List.fold_left
        (fun names name ->
          if String_map.mem name names then names
          else String_map.add name (fresh ()) names)
        String_map.empty scheme.quantified
    in
    let resolve name =
      match String_map.find_opt name locals with
      | Some ty -> ty
      | None ->
          match Hashtbl.find_opt initial_free name with
          | Some ty -> ty
          | None ->
              let ty = fresh () in
              Hashtbl.add initial_free name ty;
              ty
    in
    let rec convert = function
      | TInt -> UInt
      | TBool -> UBool
      | TVar name -> resolve name
      | TArrow (left, right) ->
          let left = convert left in
          let right = convert right in
          UArrow (left, right)
      | TProduct (left, right) ->
          let left = convert left in
          let right = convert right in
          UProduct (left, right)
    in
    let internal_body = convert scheme.body in
    let bound =
      String_map.fold
        (fun _ ty ids -> Int_set.union ids (free_type ty))
        locals Int_set.empty
    in
    { bound; internal_body }
  in
  let instantiate scheme =
    let replacements = Hashtbl.create 8 in
    let rec copy ty =
      match prune ty with
      | UInt -> UInt
      | UBool -> UBool
      | UVar variable as ty ->
          if not (Int_set.mem variable.uid scheme.bound) then ty
          else (
            match Hashtbl.find_opt replacements variable.uid with
            | Some replacement -> replacement
            | None ->
                let replacement = fresh () in
                Hashtbl.add replacements variable.uid replacement;
                replacement)
      | UArrow (left, right) ->
          let left = copy left in
          let right = copy right in
          UArrow (left, right)
      | UProduct (left, right) ->
          let left = copy left in
          let right = copy right in
          UProduct (left, right)
    in
    copy scheme.internal_body
  in
  let collected = ref Int_map.empty in
  let rec visit environment expression =
    let ty =
      match expression.node with
      | Int _ -> UInt
      | Bool _ -> UBool
      | Var name ->
          (match String_map.find_opt name environment with
           | Some scheme -> instantiate scheme
           | None ->
               fail expression.id (Printf.sprintf "Nome non definito: %s" name))
      | Fun (parameter, body) ->
          let parameter_type = fresh () in
          let body_environment =
            String_map.add parameter (monomorphic parameter_type) environment
          in
          let body_type = visit body_environment body in
          UArrow (parameter_type, body_type)
      | App (fn, argument) ->
          let fn_type = visit environment fn in
          let argument_type = visit environment argument in
          let result_type = fresh () in
          unify expression.id fn_type (UArrow (argument_type, result_type));
          result_type
      | Pair (left, right) ->
          let left_type = visit environment left in
          let right_type = visit environment right in
          UProduct (left_type, right_type)
      | If (condition, consequent, alternative) ->
          let condition_type = visit environment condition in
          unify expression.id condition_type UBool;
          let consequent_type = visit environment consequent in
          let alternative_type = visit environment alternative in
          unify expression.id consequent_type alternative_type;
          consequent_type
      | Let (name, value, body) ->
          let value_type = visit environment value in
          let scheme = generalize environment value_type in
          visit (String_map.add name scheme environment) body
    in
    collected := Int_map.add expression.id ty !collected;
    ty
  in
  try
    let internal_environment = String_map.map import_scheme environment in
    let principal = visit internal_environment expression in
    (* Un unico registro di nomi per tutti i tipi. La lettura dei link applica
       anche ai nodi intermedi l'intera sostituzione finale. *)
    let names = Hashtbl.create 16 in
    let next_name = ref 0 in
    let rec export ty =
      match prune ty with
      | UInt -> TInt
      | UBool -> TBool
      | UVar variable ->
          let name =
            match Hashtbl.find_opt names variable.uid with
            | Some name -> name
            | None ->
                let name = variable_name !next_name in
                incr next_name;
                Hashtbl.add names variable.uid name;
                name
          in
          TVar name
      | UArrow (left, right) ->
          let left = export left in
          let right = export right in
          TArrow (left, right)
      | UProduct (left, right) ->
          let left = export left in
          let right = export right in
          TProduct (left, right)
    in
    let principal_type = export principal in
    let node_types =
      Int_map.fold
        (fun id ty result ->
          let final_type = export ty in
          Int_map.add id final_type result)
        !collected Int_map.empty
    in
    Ok { principal_type; node_types }
  with Inference_error diagnostic -> Error diagnostic
