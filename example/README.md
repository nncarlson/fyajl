# Examples of reading JSON configuration files with fYAJL

A DOM-style JSON parser builds an in-memory tree for the application to
inspect. The SAX-style parser fYAJL delivers keys, values, and container
boundaries to callbacks during parsing. The callbacks populate the
application's own data structures and can reject invalid configuration
input as soon as it arrives.

1. **Run settings.** Start with `run-config` to see how an object key
   selects a field and typed callbacks validate and store its value.
   [Source](run-config.f90) · [Sample input](run-config.json)
2. **Grid settings.** Read `grid-config` next to see how array callbacks
   fill a fixed-size Fortran array. The reader rejects a third dimension
   as soon as it arrives and detects too few dimensions when the array
   closes. [Source](grid-config.f90) · [Sample input](grid-config.json)
3. **Named probes.** Finish with `probe-config` to see how the callbacks
   collect repeated objects into an allocatable array and detect a
   duplicate name as soon as it arrives.
   [Source](probe-config.f90) · [Sample input](probe-config.json)

## Build and run

CMake builds all three examples by default and copies each sample input
beside its executable. For a fresh build, run these commands from the
repository root.

```sh
cmake -S . -B build
cmake --build build
```

Once the build is ready, run the first example from `build/example`.

```sh
cd build/example
./run-config run-config.json
```

If you use fpm, run this command from the repository root.

```sh
fpm run --example run-config -- example/run-config.json
```

See the installation guide for commands to run all three examples.
[Installation guide](../doc/sphinx/installation_guide.rst#configuration-examples)

## Try `run-config`

With the supplied input, `run-config` prints the settings it loaded.

```text
max_steps = 100
tolerance =  1.00000E-03
verbose = T
```

For the exercises below, edit `run-config.json` in `build/example` and
rerun `./run-config run-config.json` after each change. Rebuilding with
CMake refreshes this copy. With fpm, make a copy of the sample and pass
its path after `--`.

### JSON syntax error

Delete the colon after `"max_steps"`. The parser points to `100`,
where it expected a colon.

```text
JSON syntax error (line 2, byte column 15, byte 17)
  "max_steps" 100,
              ^ Expected ":" after the object key
```

### Configuration error

Restore the colon and change `100` to `0`. The file is now valid JSON.
The integer callback rejects the value as soon as it receives it and
supplies the reason for cancellation.

```text
Validation error (line 2, byte column 16, byte 18)
  "max_steps": 0,
               ^ max_steps must be positive
```

## Shared file reader

All three examples share a file reader. It fills each chunk one character
at a time and passes only successfully read bytes to the parser, including
the final short chunk. [Shared reader](config_example.f90)
