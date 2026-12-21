# Delivery archive example

Requires OCaml 5.x, Dune 3.x, Yojson, and a tar executable. The Unix library is supplied with OCaml. Install the external dependencies with `opam install dune yojson`.

Create two sample files and run the demonstration from the project directory:

```sh
mkdir -p example
printf 'Hello\n' > example/one.txt
printf 'World\n' > example/two.txt
dune exec ./demo.exe -- example /usr/bin/tar example.tar
tar -tf example.tar
```

The archive contains `./one.txt`, `./two.txt`, and a generated `./.delivery-index-*.json` index. The index lists the two selected paths and their sizes. The destination must not already exist. The process must have permission to create files in the working and destination directories. On failure, the report identifies the temporary archive when present. Preparation and operating system errors raise exceptions. The caller should keep the selected files stable during creation.
