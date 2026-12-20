module Names = Map.Make (String)
module SetNames = Set.Make (String)

type typ = Int | Bool
type interface = (string * typ) list
type instruction =
  | PUSH_INT of int | PUSH_BOOL of bool
  | LOAD_LOCAL of string | LOAD_IMPORTED of string * string | ADD | EQ
type definition = {
  name : string; declared_type : typ; exported : bool; code : instruction list;
}
type artifact = { definitions : definition list }
type diagnostic_kind = Syntax | Graph | Type
type diagnostic = {
  module_name : string; line : int; kind : diagnostic_kind; message : string;
}
type report = {
  recompiled : string list; reused : string list; failed : string list;
  blocked : string list; removed : string list; diagnostics : diagnostic list;
  artifacts : (string * artifact) list;
  interfaces : (string * interface) list;
}
let diagnostic module_name line kind message = { module_name; line; kind; message }

module Parsing = struct
  type expr =
    | Number of int | Boolean of bool | Local of string
    | Imported of string * string | Plus of expr * expr | Equal of expr * expr
  type declaration = {
    line : int; name : string; typ : typ; exported : bool; expression : expr;
  }
  type parsed = {
    imports : (string * int) list;
    declarations : declaration list;
    errors : diagnostic list;
  }
  type token =
    | Id of string | Num of int | True | False | Import | Export | Let
    | TInt | TBool | Colon | Assign | Eq | Add | Dot | LP | RP | End
  exception Error of string
  let error s = raise (Error s)
  let letter = function
    | 'a' .. 'z' | 'A' .. 'Z' | '_' -> true | _ -> false
  let digit = function '0' .. '9' -> true | _ -> false
  let keyword = function
    | "import" -> Import | "export" -> Export | "let" -> Let
    | "int" -> TInt | "bool" -> TBool | "true" -> True | "false" -> False
    | s -> Id s
  let lex text =
    let n = String.length text in
    let rec scan i acc =
      if i = n then Array.of_list (List.rev (End :: acc))
      else match text.[i] with
      | ' ' | '\t' | '\r' -> scan (i + 1) acc
      | c when letter c ->
          let j = ref (i + 1) in
          while !j < n && (letter text.[!j] || digit text.[!j]) do incr j done;
          scan !j (keyword (String.sub text i (!j - i)) :: acc)
      | c when digit c ->
          let j = ref (i + 1) in
          while !j < n && digit text.[!j] do incr j done;
          let s = String.sub text i (!j - i) in
          let value = match int_of_string_opt s with
            | Some v -> v | None -> error "Integer literal out of range" in
          scan !j (Num value :: acc)
      | '=' when i + 1 < n && text.[i + 1] = '=' -> scan (i + 2) (Eq :: acc)
      | c ->
          let t = match c with
            | ':' -> Colon | '=' -> Assign | '+' -> Add | '.' -> Dot
            | '(' -> LP | ')' -> RP
            | _ -> error (Printf.sprintf "Unexpected character %C" c) in
          scan (i + 1) (t :: acc)
    in scan 0 []
  type cursor = { tokens : token array; mutable pos : int }
  let peek p = p.tokens.(p.pos)
  let take p = let t = peek p in if t <> End then p.pos <- p.pos + 1; t
  let expect p t = if take p <> t then error "Unexpected token"
  let identifier p = match take p with Id s -> s | _ -> error "Expected identifier"
  let rec expression p =
    let first = addition p in
    let rec loop left = match peek p with
      | Eq -> ignore (take p); let right = addition p in loop (Equal (left, right))
      | _ -> left
    in loop first
  and addition p =
    let first = atom p in
    let rec loop left = match peek p with
      | Add -> ignore (take p); let right = atom p in loop (Plus (left, right))
      | _ -> left
    in loop first
  and atom p = match take p with
    | Num n -> Number n | True -> Boolean true | False -> Boolean false
    | Id s -> if peek p = Dot then (ignore (take p); Imported (s, identifier p)) else Local s
    | LP -> let e = expression p in expect p RP; e
    | _ -> error "Expected expression"
  let parse module_name source =
    let imports = ref [] and declarations = ref [] and errors = ref [] in
    let seen_imports = ref SetNames.empty and seen_locals = ref SetNames.empty in
    let declarations_started = ref false in
    let add line message = errors := diagnostic module_name line Syntax message :: !errors in
    String.split_on_char '\n' source |> List.iteri (fun index text ->
      let line = index + 1 in
      try
        let p = { tokens = lex text; pos = 0 } in
        match peek p with
        | End -> ()
        | Import ->
            ignore (take p);
            let name = identifier p in expect p End;
            if !declarations_started then add line "Imports must precede declarations";
            if SetNames.mem name !seen_imports then add line ("Duplicate import: " ^ name);
            seen_imports := SetNames.add name !seen_imports;
            imports := (name, line) :: !imports
        | _ ->
            declarations_started := true;
            let exported = if peek p = Export then (ignore (take p); true) else false in
            expect p Let;
            let name = identifier p in expect p Colon;
            let typ = match take p with TInt -> Int | TBool -> Bool | _ -> error "Expected int or bool" in
            expect p Assign;
            let expression = expression p in expect p End;
            if SetNames.mem name !seen_locals then add line ("Duplicate local name: " ^ name);
            seen_locals := SetNames.add name !seen_locals;
            declarations := { line; name; typ; exported; expression } :: !declarations
      with Error message -> add line message);
    { imports = List.rev !imports; declarations = List.rev !declarations;
      errors = List.rev !errors }
