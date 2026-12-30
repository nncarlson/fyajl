fYAJL installation guide
========================

Prerequisites
-------------

Use a Fortran 2018 compiler. The CMake build requires CMake 3.21 or newer.

Tested compilers include GNU Fortran, NAG, Intel ifx, LLVM Flang, and LFortran.

Getting the source
------------------

Download a release tarball
~~~~~~~~~~~~~~~~~~~~~~~~~~

Download the prepared ``fyajl-<version>.tar.gz`` archive for the version you
want to build from the `fYAJL Releases page
<https://github.com/nncarlson/fyajl/releases>`_. For example, unpack the
2.1.1 archive as follows.

.. code-block:: sh

   tar -xzf fyajl-2.1.1.tar.gz
   cd fyajl-2.1.1

Clone the repository
~~~~~~~~~~~~~~~~~~~~

.. code-block:: sh

   git clone https://github.com/nncarlson/fyajl
   cd fyajl

The default branch contains the development sources. To build from a
release tag, check out that tag before configuring.

Build, test, and install with CMake
-----------------------------------

Set ``FC`` before the first configuration to select a Fortran compiler.
Replace ``/path/to/install`` with your installation prefix, then configure,
build, test, and install from the fYAJL source directory.

.. code-block:: sh

   cmake -S . -B build -DCMAKE_INSTALL_PREFIX=/path/to/install
   cmake --build build
   ctest --test-dir build --output-on-failure
   cmake --install build

Single-configuration generators default to a ``Release`` build. Set ``CMAKE_BUILD_TYPE=Debug`` for
a debug build or ``CMAKE_Fortran_FLAGS`` for additional compiler flags.
Standalone builds always include tests and examples. The library is shared
by default. Set ``BUILD_SHARED_LIBS=OFF`` for a static library.
Standalone static libraries use position-independent code by default.
Set ``CMAKE_POSITION_INDEPENDENT_CODE=OFF`` to disable it.

Using fYAJL in your CMake project
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

The installation includes the library, the Fortran module file, and the
CMake package configuration. Use a Fortran compiler compatible with the
installed :ref:`fyajl_parser_type <fyajl>` module file. In your application's
``CMakeLists.txt``, enable Fortran and link to the imported target.

.. code-block:: cmake

   cmake_minimum_required(VERSION 3.21)
   project(my_app LANGUAGES Fortran)

   find_package(fYAJL 2.0 CONFIG REQUIRED)
   add_executable(my_app my_app.f90)
   target_link_libraries(my_app PRIVATE fYAJL::fyajl)

From the application source directory, configure with the fYAJL
installation prefix and build.

.. code-block:: sh

   cmake -S . -B build -DCMAKE_PREFIX_PATH=/path/to/install
   cmake --build build

A version request such as ``find_package(fYAJL 1.0 CONFIG REQUIRED)``
accepts a compatible release in the 1.x series.

Embedding the source tree
~~~~~~~~~~~~~~~~~~~~~~~~~

If your project includes the fYAJL source tree, use the same library target
without a separate installation.

.. code-block:: cmake

   cmake_minimum_required(VERSION 3.21)
   project(my_app LANGUAGES Fortran)

   add_subdirectory(external/fyajl)
   add_executable(my_app my_app.f90)
   target_link_libraries(my_app PRIVATE fYAJL::fyajl)

The parent controls the build type and ``BUILD_SHARED_LIBS``. Embedded builds
omit examples and documentation. To install the library, module, license and
CMake package with your application, set ``FYAJL_ENABLE_INSTALL`` to ``ON``
before adding fYAJL. Installation is disabled by default for embedded builds.
Installable static libraries default to position-independent code unless the
parent sets ``CMAKE_POSITION_INDEPENDENT_CODE``.

To run the parser tests
alongside your own, call ``enable_testing()`` in the top-level project and
set ``FYAJL_BUILD_TESTING`` to ``ON`` before adding the subdirectory.

With Intel Fortran, use the same module procedure naming convention for the
library and its consumers. If you use ``-standard-semantics``, apply it to
both through the toolchain or call ``add_compile_options(-standard-semantics)``
before defining either target.

Fortran Package Manager
-----------------------

If you use fpm, build and test from the fYAJL source directory.

.. code-block:: sh

   fpm build
   fpm test

To use fYAJL in an fpm application, add one of the following entries to
your application's ``fpm.toml``. No separate installation is required.

For a local checkout, specify the path relative to the application's manifest.

.. code-block:: toml

   [dependencies]
   fyajl = { path = "external/fyajl" }

To fetch a specific release from GitHub, pin the Git tag instead.

.. code-block:: toml

   [dependencies]
   fyajl = { git = "https://github.com/nncarlson/fyajl.git", tag = "v2.1.1" }

When compiling a dependency, fpm 0.13.0 uses the application's compiler
flags and ignores the compiler flags in the dependency's manifest.
For LFortran, add the following settings to your application's ``fpm.toml``.

.. code-block:: toml

   [features]
   compiler.lfortran.flags = "--std=f23 --no-implicit-arg-casting"

   [profiles]
   default = ["compiler"]

If you already have a default profile, append ``"compiler"`` to its feature list.

.. _copy-the-source:

Copy the source into your project
---------------------------------

If you want to build the parser as part of your application, copy
``src/fyajl_parser_type.F90`` and ``LICENSE`` from the prepared release archive
into your project. Add ``fyajl_parser_type.F90`` to your application's Fortran
sources and import the ``fyajl_parser_type`` module where you use the parser.

The top-level ``CMakeLists.txt`` shows any compiler-specific options used
by the CMake build.

.. _configuration-examples:

Running the examples
--------------------

Each example reads a JSON file into a Fortran derived type. The callbacks
validate the application data as the parser delivers it.

* ``run-config`` reads scalar run settings and rejects values such as a
  nonpositive ``max_steps``.
* ``grid-config`` fills a two-element cell array and rejects a third dimension
  as soon as it arrives.
* ``probe-config`` reads a list of named probes and detects duplicate names
  while reading each probe.

The default CMake build includes all three examples and copies each
sample input beside its executable. From the source directory, go to
``build/example`` and run the examples there.

.. code-block:: sh

  cd build/example
  ./run-config run-config.json
  ./grid-config grid-config.json
  ./probe-config probe-config.json

If you use fpm, build and run each example with its input file::

  fpm run --example run-config -- example/run-config.json
  fpm run --example grid-config -- example/grid-config.json
  fpm run --example probe-config -- example/probe-config.json
