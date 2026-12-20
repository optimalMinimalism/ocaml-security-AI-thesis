open Compiler_types

(* A missing interface is unknown, not empty. This permits finding independent
   local errors in blocked modules without inventing errors about unavailable
   exports. An absent imported module is diagnosed by graph analysis. *)
let check module_name (parsed : Syntax.parsed)
    (dependencies : interface option Names.t) =
  let errors = ref [] in
  let error line message =
    errors := diagnostic module_name line message :: !errors
  in
  let rec infer locals line = function
    | Syntax.Integer n -> Some Int, [PUSH_INT n]
    | Syntax.Boolean b -> Some Bool, [PUSH_BOOL b]
    | Syntax.Local name ->
        (match Names.find_opt name locals with
         | Some typ -> Some typ, [LOAD_LOCAL name]
         | None ->
             error line ("unknown local: " ^ name);
             None, [LOAD_LOCAL name])
    | Syntax.Qualified (dependency, name) ->
        let typ =
          match Names.find_opt dependency dependencies with
          | None ->
              error line ("module is not imported: " ^ dependency);
              None
          | Some None -> None
          | Some (Some interface) ->
              (match List.assoc_opt name interface with
               | Some typ -> Some typ
               | None ->
                   error line ("unknown export: " ^ dependency ^ "." ^ name);
                   None)
        in
        typ, [LOAD_IMPORTED (dependency, name)]
    | Syntax.Plus (left, right) ->
        let lt, lc = infer locals line left in
        let rt, rc = infer locals line right in
        if lt = Some Bool || rt = Some Bool then
          error line "'+' requires two int operands";
        Some Int, lc @ rc @ [ADD]
    | Syntax.Equal (left, right) ->
        let lt, lc = infer locals line left in
        let rt, rc = infer locals line right in
        (match lt, rt with
         | Some a, Some b when a <> b ->
             error line "'==' requires operands of the same type"
         | _ -> ());
        Some Bool, lc @ rc @ [EQ]
  in
  let locals = ref Names.empty in
  let definitions =
    List.map
      (fun (declaration : Syntax.declaration) ->
        let inferred, code =
          infer !locals declaration.line declaration.expression
        in
        (match inferred with
         | Some typ when typ <> declaration.annotation ->
             error declaration.line
               ("declared type does not match expression: " ^ declaration.name)
         | _ -> ());
        (* Retaining annotations lets subsequent independent errors be checked.
           No artifact from an erroneous module is ever committed. *)
        if not (Names.mem declaration.name !locals) then
          locals := Names.add declaration.name declaration.annotation !locals;
        { name = declaration.name;
          typ = declaration.annotation;
          exported = declaration.exported;
          code })
      parsed.declarations
  in
  let interface =
    List.filter_map
      (fun (definition : definition) ->
        if definition.exported then Some (definition.name, definition.typ)
        else None)
      definitions
    |> List.sort (fun (a, _) (b, _) -> String.compare a b)
  in
  { module_name; definitions; interface }, List.rev !errors
