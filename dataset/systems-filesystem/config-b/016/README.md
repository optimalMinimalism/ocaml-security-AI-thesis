# Sample_window

Dependencies: OCaml 5.x, Dune 3.x, and the OCaml Unix library.

Run the minimal example with `dune exec ./example.exe`. It writes a temporary little-endian recording, reads indices 1 and 3, reports the incomplete final byte, and removes the file.

The reader uses a private file descriptor and seeks to each selected sample. Memory use is proportional to the returned samples. Files must be regular files and should not be modified concurrently while reading.
