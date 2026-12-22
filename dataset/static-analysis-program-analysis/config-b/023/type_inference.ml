module IntMap = Map.Make (Int)
module IntSet = Set.Make (Int)

type expr = { id : int; desc : expr_desc }
and expr_desc =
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
  | TVar of int
  | TArrow of typ * typ
  | TProduct of typ * typ

type scheme = { quantified : int list; body : typ }
type environment = (string * scheme) list

type inference_result = {
  principal : typ;
  node_types : typ IntMap.t;
}

type diagnostic = { node_id : int; reason : string }

let variable_name n =
  if n < 0 then "'v(" ^ string_of_int n ^ ")"
  else
    let letter = String.make 1 (Char.chr (Char.code 'a' + n mod 26)) in
    "'" ^ letter ^ (if n < 26 then "" else string_of_int (n / 26))

let string_of_type t =
  let rec print context = function
    | TInt -> "int"
    | TBool -> "bool"
    | TVar n -> variable_name n
    | TArrow (a, b) ->
        let s = print 2 a ^ " -> " ^ print 1 b in
        if context > 1 then "(" ^ s ^ ")" else s
    | TProduct (a, b) ->
        let s = print 3 a ^ " * " ^ print 3 b in
        if context > 2 then "(" ^ s ^ ")" else s
  in
  print 0 t

let string_of_result r =
  let nodes =
    IntMap.bindings r.node_types
    |> List.map (fun (id, t) ->
           Printf.sprintf "nodo %d: %s" id (string_of_type t))
  in
  String.concat "\n" (("tipo principale: " ^ string_of_type r.principal) :: nodes)

let string_of_diagnostic d =
  Printf.sprintf "nodo %d: %s" d.node_id d.reason

(* Le sostituzioni sono rappresentate da collegamenti mutabili, privati a
   una chiamata di infer. I tipi pubblici restano completamente immutabili. *)
type utype =
  | UInt
  | UBool
  | UVar of variable
  | UArrow of utype * utype
  | UProduct of utype * utype
and variable = { uid : int; mutable link : utype option }

type uscheme = { bound : IntSet.t; value : utype }

exception Inference_error of diagnostic

let rec repr = function
  | UVar ({ link = Some t; _ } as v) ->
      let t' = repr t in
      v.link <- Some t';
      t'
  | t -> t

let rec free_type t =
  match repr t with
  | UInt | UBool -> IntSet.empty
  | UVar v -> IntSet.singleton v.uid
  | UArrow (a, b) | UProduct (a, b) ->
      IntSet.union (free_type a) (free_type b)

let free_environment env =
  List.fold_left
    (fun acc (_, s) ->
      IntSet.union acc (IntSet.diff (free_type s.value) s.bound))
    IntSet.empty env

let rec occurs uid t =
  match repr t with
  | UInt | UBool -> false
  | UVar v -> uid = v.uid
  | UArrow (a, b) | UProduct (a, b) -> occurs uid a || occurs uid b

(* Un convertitore conserva un'unica tabella di nomi per tutti i tipi
   convertiti: principale, nodi, oppure i due lati di una diagnostica. *)
let make_exporter () =
  let names = Hashtbl.create 32 in
  let next = ref 0 in
  let rec export t =
    match repr t with
    | UInt -> TInt
    | UBool -> TBool
    | UVar v ->
        let id =
          match Hashtbl.find_opt names v.uid with
          | Some id -> id
          | None ->
              let id = !next in
              incr next;
              Hashtbl.add names v.uid id;
              id
        in
        TVar id
    | UArrow (a, b) ->
        let a' = export a in
        let b' = export b in
        TArrow (a', b')
    | UProduct (a, b) ->
        let a' = export a in
        let b' = export b in
        TProduct (a', b')
  in
  export

let fail node_id reason = raise (Inference_error { node_id; reason })

let incompatible node_id a b =
  let export = make_exporter () in
  let a' = export a in
  let b' = export b in
  fail node_id
    (Printf.sprintf "Tipi incompatibili: %s e %s."
       (string_of_type a') (string_of_type b'))

let infinite_type node_id v t =
  let export = make_exporter () in
  let v' = export (UVar v) in
  let t' = export t in
  fail node_id
    (Printf.sprintf "Controllo delle occorrenze: %s compare in %s (tipo infinito)."
       (string_of_type v') (string_of_type t'))

