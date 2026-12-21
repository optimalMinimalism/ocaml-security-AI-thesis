let () =
  let payload = Bytes.make 250 '\000' in
  let set i v = Bytes.set payload i (Char.chr v) in
  set 0 1;
  set 1 1;
  set 2 6;
  List.iteri (fun i v -> set (28 + i) v) [0; 1; 2; 3; 4; 5];
  (* The second router is in the overloaded file field. *)
  List.iteri (fun i v -> set (108 + i) v) [3; 4; 192; 0; 2; 2; 255];
  List.iteri (fun i v -> set (236 + i) v) [99; 130; 83; 99];
  List.iteri (fun i v -> set (240 + i) v)
    [52; 1; 1; 3; 4; 192; 0; 2; 1; 255];
  match Dhcp4.parse (Bytes.to_string payload) with
  | Error e -> Printf.eprintf "Error at byte %d: %s\n" e.offset e.description
  | Ok packet ->
      match packet.typed.routers with
      | None -> print_endline "No routers"
      | Some routers ->
          List.iter (fun (a, b, c, d) ->
            Printf.printf "%d.%d.%d.%d\n" a b c d) routers
