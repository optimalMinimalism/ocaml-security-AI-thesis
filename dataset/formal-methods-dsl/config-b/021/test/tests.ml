let expect source expected =
  match Typed_dsl.Typecheck.check_string source with
  | Ok actual when actual = expected -> ()
  | Ok actual -> failwith (Printf.sprintf "%S: atteso %S, ottenuto %S" source expected actual)
  | Error message -> failwith message

let reject source =
  match Typed_dsl.Typecheck.check_string source with
  | Error _ -> ()
  | Ok ty -> failwith (Printf.sprintf "%S accettato con tipo %s" source ty)

let () =
  expect "fun (x : Int) -> (x, true)" "Int -> Int * Bool";
  expect "let x = true in let x = 1 in x" "Int";
  expect "let x = 1 in (let x = true in x, x)" "Bool * Int";
  expect "(fun (x : Int) -> x) 42" "Int";
  expect "fst (1, false)" "Int";
  expect "snd (1, false)" "Bool";
  expect "inl[Bool] 1" "Int + Bool";
  expect "inr[Int] true" "Int + Bool";
  expect "case inl[Bool] 1 of inl x -> x | inr y -> 0" "Int";
  expect "fun (f : Int -> Bool -> Int) -> f" "(Int -> Bool -> Int) -> Int -> Bool -> Int";
  expect "fun (x : Int * (Bool * Int)) -> x" "Int * (Bool * Int) -> Int * (Bool * Int)";
  expect "fun (x : (Int + Bool) * Int) -> x" "(Int + Bool) * Int -> (Int + Bool) * Int";
  reject "x";
  reject "1 true";
  reject "(fun (x : Int) -> x) false";
  reject "if 1 then true else false";
  reject "if true then 1 else false";
  reject "fst true";
  reject "case true of inl x -> x | inr y -> y";
  reject "case inl[Bool] 1 of inl x -> x | inr y -> y";
  reject "let x = x in x";
  reject "let id = fun (x : Int) -> x in (id 1, id true)";
  reject "fun (x : Int) ->";
  reject "true false )";
  match Typed_dsl.Typecheck.check_string "let x = 1 in\n  missing" with
  | Error message when String.starts_with ~prefix:"riga 2, colonna 3:" message -> ()
  | _ -> failwith "Posizione diagnostica errata"
