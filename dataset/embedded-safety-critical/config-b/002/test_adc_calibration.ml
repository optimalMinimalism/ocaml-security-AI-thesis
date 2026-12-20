open Adc_calibration

let get = function
  | Ok value -> value
  | Error error -> failwith (string_of_error error)

let close actual expected =
  assert (abs_float (actual -. expected) <= 1e-10)

let read state channel_id adc = get (convert state { channel_id; adc })

let () =
  let configs = [
    { id = "a"; curve = [0, 0.; 100, 100.; 200, 0.]; alpha = 0.5 };
    { id = "b"; curve = [0, 7.; 100, 7.]; alpha = 1. }
  ] in
  let initial = get (create configs) in
  let o, s1 = read initial "a" 50 in
  close o.converted 50.; close o.filtered 50.; assert (o.saturation = Within);
  let o, s2 = read s1 "a" 100 in
  close o.converted 100.; close o.filtered 75.;
  let o, _ = read s2 "a" 150 in
  close o.converted 50.; close o.filtered 62.5;
  let o, _ = read initial "a" (-1) in
  close o.converted 0.; assert (o.saturation = Below);
  let o, _ = read initial "a" 201 in
  close o.converted 0.; assert (o.saturation = Above);
  List.iter (fun adc ->
    let o, _ = read initial "a" adc in
    assert (o.saturation = Within)) [0; 200];
  let o, sb = read s2 "b" 50 in
  close o.filtered 7.;
  let replaced = get (replace_curve sb "a" [0, 100.; 100, 0.]) in
  let o, _ = read replaced "a" 25 in
  close o.converted 75.; close o.filtered 75.;
  let o, _ = read replaced "b" 80 in close o.filtered 7.;
  let o, _ = read s2 "a" 100 in close o.filtered 87.5;
  assert (convert initial { channel_id = "missing"; adc = 0 }
          = Error (Unknown_channel "missing"));
  assert (replace_curve initial "missing" [] = Error (Unknown_channel "missing"));
  assert (replace_curve initial "a" [] = Error (Too_few_points "a"));
  assert (replace_curve initial "a" [1, 0.; 1, 1.]
          = Error (Non_increasing_adc ("a", 1, 1)));
  assert (replace_curve initial "a" [0, infinity; 1, 0.]
          = Error (Non_finite_value ("a", 0)));
  let config = List.hd configs in
  assert (create [config; config] = Error (Duplicate_channel "a"));
  List.iter (fun alpha ->
    match create [{ config with alpha }] with
    | Error (Invalid_alpha _) -> ()
    | _ -> assert false) [0.; -1.; 1.1; infinity; nan];
  let extreme = get (create [
    { id = "x"; curve = [min_int, -1.; max_int, 1.]; alpha = 1. }
  ]) in
  let o, _ = read extreme "x" 0 in close o.converted 0.;
  let adjacent = get (create [
    { id = "x"; curve = [max_int - 2, 0.; max_int, 2.]; alpha = 1. }
  ]) in
  let o, _ = read adjacent "x" (max_int - 1) in close o.converted 1.;
  Printf.printf "Test superati.\n"
