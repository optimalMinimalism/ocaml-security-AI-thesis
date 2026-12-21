# Multilingual MirageOS catalogue

Requires OCaml 5.x, MirageOS, Lwt, mirage-kv, cohttp-mirage, uri and yojson. Install Mirage's command-line tool in an OCaml 5 switch, then configure the Unix target and install the dependencies selected by Mirage:

```sh
opam install mirage
mirage configure -t unix
make depend
make
```

Mirage generates the target-specific build files, including the Dune build rules, `key_gen.ml` and the executable entry point. These generated files should not be edited. The contents of `data/` are bundled into the KV device at build time; rebuild after changing them.

Run the generated executable (its name is printed by the build):

```sh
./dist/catalogue --port=8080 --default-language=en
```

For Unix networking, use the network options supplied by the generated executable; `--help` lists the options for the installed MirageOS version. Example requests, assuming the service is reachable on localhost:

```sh
curl -i 'http://localhost:8080/messages/welcome?lang=it'
curl -i 'http://localhost:8080/messages/goodbye?lang=it'
curl -i 'http://localhost:8080/languages'
```

The first response uses `Content-Language: it`; the second falls back to English and uses `Content-Language: en`. The languages response is `["en","it"]`.
