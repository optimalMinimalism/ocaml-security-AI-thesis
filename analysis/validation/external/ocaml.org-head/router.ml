let v2_assets_route ~root =
  let prefix = "/conferences/ocaml" in
  Dream.get (prefix ^ "/**")
    (Dream.static ~loader:Handler.v2_asset (root ^ prefix))

