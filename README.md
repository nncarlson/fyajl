# fYAJL

fYAJL is a pure Fortran streaming JSON parser that implements the
[YAJL 2.1](https://github.com/lloyd/yajl) parsing features exposed by
[YAJL-Fort 1.4](https://github.com/nncarlson/yajl-fort). It delivers SAX-style
events through type-bound callbacks, allowing applications to populate their
own data structures directly and enforce application-specific constraints
during parsing, without constructing an intermediate JSON tree.

fYAJL 2.0 provides the `fyajl_parser_type` module. When upgrading from 1.x,
update your `use` statements, status declarations, and callback implementations.

fYAJL 1.0 is a drop-in source replacement for the `yajl_fort` parser interface
in YAJL-Fort 1.4, replacing its dependency on the YAJL C library with a pure
Fortran implementation. The original YAJL C library was last released in 2014
and is currently unmaintained. Applications that use the `fyajl_emitter` writer
or the separate `json` module can continue to use YAJL-Fort.

Supported features include incremental input, UTF-8 validation, and Unicode
escapes. For compatibility with YAJL 2.1, fYAJL supports options for comments,
trailing data, and multiple or partial documents. Additional extensions include
`!` comments, trailing commas, and leading decimal points. All nonstandard
features are disabled by default.

## Documentation

- [Installation guide](https://fyajl.readthedocs.io/en/stable/build.html)
  covers getting the source, building and installing, and linking from a
  CMake project.
- [Parser API](https://fyajl.readthedocs.io/en/stable/yajl_fort.html)
  describes the callbacks, parsing options, and error diagnostics.

## Installation

Use a Fortran 2018 compiler. Run the build commands from the fYAJL source
directory.

### CMake

Use CMake 3.20.2 or newer and replace `/path/to/install` with your
installation prefix.

```sh
cmake -S . -B build -DCMAKE_INSTALL_PREFIX=/path/to/install
cmake --build build
ctest --test-dir build --output-on-failure
cmake --install build
```

CMake projects can find the installed package with
`find_package(fYAJL CONFIG REQUIRED)` and link to `fYAJL::fyajl`.

### fpm

If you use the Fortran Package Manager, you can build, test, and install
with these commands.

```sh
fpm build
fpm test
fpm install --prefix /path/to/install
```

### Compile the source with your application

Copy `src/fyajl_parser_type.F90` and `LICENSE` from the prepared release archive
into your project and compile the Fortran file with your application.
[Source-copy instructions](https://fyajl.readthedocs.io/en/stable/build.html#copy-the-source)

## Examples

Start with `run-config`, which reads scalar settings and shows how a callback
can reject valid JSON that violates a configuration rule. Then try
`grid-config` for fixed-size arrays and `probe-config` for repeated objects.
The [example walkthrough](example/README.md) includes sample inputs, run
commands, and an exercise showing both JSON syntax and configuration errors.

## License

fYAJL is distributed under the [MIT License](LICENSE).
