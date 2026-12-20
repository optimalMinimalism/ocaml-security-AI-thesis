open Cmdliner

let config source output label excludes destination =
  { Config.source; output; label; excludes; destination }

let source_arg =
  let doc = "Directory sorgente da archiviare." in
  Arg.(required & opt (some string) None & info [ "source" ] ~docv:"DIR" ~doc)

let output_arg =
  let doc = "Directory in cui creare l'archivio compresso." in
  Arg.(required & opt (some string) None & info [ "output" ] ~docv:"DIR" ~doc)

let label_arg =
  let doc = "Etichetta da usare nel nome dell'archivio." in
  Arg.(required & opt (some string) None & info [ "label" ] ~docv:"LABEL" ~doc)

let excludes_arg =
  let doc = "Pattern da escludere dal backup. Può essere indicato più volte." in
  Arg.(value & opt_all string [] & info [ "exclude" ] ~docv:"PATTERN" ~doc)

let destination_arg =
  let doc = "Destinazione opzionale per rsync, per esempio host:/path oppure /path/locale." in
  Arg.(value & opt (some string) None & info [ "destination" ] ~docv:"DEST" ~doc)

let term =
  Term.(const config $ source_arg $ output_arg $ label_arg $ excludes_arg $ destination_arg)

let info =
  let doc = "crea un archivio tar.gz e opzionalmente lo copia con rsync" in
  let man =
    [ `S Manpage.s_description
    ; `P "backup_runner crea un archivio compresso di una directory usando tar."
    ; `P "Se --destination è presente, copia l'archivio prodotto usando rsync."
    ; `S Manpage.s_examples
    ; `P "backup_runner --source ./project --output ./backups --label nightly --exclude _build --exclude '*.tmp' --destination backup@example.org:/srv/backups"
    ]
  in
  Cmd.info "backup_runner" ~version:"1.0.0" ~doc ~man

let cmd run = Cmd.v info Term.(const run $ term)
