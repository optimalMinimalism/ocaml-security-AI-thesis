open Cmdliner

let config_term =
  let source =
    let doc = "Directory sorgente da archiviare." in
    Arg.(required & opt (some string) None & info [ "source" ] ~docv:"DIR" ~doc)
  in
  let output =
    let doc = "Directory in cui creare l'archivio." in
    Arg.(required & opt (some string) None & info [ "output" ] ~docv:"DIR" ~doc)
  in
  let label =
    let doc = "Etichetta da usare nel nome dell'archivio." in
    Arg.(required & opt (some string) None & info [ "label" ] ~docv:"LABEL" ~doc)
  in
  let excludes =
    let doc = "Pattern da escludere. L'opzione puo' essere ripetuta." in
    Arg.(value & opt_all string [] & info [ "exclude" ] ~docv:"PATTERN" ~doc)
  in
  let destination =
    let doc = "Destinazione opzionale per rsync, locale o remota." in
    Arg.(value & opt (some string) None & info [ "destination" ] ~docv:"DEST" ~doc)
  in
  let make source output label excludes destination =
    match Config.make ~source ~output ~label ~excludes ~destination with
    | Ok config -> `Ok config
    | Error message -> `Error (false, message)
  in
  Term.(ret (const make $ source $ output $ label $ excludes $ destination))
