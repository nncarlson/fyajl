fYAJL
=====

fYAJL is a pure modern Fortran SAX-style JSON parser. As it reads JSON input,
it invokes application-defined callbacks for values and the start and end of
objects and arrays. These callbacks let your application populate its own data
structures and check application-specific requirements as parsing proceeds.

Input can be read from a Fortran stream unit, parsed from a character string,
or supplied incrementally in chunks. All three interfaces use the same
underlying parser and callback mechanism.

See the installation guide to build and install the library, and the user guide
to learn how to define callbacks and use the parser. Source code, releases, and
issue reporting are available on `GitHub <https://github.com/nncarlson/fyajl>`_.

.. toctree::
   :maxdepth: 1
   :caption: Contents:

   Installation Guide <installation_guide>
   User Guide <user_guide>
