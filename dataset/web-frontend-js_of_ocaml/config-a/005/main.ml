open Js_of_ocaml
open Museum_visit

let config =
  let rooms : room list = [
    { room_id = "antica"; name = "Sala antica"; theme = "Storia";
      recommended_duration = 30; opens_at = 550; closes_at = 1020 };
    { room_id = "arte"; name = "Galleria d'arte"; theme = "Arte";
      recommended_duration = 25; opens_at = 540; closes_at = 1080 };
    { room_id = "scienza"; name = "Sala della scienza"; theme = "Scienza";
      recommended_duration = 20; opens_at = 570; closes_at = 1050 };
  ] in
  let sessions : guided_session list = [
    { session_id = "antica-tour"; title = "Voci dell'antichità";
      session_theme = "Storia"; room_id = "antica";
      starts_at = 600; duration = 30 };
    { session_id = "scienza-demo"; title = "Esperimenti dal vivo";
      session_theme = "Scienza"; room_id = "scienza";
      starts_at = 690; duration = 25 };
  ] in
  let positions = [| Entrance; At_room "antica"; At_room "arte"; At_room "scienza" |] in
  let matrix = [|
    [| 0; 5; 8; 10 |];
    [| 5; 0; 7; 12 |];
    [| 8; 7; 0; 6 |];
    [| 10; 12; 6; 0 |];
  |] in
  let transfers = Array.to_list (Array.mapi (fun i origin ->
    Array.to_list (Array.mapi (fun j destination ->
      { origin; destination; minutes = matrix.(i).(j) }) positions)) positions)
    |> List.concat in
  { catalog = { rooms; sessions }; transfers; entry_time = 540; exit_time = 780;
    initial_steps = [Room "antica"; Session "antica-tour";
      Room "arte"; Session "scienza-demo"; Room "scienza"] }

let () =
  let root = Dom_html.getElementById "museum" in
  Museum_visit.mount root config
