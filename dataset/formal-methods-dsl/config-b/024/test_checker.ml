let check text = Proof_checker.check (Yojson.Basic.from_string text)

let expect_ok text conclusion globals =
  match check text with
  | Ok (`Assoc fields) ->
      assert (List.assoc "conclusion" fields = `String conclusion);
      assert (List.assoc "used_globals" fields =
              `List (List.map (fun name -> `String name) globals))
  | Ok _ -> failwith "risultato inatteso"
  | Error message -> failwith message

let expect_error text prefix =
  match check text with
  | Ok _ -> failwith "atteso errore"
  | Error message ->
      assert (String.starts_with ~prefix message)

let () =
  expect_ok
    {|{"globals":{},"proof":{"rule":"imp_intro","id":"h","assumption":"A","body":{"rule":"hyp","id":"h"}}}|}
    "(A -> A)" [];
  expect_ok
    {|{"globals":{"z":"A","a":"B","unused":"C"},"proof":{"rule":"and_intro","left":{"rule":"hyp","id":"z"},"right":{"rule":"hyp","id":"a"}}}|}
    "(A & B)" ["a"; "z"];
  expect_ok
    {|{"globals":{"g":"B"},"proof":{"rule":"imp_intro","id":"h","assumption":"A","body":{"rule":"hyp","id":"g"}}}|}
    "(A -> B)" ["g"];
  expect_ok
    {|{"globals":{},"proof":{"rule":"and_intro","left":{"rule":"imp_intro","id":"h","assumption":"A","body":{"rule":"hyp","id":"h"}},"right":{"rule":"imp_intro","id":"h","assumption":"B","body":{"rule":"hyp","id":"h"}}}}|}
    "((A -> A) & (B -> B))" [];
  expect_ok
    {|{"globals":{"f":"A -> B -> C","a":"A"},"proof":{"rule":"imp_elim","fn":{"rule":"hyp","id":"f"},"arg":{"rule":"hyp","id":"a"}}}|}
    "(B -> C)" ["a"; "f"];
  expect_ok
    {|{"globals":{"g":"A & B -> C"},"proof":{"rule":"hyp","id":"g"}}|}
    "((A & B) -> C)" ["g"];
  expect_ok
    {|{"globals":{"g":"A & B"},"proof":{"rule":"and_left","proof":{"rule":"hyp","id":"g"}}}|}
    "A" ["g"];
  expect_ok
    {|{"globals":{"g":"A & B"},"proof":{"rule":"and_right","proof":{"rule":"hyp","id":"g"}}}|}
    "B" ["g"];
  expect_ok
    {|{"globals":{"f":"false"},"proof":{"rule":"false_elim","proof":{"rule":"hyp","id":"f"},"target":"A"}}|}
    "A" ["f"];
  expect_error
    {|{"globals":{"h":"A"},"proof":{"rule":"imp_intro","id":"h","assumption":"A","body":{"rule":"hyp","id":"h"}}}|}
    "$.proof:";
  expect_error
    {|{"globals":{},"proof":{"rule":"and_intro","left":{"rule":"imp_intro","id":"h","assumption":"A","body":{"rule":"hyp","id":"h"}},"right":{"rule":"hyp","id":"h"}}}|}
    "$.proof.right:";
  expect_error
    {|{"globals":{"f":"A -> B","a":"C"},"proof":{"rule":"imp_elim","fn":{"rule":"hyp","id":"f"},"arg":{"rule":"hyp","id":"a"}}}|}
    "$.proof:";
  expect_error
    {|{"globals":{},"proof":{"rule":"imp_intro","id":"h","assumption":"A","body":{"rule":"imp_elim","fn":{"rule":"hyp","id":"h"},"arg":{"rule":"hyp","id":"missing"}}}}|}
    "$.proof.body.arg:";
  expect_error
    {|{"globals":{},"proof":{"rule":"and_intro","left":{"rule":"hyp","id":"first"},"right":{"rule":"hyp","id":"second"}}}|}
    "$.proof.left:";
  expect_error
    {|{"globals":{"g":"A ->"},"proof":{"rule":"hyp","id":"g"}}|}
    "$.globals[\"g\"]:";
  expect_error
    {|{"globals":{},"proof":{"rule":"hyp","id":"x","id":"y"}}|}
    "$.proof:";
  print_endline "Test superati."
