module SMap = Map.Make(String)
module SSet = Set.Make(String)

type typ = Int | Bool
type diagnostic = { module_name : string; line : int; message : string }
type interface = (string * typ) list
type instruction = PUSH_INT of int | PUSH_BOOL of bool | LOAD_LOCAL of string | LOAD_IMPORTED of string * string | ADD | EQ
type definition = { name : string; code : instruction list }
type artifact = { interface : interface; definitions : definition list }
type report = { recompiled : string list; reused : string list; blocked : string list; failed : string list; removed : string list; diagnostics : diagnostic list; artifacts : (string * artifact) list }
type change = Set of string * string | Remove of string

type expr = EInt of int | EBool of bool | Local of string | Imported of string * string | Add of expr * expr | Eq of expr * expr
type declaration = { line_no : int; exported : bool; var : string; declared : typ; expr : expr }
type parsed = { imports : (string * int) list; declarations : declaration list; errors : (int * string) list }

module Parser = struct
  type token = Ident of string | Number of int | Import | Export | Let | TInt | TBool | True | False | Colon | Equal | EqualEqual | Plus | Dot | LParen | RParen
  exception Error of string
  let is_letter = function 'a'..'z' | 'A'..'Z' | '_' -> true | _ -> false
  let is_digit = function '0'..'9' -> true | _ -> false
  let keyword = function
    | "import" -> Import | "export" -> Export | "let" -> Let
    | "int" -> TInt | "bool" -> TBool | "true" -> True | "false" -> False
    | s -> Ident s
  let lex s =
    let n = String.length s in
    let rec loop i acc =
      if i = n then List.rev acc else
      match s.[i] with
      | ' ' | '\t' | '\r' -> loop (i+1) acc
      | ':' -> loop (i+1) (Colon::acc)
      | '+' -> loop (i+1) (Plus::acc)
      | '.' -> loop (i+1) (Dot::acc)
      | '(' -> loop (i+1) (LParen::acc)
      | ')' -> loop (i+1) (RParen::acc)
      | '=' when i+1 < n && s.[i+1] = '=' -> loop (i+2) (EqualEqual::acc)
      | '=' -> loop (i+1) (Equal::acc)
      | c when is_letter c ->
          let j = ref (i+1) in
          while !j < n && (is_letter s.[!j] || is_digit s.[!j]) do incr j done;
          loop !j (keyword (String.sub s i (!j-i)) :: acc)
      | c when is_digit c ->
          let j = ref (i+1) in
          while !j < n && is_digit s.[!j] do incr j done;
          let text = String.sub s i (!j-i) in
          let value = match int_of_string_opt text with Some x when x >= 0 -> x | _ -> raise (Error "integer literal out of range") in
          loop !j (Number value :: acc)
      | c -> raise (Error (Printf.sprintf "unexpected character %C" c))
    in loop 0 []
  let expect expected = function x::xs when x = expected -> xs | _ -> raise (Error "unexpected token")
  let identifier = function Ident x::xs -> x,xs | _ -> raise (Error "expected identifier")
  let rec expression ts = equality ts
  and equality ts =
    let a, rest = addition ts in
    let rec more a = function EqualEqual::xs -> let b, ys = addition xs in more (Eq(a,b)) ys | xs -> a,xs in
    more a rest
  and addition ts =
    let a, rest = atom ts in
    let rec more a = function Plus::xs -> let b, ys = atom xs in more (Add(a,b)) ys | xs -> a,xs in
    more a rest
  and atom = function
    | Number n::xs -> EInt n,xs
    | True::xs -> EBool true,xs | False::xs -> EBool false,xs
    | Ident m::Dot::xs -> let x,ys = identifier xs in Imported(m,x),ys
    | Ident x::xs -> Local x,xs
    | LParen::xs -> let e,ys = expression xs in e,expect RParen ys
    | _ -> raise (Error "expected expression")
  let parse source =
    let imports = ref [] and decls = ref [] and errors = ref [] in
    let seen_decl = ref false and seen_imports = ref SSet.empty and seen_names = ref SSet.empty in
    let error line msg = errors := (line,msg)::!errors in
    String.split_on_char '\n' source |> List.iteri (fun i text ->
      let line = i+1 in
      try match lex text with
      | [] -> ()
      | Import::rest ->
          let m,tail = identifier rest in
          if tail <> [] then raise (Error "unexpected token after import");
          imports := (m,line)::!imports;
          if !seen_decl then error line "imports must precede declarations";
          if SSet.mem m !seen_imports then error line ("duplicate import: " ^ m);
          seen_imports := SSet.add m !seen_imports
      | tokens ->
          seen_decl := true;
          let exported,rest = match tokens with Export::xs -> true,xs | xs -> false,xs in
          let rest = expect Let rest in
          let var,rest = identifier rest in
          let rest = expect Colon rest in
          let declared,rest = match rest with TInt::xs -> Int,xs | TBool::xs -> Bool,xs | _ -> raise (Error "expected type int or bool") in
          let rest = expect Equal rest in
          let expr,rest = expression rest in
          if rest <> [] then raise (Error "unexpected token after expression");
          if SSet.mem var !seen_names then error line ("duplicate local name: " ^ var);
          seen_names := SSet.add var !seen_names;
          decls := {line_no=line; exported; var; declared; expr}::!decls
      with Error msg -> error line msg);
    { imports=List.rev !imports; declarations=List.rev !decls; errors=List.rev !errors }
