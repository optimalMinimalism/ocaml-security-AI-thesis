let catalog : Menu_api.dish list = [
  { id = 1; date = "2026-12-21"; name = "Pasta al pomodoro";
    category = "Primi"; vegetarian = true; price_cents = 550 };
  { id = 2; date = "2026-12-21"; name = "Risotto ai funghi";
    category = "Primi"; vegetarian = true; price_cents = 601 };
  { id = 3; date = "2026-12-21"; name = "Pollo al forno";
    category = "Secondi"; vegetarian = false; price_cents = 750 };
  { id = 4; date = "2026-12-21"; name = "Zuppa di verdure";
    category = "Primi"; vegetarian = true; price_cents = 550 };
]

let () =
  Dream.run ~interface:"127.0.0.1" ~port:8080
  @@ Dream.logger
  @@ Dream.router (Menu_api.routes catalog)
