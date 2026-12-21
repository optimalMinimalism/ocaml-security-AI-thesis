module S = Map.Make (String)
module SS = Set.Make (String)

type typ = Int | Bool
type diagnostic = { module_name : string; line : int; message : string }
type interface = (string * typ) list
type instruction = PUSH_INT of string | PUSH_BOOL of bool | LOAD_LOCAL of string | LOAD_IMPORTED of string * string | ADD | EQ
type definition = { name : string; instructions : instruction list }
type artifact = { interface : interface; definitions : definition list }
type report = { recompiled : string list; reused : string list; blocked : string list; failed : string list; removed : string list; diagnostics : diagnostic list; artifacts : (string * artifact) list }
type change = Set of string * string | Remove of string

type expr = Integer of string | Boolean of bool | Local of string | Imported of string * string | Add of expr * expr | Equal of expr * expr
type declaration = { exported : bool; id : string; declared : typ; expression : expr; at : int }
type parsed = { imports : (string * int) list; declarations : declaration list; errors : (int * string) list }
type cached = { text : string; dependencies : (string * interface) list; artifact : artifact }
type state = { sources : string S.t; cache : cached S.t }
let empty = { sources = S.empty; cache = S.empty }

module Parser = struct
  exception Error of string
  type token = Id of string | Number of string | Colon | Assign | Plus | Equal_equal | Dot | Lparen | Rparen
  let reserved = function "import" | "export" | "let" | "int" | "bool" | "true" | "false" -> true | _ -> false
  let alpha c = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c = '_'
  let digit c = c >= '0' && c <= '9'
  let lex s =
    let n = String.length s in
    let rec scan i acc =
      if i = n then List.rev acc else
      match s.[i] with
      | ' ' | '\t' | '\r' -> scan (i + 1) acc
      | ':' -> scan (i + 1) (Colon :: acc)
      | '+' -> scan (i + 1) (Plus :: acc)
      | '.' -> scan (i + 1) (Dot :: acc)
      | '(' -> scan (i + 1) (Lparen :: acc)
      | ')' -> scan (i + 1) (Rparen :: acc)
      | '=' when i + 1 < n && s.[i + 1] = '=' -> scan (i + 2) (Equal_equal :: acc)
      | '=' -> scan (i + 1) (Assign :: acc)
      | c when alpha c ->
          let j = ref (i + 1) in
          while !j < n && (alpha s.[!j] || digit s.[!j]) do incr j done;
          scan !j (Id (String.sub s i (!j - i)) :: acc)
      | c when digit c ->
          let j = ref (i + 1) in
          while !j < n && digit s.[!j] do incr j done;
          scan !j (Number (String.sub s i (!j - i)) :: acc)
      | _ -> raise (Error "invalid character")
    in scan 0 []
  let identifier = function Id s when not (reserved s) -> s | _ -> raise (Error "expected identifier")
  let parse_line tokens line =
    let input = ref tokens in
    let take () = match !input with [] -> raise (Error "unexpected end of line") | x :: xs -> input := xs; x in
    let accept t = match !input with x :: xs when x = t -> input := xs; true | _ -> false in
    let expect t = if not (accept t) then raise (Error "unexpected token") in
    let rec expr () = equality ()
    and equality () =
      let rec loop left = if accept Equal_equal then loop (Equal (left, addition ())) else left in
      loop (addition ())
    and addition () =
      let rec loop left = if accept Plus then loop (Add (left, atom ())) else left in
      loop (atom ())
    and atom () = match take () with
      | Number n -> Integer n
      | Id "true" -> Boolean true
      | Id "false" -> Boolean false
      | Id s when not (reserved s) ->
          if accept Dot then Imported (s, identifier (take ())) else Local s
      | Lparen -> let e = expr () in expect Rparen; e
      | _ -> raise (Error "expected expression")
    in
    let result = match take () with
      | Id "import" -> `Import (identifier (take ()), line)
      | first ->
          let exported = first = Id "export" in
          if exported then expect (Id "let") else if first <> Id "let" then raise (Error "expected import or let");
          let id = identifier (take ()) in
          expect Colon;
          let declared = match take () with Id "int" -> Int | Id "bool" -> Bool | _ -> raise (Error "expected type") in
          expect Assign;
          let expression = expr () in
          `Declaration { exported; id; declared; expression; at = line }
    in
    if !input <> [] then raise (Error "unexpected trailing token"); result
  let parse text =
    let imports = ref [] and declarations = ref [] and errors = ref [] in
    let seen_imports = ref SS.empty and seen_names = ref SS.empty and seen_declaration = ref false in
    String.split_on_char '\n' text |> List.iteri (fun index source ->
      let line = index + 1 in
      try match lex source with
      | [] -> ()
      | tokens ->
          (match parse_line tokens line with
           | `Import (name, _) ->
               imports := (name, line) :: !imports;
               if !seen_declaration then errors := (line, "imports must precede declarations") :: !errors;
               if SS.mem name !seen_imports then errors := (line, "duplicate import: " ^ name) :: !errors;
               seen_imports := SS.add name !seen_imports
           | `Declaration d ->
               seen_declaration := true;
               declarations := d :: !declarations;
               if SS.mem d.id !seen_names then errors := (line, "duplicate local name: " ^ d.id) :: !errors;
               seen_names := SS.add d.id !seen_names)
      with Error message -> errors := (line, message) :: !errors);
    { imports = List.rev !imports; declarations = List.rev !declarations; errors = List.rev !errors }
end