end

module Graph = struct
  (* Tarjan's algorithm, with sorted vertices and adjacency lists. *)
  let cycles parsed =
    let index = ref 0 and stack = Stack.create () in
    let indices = Hashtbl.create 32 and low = Hashtbl.create 32 and on_stack = Hashtbl.create 32 in
    let cyclic = ref SSet.empty in
    let neighbors name =
      let p = SMap.find name parsed in
      List.fold_left (fun s (m,_) -> if SMap.mem m parsed then SSet.add m s else s) SSet.empty p.imports |> SSet.elements in
    let rec visit v =
      let i = !index in incr index;
      Hashtbl.add indices v i; Hashtbl.add low v i;
      Stack.push v stack; Hashtbl.replace on_stack v true;
      List.iter (fun w ->
        if not (Hashtbl.mem indices w) then (visit w; Hashtbl.replace low v (min (Hashtbl.find low v) (Hashtbl.find low w)))
        else if Option.value (Hashtbl.find_opt on_stack w) ~default:false then
          Hashtbl.replace low v (min (Hashtbl.find low v) (Hashtbl.find indices w))) (neighbors v);
      if Hashtbl.find low v = Hashtbl.find indices v then (
        let component = ref [] and done_ = ref false in
        while not !done_ do
          let w = Stack.pop stack in Hashtbl.replace on_stack w false;
          component := w::!component; if w = v then done_ := true
        done;
        if List.length !component > 1 || List.mem v (neighbors v) then
          List.iter (fun w -> cyclic := SSet.add w !cyclic) !component)
    in
    SMap.iter (fun v _ -> if not (Hashtbl.mem indices v) then visit v) parsed;
    !cyclic
end

module Typecheck = struct
  exception Error of string
  let compile p dependencies =
    let locals = ref SMap.empty and exports = ref [] and definitions = ref [] and errors = ref [] in
    let imports = List.fold_left (fun s (m,_) -> SSet.add m s) SSet.empty p.imports in
    let rec infer = function
      | EInt n -> Int,[PUSH_INT n]
      | EBool b -> Bool,[PUSH_BOOL b]
      | Local x -> (match SMap.find_opt x !locals with Some t -> t,[LOAD_LOCAL x] | None -> raise (Error ("unknown local: " ^ x)))
      | Imported(m,x) ->
          if not (SSet.mem m imports) then raise (Error ("module not imported: " ^ m));
          let iface = SMap.find m dependencies in
          (match List.assoc_opt x iface with Some t -> t,[LOAD_IMPORTED(m,x)] | None -> raise (Error ("unknown export: " ^ m ^ "." ^ x)))
      | Add(a,b) ->
          let ta,ca = infer a in let tb,cb = infer b in
          if ta <> Int || tb <> Int then raise (Error "+ requires int operands");
          Int,ca @ cb @ [ADD]
      | Eq(a,b) ->
          let ta,ca = infer a in let tb,cb = infer b in
          if ta <> tb then raise (Error "== requires operands of the same type");
          Bool,ca @ cb @ [EQ]
    in
    List.iter (fun d ->
      try
        let t,code = infer d.expr in
        if t <> d.declared then raise (Error ("declared type does not match expression: " ^ d.var));
        locals := SMap.add d.var t !locals;
        if d.exported then exports := (d.var,t)::!exports;
        definitions := {name=d.var; code}::!definitions
      with Error msg -> errors := (d.line_no,msg)::!errors) p.declarations;
    match !errors with
    | [] -> Ok { interface=List.sort (fun (a,_) (b,_) -> String.compare a b) !exports; definitions=List.rev !definitions }
    | es -> Error (List.rev es)
end

type cached = { source : string; dep_interfaces : (string * interface) list; artifact : artifact }
type state = { sources : string SMap.t; cache : cached SMap.t }
let empty = { sources=SMap.empty; cache=SMap.empty }

type status = Valid of artifact | Failed | Blocked

let build old changes =
  let sources = List.fold_left (fun map -> function Set(n,s) -> SMap.add n s map | Remove n -> SMap.remove n map) old.sources changes in
  let removed = SMap.fold (fun n _ acc -> if SMap.mem n sources then acc else n::acc) old.sources [] |> List.sort String.compare in
  let parsed = SMap.map Parser.parse sources in
  let cycles = Graph.cycles parsed in
  let diagnostics = ref [] and own_errors = ref SSet.empty in
  let add_error name line message =
    own_errors := SSet.add name !own_errors;
    diagnostics := {module_name=name;line;message} :: !diagnostics in
  SMap.iter (fun name p ->
    List.iter (fun (line,msg) -> add_error name line msg) p.errors;
    List.iter (fun (dep,line) -> if not (SMap.mem dep sources) then add_error name line ("missing import: " ^ dep)) p.imports;
    if SSet.mem name cycles then add_error name 0 "import cycle") parsed;
  let statuses = ref SMap.empty and cache = ref SMap.empty in
  let recompiled = ref [] and reused = ref [] and blocked = ref [] and failed = ref [] in
  (* Own parse/graph errors are resolved first, even inside cycles. *)
  SSet.iter (fun n -> statuses := SMap.add n Failed !statuses; failed := n::!failed) !own_errors;
  let pending = ref (SMap.fold (fun n _ s -> if SMap.mem n !statuses then s else SSet.add n s) parsed SSet.empty) in
  while not (SSet.is_empty !pending) do
    let ready = SSet.filter (fun n ->
      let p = SMap.find n parsed in
      List.for_all (fun (dep,_) -> SMap.mem dep !statuses) p.imports) !pending in
    if SSet.is_empty ready then failwith "internal graph ordering error";
    let name = SSet.min_elt ready in
    pending := SSet.remove name !pending;
    let p = SMap.find name parsed in
    let deps = List.fold_left (fun s (n,_) -> SSet.add n s) SSet.empty p.imports |> SSet.elements in
    if List.exists (fun d -> match SMap.find d !statuses with Valid _ -> false | Failed | Blocked -> true) deps then (
      statuses := SMap.add name Blocked !statuses; blocked := name::!blocked)
    else (
      let dep_interfaces = List.map (fun d -> match SMap.find d !statuses with Valid a -> d,a.interface | _ -> assert false) deps in
      let source = SMap.find name sources in
      let previous = SMap.find_opt name old.cache in
      match previous with
      | Some c when c.source = source && c.dep_interfaces = dep_interfaces ->
          statuses := SMap.add name (Valid c.artifact) !statuses;
          cache := SMap.add name c !cache; reused := name::!reused
      | _ ->
          recompiled := name::!recompiled;
          let depmap = List.fold_left (fun m (n,i) -> SMap.add n i m) SMap.empty dep_interfaces in
          match Typecheck.compile p depmap with
          | Ok artifact ->
              statuses := SMap.add name (Valid artifact) !statuses;
              cache := SMap.add name {source;dep_interfaces;artifact} !cache
          | Error errors ->
              List.iter (fun (line,msg) -> add_error name line msg) errors;
              statuses := SMap.add name Failed !statuses; failed := name::!failed)
  done;
  let sort = List.sort String.compare in
  let diagnostics = List.sort (fun a b ->
    let c = String.compare a.module_name b.module_name in
    if c <> 0 then c else let c = compare a.line b.line in if c <> 0 then c else String.compare a.message b.message) !diagnostics in
  let artifacts = SMap.bindings !cache |> List.map (fun (n,c) -> n,c.artifact) in
  let report = { recompiled=sort !recompiled; reused=sort !reused; blocked=sort !blocked; failed=sort !failed; removed; diagnostics; artifacts } in
  {sources;cache= !cache},report
