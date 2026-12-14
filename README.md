[![CI](https://github.com/nncarlson/fyajl/actions/workflows/ci.yml/badge.svg)](https://github.com/nncarlson/fyajl/actions/workflows/ci.yml)
[![Docs on Read the Docs](.github/docs-badge.svg)](https://fyajl.readthedocs.io/)
[![Latest release](https://img.shields.io/github/v/release/nncarlson/fyajl)](https://github.com/nncarlson/fyajl/releases/latest)

# fYAJL

fYAJL is a pure Fortran streaming JSON parser. It delivers SAX-style events
through type-bound callbacks, allowing applications to populate their own data
structures directly and enforce application-specific constraints during parsing,
without constructing an intermediate JSON tree.

fYAJL 2.0 introduces a new parser API in the `fyajl_parser_type` module. It
provides methods for parsing a complete string, reading from an open unformatted
stream unit, or accepting input incrementally in application-supplied buffers.
Both syntax errors and callback validation failures are reported with source
locations.

For applications that need the original `yajl_fort` parser interface,
[fYAJL 1.0](https://github.com/nncarlson/fyajl/tree/v1.0) remains available
as a drop-in source replacement for the parser in
[YAJL-Fort 1.4](https://github.com/nncarlson/yajl-fort), without the YAJL C
library dependency.

Supported features include UTF-8 validation and Unicode escapes. The parser
can stop at a document boundary and return control to the application with
the remaining input available. Optional syntax extensions include comments,
trailing commas, and leading decimal points. All nonstandard features are
disabled by default.

## Documentation

- [Installation Guide](https://fyajl.readthedocs.io/en/latest/installation_guide.html)
  covers getting the source, building and installing, and linking from a
  CMake project.
- [Tutorial](https://fyajl.readthedocs.io/en/latest/laser-toolpath-tutorial.html)
  walks through using parser callbacks to turn JSON laser toolpath commands
  into timed path segments. The standalone project is in `example/tutorial`.
- [User Guide](https://fyajl.readthedocs.io/en/latest/user_guide.html)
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
[Source-copy instructions](https://fyajl.readthedocs.io/en/stable/installation_guide.html#copy-the-source)

## Examples

Start with `run-config`, which reads scalar settings and shows how a callback
can reject valid JSON that violates a configuration rule. Then try
`grid-config` for fixed-size arrays and `probe-config` for repeated objects.
The [example walkthrough](example/README.md) includes sample inputs, run
commands, and an exercise showing both JSON syntax and configuration errors.

## License

fYAJL is distributed under the [MIT License](LICENSE).