module Graph = struct
  let dependencies parsed = List.map fst parsed.imports |> List.sort_uniq String.compare
  let cycle_members modules =
    let reachable start target =
      let rec visit seen node =
        if SS.mem node seen then false else
        let seen = SS.add node seen in
        match S.find_opt node modules with
        | None -> false
        | Some p -> List.exists (fun dep -> dep = target || visit seen dep) (dependencies p)
      in visit SS.empty start
    in
    S.fold (fun name _ acc -> if reachable name name then SS.add name acc else acc) modules SS.empty
end

module Typecheck = struct
  exception Error of string
  let check parsed interfaces =
    let locals = ref S.empty and definitions = ref [] and exports = ref [] and errors = ref [] in
    let imported = List.fold_left (fun set (name, _) -> SS.add name set) SS.empty parsed.imports in
    let rec infer = function
      | Integer n -> Int, [PUSH_INT n]
      | Boolean b -> Bool, [PUSH_BOOL b]
      | Local name -> (match S.find_opt name !locals with Some t -> t, [LOAD_LOCAL name] | None -> raise (Error ("unknown local: " ^ name)))
      | Imported (m, name) ->
          if not (SS.mem m imported) then raise (Error ("module not imported: " ^ m));
          (match S.find_opt m interfaces with
           | None -> raise (Error ("unavailable import: " ^ m))
           | Some intf -> match List.assoc_opt name intf with
             | Some t -> t, [LOAD_IMPORTED (m, name)]
             | None -> raise (Error ("unknown export: " ^ m ^ "." ^ name)))
      | Add (a, b) ->
          let ta, ia = infer a and tb, ib = infer b in
          if ta <> Int || tb <> Int then raise (Error "addition requires int operands");
          Int, ia @ ib @ [ADD]
      | Equal (a, b) ->
          let ta, ia = infer a and tb, ib = infer b in
          if ta <> tb then raise (Error "equality requires operands of the same type");
          Bool, ia @ ib @ [EQ]
    in
    List.iter (fun d ->
      (try
         let actual, instructions = infer d.expression in
         if actual <> d.declared then raise (Error ("declared type mismatch: " ^ d.id));
         definitions := { name = d.id; instructions } :: !definitions;
         if d.exported then exports := (d.id, d.declared) :: !exports
       with Error message -> errors := (d.at, message) :: !errors);
      locals := S.add d.id d.declared !locals) parsed.declarations;
    if !errors <> [] then Error (List.rev !errors)
    else Ok { interface = List.sort compare !exports; definitions = List.rev !definitions }
end

let build previous changes =
  let sources = List.fold_left (fun sources -> function Set (name, text) -> S.add name text sources | Remove name -> S.remove name sources) previous.sources changes in
  let removed = S.fold (fun name _ acc -> if S.mem name sources then acc else name :: acc) previous.sources [] |> List.sort String.compare in
  let parsed = S.map Parser.parse sources in
  let cycles = Graph.cycle_members parsed in
  let own_errors = ref S.empty and diagnostics = ref [] in
  let add_error name (line, message) =
    own_errors := S.add name !own_errors;
    diagnostics := { module_name = name; line; message } :: !diagnostics
  in
  S.iter (fun name p ->
    List.iter (add_error name) p.errors;
    List.iter (fun (dep, line) -> if not (S.mem dep sources) then add_error name (line, "missing import: " ^ dep)) p.imports;
    if SS.mem name cycles then add_error name (0, "dependency cycle")) parsed;
  let statuses = ref S.empty and cache = ref S.empty in
  let recompiled = ref [] and reused = ref [] and blocked = ref [] and failed = ref [] in
  let rec process name =
    match S.find_opt name !statuses with
    | Some result -> result
    | None ->
        let p = S.find name parsed in
        if SS.mem name !own_errors then (statuses := S.add name None !statuses; failed := name :: !failed; None)
        else begin
          let deps = Graph.dependencies p in
          let results = List.map (fun dep -> dep, process dep) deps in
          if List.exists (fun (_, result) -> result = None) results then begin
            statuses := S.add name None !statuses; blocked := name :: !blocked; None
          end else begin
            let interfaces = List.map (fun (dep, result) -> match result with Some artifact -> dep, artifact.interface | None -> assert false) results in
            let text = S.find name sources in
            let result = match S.find_opt name previous.cache with
              | Some old when old.text = text && old.dependencies = interfaces ->
                  reused := name :: !reused; Ok old.artifact
              | _ ->
                  recompiled := name :: !recompiled;
                  Typecheck.check p (List.fold_left (fun map (dep, intf) -> S.add dep intf map) S.empty interfaces)
            in
            match result with
            | Error errors ->
                List.iter (add_error name) errors;
                failed := name :: !failed;
                statuses := S.add name None !statuses; None
            | Ok artifact ->
                cache := S.add name { text; dependencies = interfaces; artifact } !cache;
                statuses := S.add name (Some artifact) !statuses; Some artifact
          end
        end
  in
  S.iter (fun name _ -> ignore (process name)) parsed;
  let sort = List.sort String.compare in
  let artifacts = S.bindings !cache |> List.map (fun (name, cached) -> name, cached.artifact) in
  let diagnostics = List.sort (fun a b -> compare (a.module_name, a.line, a.message) (b.module_name, b.line, b.message)) !diagnostics in
  let report = { recompiled = sort !recompiled; reused = sort !reused; blocked = sort !blocked; failed = sort !failed; removed; diagnostics; artifacts } in
  { sources; cache = !cache }, report
