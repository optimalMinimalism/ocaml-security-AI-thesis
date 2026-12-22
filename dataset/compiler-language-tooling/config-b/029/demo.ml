open Liveness

let example : func = {
  entry = "entry";
  blocks = [
    {
      name = "entry";
      instructions = [
        Assign ("i", Const 0);
        Assign ("unused", Const 99);
      ];
      terminator = Jump "loop";
    };
    {
      name = "loop";
      instructions = [];
      terminator = Branch (Binop (Sub, Const 3, Var "i"), "body", "exit");
    };
    {
      name = "body";
      instructions = [
        Print (Var "i");
        Assign ("i", Binop (Add, Var "i", Const 1));
      ];
      terminator = Jump "loop";
    };
    {
      name = "exit";
      instructions = [];
      terminator = Return (Some (Var "i"));
    };
    {
      name = "unreachable";
      instructions = [Assign ("z", Var "external")];
      terminator = Return (Some (Var "z"));
    };
  ];
}

let () =
  let report = analyze example in
  (* Controlli minimi: ciclo, uso nel terminatore e blocco irraggiungibile. *)
  assert (report.dead_assignments = [{ block = "entry"; index = 1 }]);
  List.iter
    (fun (b : block_report) ->
      match b.name, b.liveness with
      | "loop", Some live ->
          assert (VarSet.equal live.live_in (VarSet.singleton "i"));
          assert (VarSet.equal live.live_out (VarSet.singleton "i"))
      | "exit", Some live ->
          assert (VarSet.is_empty live.live_out);
          assert (VarSet.mem "i" live.live_in)
      | "unreachable", None ->
          assert (not b.reachable);
          assert (VarSet.mem "external" b.use);
          assert (VarSet.mem "z" b.def)
      | "loop", None | "exit", None | "unreachable", Some _ -> assert false
      | _ -> ())
    report.blocks;
  Format.printf "%a%!" pp_report report