end

module GraphAnalysis = struct
  let dependencies (p : Parsing.parsed) =
    List.map fst p.imports |> List.sort_uniq String.compare
  let analyze parsed =
    let rec reaches target visited name =
      if name = target then true
      else if SetNames.mem name visited then false
      else match Names.find_opt name parsed with
        | None -> false
        | Some p ->
            let visited = SetNames.add name visited in
            List.exists (reaches target visited) (dependencies p)
    in
    Names.mapi (fun name (p : Parsing.parsed) ->
      let missing = List.filter_map (fun (dependency, line) ->
        if Names.mem dependency parsed then None
        else Some (diagnostic name line Graph ("Missing import: " ^ dependency))) p.imports in
      let cyclic = List.exists (reaches name SetNames.empty) (dependencies p) in
      if cyclic then diagnostic name 0 Graph "Dependency cycle" :: missing else missing
    ) parsed
end

module TypeChecking = struct
  let check module_name (parsed : Parsing.parsed) available =
    let errors = ref [] and locals = ref Names.empty in
    let add line message = errors := diagnostic module_name line Type message :: !errors in
    let imported = List.fold_left (fun s (n, _) -> SetNames.add n s) SetNames.empty parsed.imports in
    let rec infer line = function
      | Parsing.Number n -> Some Int, [PUSH_INT n]
      | Parsing.Boolean b -> Some Bool, [PUSH_BOOL b]
      | Parsing.Local name ->
          let t = Names.find_opt name !locals in
          if t = None then add line ("Unknown local: " ^ name);
          t, [LOAD_LOCAL name]
      | Parsing.Imported (m, name) ->
          let t =
            if not (SetNames.mem m imported) then
              (add line ("Module not imported: " ^ m); None)
            else match Names.find_opt m available with
              | None -> None
              | Some interface ->
                  let t = List.assoc_opt name interface in
                  if t = None then add line ("Unknown export: " ^ m ^ "." ^ name);
                  t
          in t, [LOAD_IMPORTED (m, name)]
      | Parsing.Plus (a, b) ->
          let ta, ca = infer line a in let tb, cb = infer line b in
          if (ta <> None && ta <> Some Int) || (tb <> None && tb <> Some Int)
          then add line "Addition requires two int operands";
          Some Int, ca @ cb @ [ADD]
      | Parsing.Equal (a, b) ->
          let ta, ca = infer line a in let tb, cb = infer line b in
          (match ta, tb with Some a, Some b when a <> b -> add line "Equality requires operands of the same type" | _ -> ());
          Some Bool, ca @ cb @ [EQ]
    in
    let definitions = List.map (fun (d : Parsing.declaration) ->
      let inferred, code = infer d.line d.expression in
      (match inferred with Some t when t <> d.typ -> add d.line ("Declared type mismatch: " ^ d.name) | _ -> ());
      locals := Names.add d.name d.typ !locals;
      { name = d.name; declared_type = d.typ; exported = d.exported; code }
    ) parsed.declarations in
    let interface = List.filter_map (fun d ->
      if d.exported then Some (d.name, d.declared_type) else None) definitions
      |> List.sort (fun (a, _) (b, _) -> String.compare a b) in
    interface, { definitions }, List.rev !errors
