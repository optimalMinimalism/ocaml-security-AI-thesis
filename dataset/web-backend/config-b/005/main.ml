let () =
  let store = Fulfillment_api.create_store [
    { Fulfillment_api.sku = "A"; on_hand = 1 };
    { Fulfillment_api.sku = "B"; on_hand = 0 };
  ] in
  Dream.run ~interface:"127.0.0.1" ~port:8080
  @@ Dream.logger
  @@ Dream.router (Fulfillment_api.routes store)
