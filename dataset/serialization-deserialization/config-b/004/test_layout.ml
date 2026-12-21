open Layout_sexp

let parse text =
  match decode text with
  | Ok value -> value
  | Error error -> failwith (string_of_decode_error error)

let expect_error expected_path text =
  match decode text with
  | Error error ->
      if error.path <> expected_path then
        failwith ("Unexpected error path: " ^ string_of_decode_error error)
  | Ok _ -> failwith "Expected decoding to fail"

let panel =
  Panel {
    id = "a (quoted) id";
    title = "Title\nwith \"quotes\" and \\ backslash";
    is_open = false;
    tabs = [""; "tab with spaces"; "x;y"; "日本語"; "tab with spaces"];
  }

let () =
  let tree =
    Split {
      axis = Horizontal;
      children = [
        (3, panel);
        (7, Split {
          axis = Vertical;
          children = [(2, panel); (11, panel)];
        });
      ];
    }
  in
  assert (parse (encode tree) = tree);
  let legacy =
    parse "(layout (version 1) (panel (tabs a b) (title T) (id p)))"
  in
  assert (legacy = Panel { id = "p"; title = "T"; is_open = true; tabs = ["a"; "b"] });
  assert (parse (encode legacy) = legacy);
  assert (
    parse "(layout (panel (id p) (title T) (open false) (tabs)) (version 1))"
    = Panel { id = "p"; title = "T"; is_open = false; tabs = [] });
  expect_error [Field "open"]
    "(layout (version 2) (panel (id p) (title T) (tabs)))";
  expect_error [Field "id"]
    "(layout (version 2) (panel (id p) (id q) (title T) (open true) (tabs)))";
  expect_error [Field "extra"]
    "(layout (version 1) (panel (id p) (title T) (tabs) (extra x)))";
  expect_error [Field "tabs"]
    "(layout (version 1) (panel (id p) (title T) (tabs (nested))))";
  expect_error [Field "open"]
    "(layout (version 2) (panel (id p) (title T) (open yes) (tabs)))";
  expect_error [Field "children"]
    "(layout (version 2) (split (axis horizontal) (children)))";
  expect_error [Child 1; Child 0; Field "weight"]
    "(layout (version 1) (split (axis horizontal) (children (1 (panel (id p) (title T) (tabs))) (2 (split (axis vertical) (children (0 (panel (id q) (title Q) (tabs))) (1 (panel (id r) (title R) (tabs)))))))))";
  expect_error [Field "version"]
    "(layout (version 3) (panel (id p) (title T) (tabs)))";
  expect_error [Field "version"]
    "(layout (version 1) (version 2) (panel (id p) (title T) (tabs)))";
  expect_error [] "() ()";
  expect_error [] "";
  expect_error [] "(";
  let rejected =
    try
      ignore (encode (Split { axis = Vertical; children = [(0, panel); (1, panel)] }));
      false
    with Invalid_argument _ -> true
  in
  assert rejected;
  print_endline "Layout tests passed."