end

type cached = {
  text : string;
  dependency_interfaces : (string * interface) list;
  interface : interface;
  artifact : artifact;
}
type state = { sources : string Names.t; cache : cached Names.t }
type change = Set of string * string | Remove of string
let empty = { sources = Names.empty; cache = Names.empty }

let build previous changes =
  let sources = List.fold_left (fun sources -> function
    | Set (name, text) -> Names.add name text sources
    | Remove name -> Names.remove name sources) previous.sources changes in
  let removed = Names.bindings previous.sources |> List.filter_map (fun (n, _) ->
    if Names.mem n sources then None else Some n) in
  let parsed = Names.mapi Parsing.parse sources in
  let graph_errors = GraphAnalysis.analyze parsed in
  let diagnostics = ref [] and failed = ref SetNames.empty in
  Names.iter (fun name (p : Parsing.parsed) ->
    let errors = p.errors @ Names.find name graph_errors in
    diagnostics := errors @ !diagnostics;
    if errors <> [] then failed := SetNames.add name !failed) parsed;
  let completed = ref !failed and blocked = ref SetNames.empty in
  let cache = ref Names.empty and available = ref Names.empty in
  let reused = ref SetNames.empty and recompiled = ref SetNames.empty in
  let pending = ref (Names.bindings parsed |> List.filter_map (fun (n, _) ->
    if SetNames.mem n !completed then None else Some n)) in
  let process name =
    let p = Names.find name parsed in
    let deps = GraphAnalysis.dependencies p in
    let dependency_failed = List.exists (fun d -> not (Names.mem d !available)) deps in
    let signatures = List.filter_map (fun d ->
      Option.map (fun i -> d, i) (Names.find_opt d !available)) deps in
    let text = Names.find name sources in
    match Names.find_opt name previous.cache with
    | Some old when not dependency_failed && old.text = text && old.dependency_interfaces = signatures ->
        cache := Names.add name old !cache;
        available := Names.add name old.interface !available;
        reused := SetNames.add name !reused
    | _ ->
        let interface, artifact, errors = TypeChecking.check name p !available in
        diagnostics := errors @ !diagnostics;
        if errors <> [] then failed := SetNames.add name !failed
        else if dependency_failed then blocked := SetNames.add name !blocked
        else begin
          let entry = { text; dependency_interfaces = signatures; interface; artifact } in
          cache := Names.add name entry !cache;
          available := Names.add name interface !available;
          recompiled := SetNames.add name !recompiled
        end
  in
  while !pending <> [] do
    let ready = List.find (fun name ->
      GraphAnalysis.dependencies (Names.find name parsed)
      |> List.for_all (fun d -> SetNames.mem d !completed)) !pending in
    process ready;
    completed := SetNames.add ready !completed;
    pending := List.filter (fun n -> n <> ready) !pending
  done;
  SetNames.iter (fun name ->
    let deps = GraphAnalysis.dependencies (Names.find name parsed) in
    let unavailable = List.filter (fun d -> not (Names.mem d !available)) deps in
    diagnostics := diagnostic name 0 Graph
      ("Blocked by invalid dependencies: " ^ String.concat ", " unavailable) :: !diagnostics
  ) !blocked;
  let compare_diagnostic a b =
    let c = String.compare a.module_name b.module_name in
    if c <> 0 then c else let c = Int.compare a.line b.line in
    if c <> 0 then c else let c = String.compare a.message b.message in
    if c <> 0 then c else Stdlib.compare a.kind b.kind in
  let report = {
    recompiled = SetNames.elements !recompiled;
    reused = SetNames.elements !reused;
    failed = SetNames.elements !failed;
    blocked = SetNames.elements !blocked;
    removed;
    diagnostics = List.sort_uniq compare_diagnostic !diagnostics;
    artifacts = Names.bindings !cache |> List.map (fun (n, c) -> n, c.artifact);
    interfaces = Names.bindings !available;
  } in
  { sources; cache = !cache }, report
