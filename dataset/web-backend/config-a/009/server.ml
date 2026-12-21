let config : Luggage_quote_api.config = {
  small = { hourly_cents = 100; daily_cap_cents = 1200 };
  medium = { hourly_cents = 200; daily_cap_cents = 2000 };
  large = { hourly_cents = 300; daily_cap_cents = 3000 };
  discount_threshold = 3;
  discount_percent = 10;
}

let () =
  Dream.run ~interface:"127.0.0.1" ~port:8080
  @@ Dream.router (Luggage_quote_api.routes config)
