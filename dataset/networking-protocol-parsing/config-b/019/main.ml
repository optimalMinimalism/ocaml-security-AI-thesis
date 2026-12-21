let () =
  let datagram = Bytes.make 250 '\000' in
  let set offset values =
    List.iteri (fun i value -> Bytes.set datagram (offset + i) (Char.chr value)) values
  in
  (* BOOTP: Ethernet, sei byte di indirizzo hardware. *)
  set 0 [1; 1; 6; 0];
  set 28 [0; 1; 2; 3; 4; 5];
  (* file contiene la seconda parte della lista router. *)
  set 108 [3; 4; 192; 0; 2; 2; 255];
  set 236 [99; 130; 83; 99];
  (* options: overload=file, seguito dal primo router. *)
  set 240 [52; 1; 1; 3; 4; 192; 0; 2; 1; 255];
  match Dhcp4.parse (Bytes.to_string datagram) with
  | Error error ->
      Printf.eprintf "Errore al byte %d: %s\n" error.offset error.description;
      exit 1
  | Ok packet ->
      match packet.typed.routers with
      | None -> print_endline "Nessun router"
      | Some routers ->
          Printf.printf "Router concatenati (%d):\n" (List.length routers);
          List.iter (fun (a, b, c, d) -> Printf.printf "%d.%d.%d.%d\n" a b c d) routers