let rec unify node_id a b =
  let a = repr a in
  let b = repr b in
  match a, b with
  | UInt, UInt | UBool, UBool -> ()
  | UVar v, UVar w when v.uid = w.uid -> ()
  | UVar v, t | t, UVar v ->
      if occurs v.uid t then infinite_type node_id v t;
      v.link <- Some t
  | UArrow (a1, a2), UArrow (b1, b2)
  | UProduct (a1, a2), UProduct (b1, b2) ->
      unify node_id a1 b1;
      unify node_id a2 b2
  | _ -> incompatible node_id a b

let infer (initial : environment) expression =
  let counter = ref 0 in
  let fresh () =
    let uid = !counter in
    incr counter;
    UVar { uid; link = None }
  in
  (* Condivisione delle sole variabili libere dell'ambiente iniziale. *)
  let initial_free = Hashtbl.create 16 in
  let import_scheme (s : scheme) =
    let local = Hashtbl.create 8 in
    let bound = ref IntSet.empty in
    List.iter
      (fun id ->
        if not (Hashtbl.mem local id) then begin
          let t = fresh () in
          Hashtbl.add local id t;
          match t with
          | UVar v -> bound := IntSet.add v.uid !bound
          | _ -> assert false
        end)
      s.quantified;
    let rec import = function
      | TInt -> UInt
      | TBool -> UBool
      | TVar id ->
          (match Hashtbl.find_opt local id with
           | Some t -> t
           | None ->
               match Hashtbl.find_opt initial_free id with
               | Some t -> t
               | None ->
                   let t = fresh () in
                   Hashtbl.add initial_free id t;
                   t)
      | TArrow (a, b) ->
          let a' = import a in
          let b' = import b in
          UArrow (a', b')
      | TProduct (a, b) ->
          let a' = import a in
          let b' = import b in
          UProduct (a', b')
    in
    let value = import s.body in
    { bound = !bound; value }
  in
  let instantiate s =
    let replacements = Hashtbl.create 8 in
    let rec copy t =
      match repr t with
      | UInt -> UInt
      | UBool -> UBool
      | UVar v as t ->
          if not (IntSet.mem v.uid s.bound) then t
          else
            (match Hashtbl.find_opt replacements v.uid with
             | Some t -> t
             | None ->
                 let t = fresh () in
                 Hashtbl.add replacements v.uid t;
                 t)
      | UArrow (a, b) ->
          let a' = copy a in
          let b' = copy b in
          UArrow (a', b')
      | UProduct (a, b) ->
          let a' = copy a in
          let b' = copy b in
          UProduct (a', b')
    in
    copy s.value
  in
  let collected = ref IntMap.empty in
  let rec visit env e =
    let t =
      match e.desc with
      | Int _ -> UInt
      | Bool _ -> UBool
      | Var name ->
          (match List.assoc_opt name env with
           | Some s -> instantiate s
           | None -> fail e.id (Printf.sprintf "Nome non definito: %s." name))
      | Fun (name, body) ->
          let argument = fresh () in
          let binding = { bound = IntSet.empty; value = argument } in
          let result = visit ((name, binding) :: env) body in
          UArrow (argument, result)
      | App (fn, argument) ->
          let fn_type = visit env fn in
          let argument_type = visit env argument in
          let result = fresh () in
          unify e.id fn_type (UArrow (argument_type, result));
          result
      | Pair (left, right) ->
          let left_type = visit env left in
          let right_type = visit env right in
          UProduct (left_type, right_type)
      | If (condition, yes, no) ->
          let condition_type = visit env condition in
          unify e.id condition_type UBool;
          let yes_type = visit env yes in
          let no_type = visit env no in
          unify e.id yes_type no_type;
          yes_type
      | Let (name, definition, body) ->
          let value = visit env definition in
          let bound = IntSet.diff (free_type value) (free_environment env) in
          visit ((name, { bound; value }) :: env) body
    in
    collected := IntMap.add e.id t !collected;
    t
  in
  try
    let env = List.map (fun (name, s) -> name, import_scheme s) initial in
    let principal_internal = visit env expression in
    let export = make_exporter () in
    let principal = export principal_internal in
    (* fold visita esplicitamente gli identificatori in ordine crescente.
       export segue tutti i collegamenti, anche per i nodi intermedi. *)
    let node_types =
      IntMap.fold
        (fun id t acc ->
          let final_type = export t in
          IntMap.add id final_type acc)
        !collected IntMap.empty
    in
    Ok { principal; node_types }
  with Inference_error diagnostic -> Error diagnostic
