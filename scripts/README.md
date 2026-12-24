# Preparing a release archive

Set the three-component release number (`major.minor.patch`) in [VERSION](../VERSION), then commit the release
files and tag that commit. For version 2.1.1, run these commands from the
repository root after committing.

```sh
git tag -a v2.1.1 -m "fYAJL 2.1.1"
scripts/make-release.sh dist
```

The script checks that `VERSION` matches the tag, stages the tagged files,
and stamps the release number into the staged `src/fyajl_parser_type.F90`. It
compiles the file on its own and verifies the version it reports before
creating `dist/fyajl-2.1.1.tar.gz`. Set `FC` to choose the compiler for
this check. The default is `gfortran`.

Publish the prepared tarball as the release asset. Users who want to
compile the parser with their application take `src/fyajl_parser_type.F90` and
`LICENSE` from that archive.

CMake, fpm, and Sphinx read `VERSION`. Sphinx appends `-dev` for
development checkouts. `fyajl_get_version()` returns `development` in
the checkout and the release number in the prepared archive.
