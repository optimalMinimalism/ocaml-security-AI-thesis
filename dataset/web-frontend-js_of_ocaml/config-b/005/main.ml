open Js_of_ocaml
open Museum_visit

let config : config =
  let catalog = {
    rooms = [
      { room_id = "antica"; name = "Antichità"; theme = "Storia";
        recommended_minutes = 20; opens_at = 540; closes_at = 720 };
      { room_id = "arte"; name = "Galleria d'arte"; theme = "Arte";
        recommended_minutes = 25; opens_at = 570; closes_at = 780 };
      { room_id = "scienza"; name = "Scienza e strumenti"; theme = "Scienza";
        recommended_minutes = 15; opens_at = 540; closes_at = 750 }
    ];
    sessions = [
      { session_id = "arte-guidata"; title = "Leggere un dipinto"; theme = "Arte";
        room_id = "arte"; starts_at = 600; duration_minutes = 20 };
      { session_id = "scienza-guidata"; title = "Strumenti in azione"; theme = "Scienza";
        room_id = "scienza"; starts_at = 650; duration_minutes = 20 }
    ]
  } in
  let positions = [| "ingresso"; "antica"; "arte"; "scienza" |] in
  let matrix = [|
    [| 0; 5; 8; 10 |];
    [| 5; 0; 7; 12 |];
    [| 8; 7; 0; 6 |];
    [| 10; 12; 6; 0 |]
  |] in
  let transfers = Array.to_list (Array.mapi (fun i row ->
    Array.to_list (Array.mapi (fun j minutes ->
      { from_position = positions.(i); to_position = positions.(j); minutes }) row)) matrix)
    |> List.concat in
  { catalog; entrance = "ingresso"; transfers;
    entry_time = 540; exit_time = 720;
    initial_steps = [Room "antica"; Room "arte"; Session "arte-guidata";
      Room "scienza"; Session "scienza-guidata"] }

let () =
  Dom_html.window##.onload := Dom_html.handler (fun _ ->
    (match Js.Opt.to_option (Dom_html.document##getElementById (Js.string "museum")) with
     | None -> ()
     | Some root -> Museum_visit.mount root config);
    Js._false)
