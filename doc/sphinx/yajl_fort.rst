.. _yajl_fort:

============================
The fyajl_parser_type module
============================

The ``fyajl_parser_type`` module is an event-driven JSON parser written in
Fortran 2018. It reads from an open Fortran unit, a complete string, or
application-supplied chunks. Type-bound callbacks can populate application
data structures or reject input that violates application rules.

Synopsis
========
.. code-block:: fortran

   use fyajl_parser_type

Derived types
  ``fyajl_callbacks`` (abstract), ``fyajl_parser``
Module function
  ``fyajl_get_version``
Parameters
  * parser return:
    ``FYAJL_STATUS_OK``,
    ``FYAJL_STATUS_CLIENT_CANCELED``,
    ``FYAJL_STATUS_ERROR``,
    ``FYAJL_STATUS_DONE``,
    ``FYAJL_STATUS_NO_DOCUMENT``
  * option:
    ``FYAJL_ALLOW_COMMENTS``,
    ``FYAJL_DONT_VALIDATE_STRINGS``,
    ``FYAJL_ALLOW_BANG_COMMENTS``,
    ``FYAJL_STOP_AFTER_DOCUMENT``,
    ``FYAJL_ALLOW_TRAILING_COMMAS``,
    ``FYAJL_ALLOW_LEADING_DECIMAL_POINT``

Parser callbacks
================
JSON overview
-------------
The JSON data language is quite simple.  It is built on two basic data
structures.  An *array* is an ordered list of comma-separated *values*
enclosed in brackets (``[`` and ``]``).  An *object* is an unordered list of
comma-separated *name* ``:`` *value* pairs enclosed in braces (``{`` and ``}``).
A *name* is a string enclosed in double quotes, and a *value* is one of
the following: a string in double quotes, a number (integer or real), a
boolean literal (``true`` or ``false``), the literal ``null``, or an *object*
or *array*. Note how the data structures can be nested. Whitespace is
insignificant except in strings. At the outermost level, what is considered
valid JSON text varies between the several standard documents, and it comes
down to a matter of agreement between the producer and consumer of the data.
Originally it was required to be an *object* or *array*, but more recently
any JSON *value* is considered valid. The parser accepts any top-level value.
See this `blog post <https://www.mattlunn.me.uk/blog/2014/01/what-is-the-minimum-valid-json/>`_
for a discussion of the issue, and http://www.json.org for a detailed
description of the JSON syntax.

The callbacks derived type
--------------------------
Extend the abstract type ``fyajl_callbacks`` to define the callbacks.
Its type-bound procedures receive the same object, which can store
application-defined context between events.

.. code-block:: fortran

   type, abstract :: fyajl_callbacks
   contains
     procedure(cb_no_args), deferred :: start_map
     procedure(cb_no_args), deferred :: end_map
     procedure(cb_string),  deferred :: map_key
     procedure(cb_no_args), deferred :: null_value
     procedure(cb_logical), deferred :: logical_value
     procedure(cb_integer), deferred :: integer_value
     procedure(cb_double),  deferred :: double_value
     procedure(cb_string),  deferred :: string_value
     procedure(cb_no_args), deferred :: start_array
     procedure(cb_no_args), deferred :: end_array
   end type fyajl_callbacks

Application code extends this type, adding the desired context data
components and implementing the deferred callback subroutines. Each
subroutine takes a final ``message`` argument. Import ``int64`` and
``real64`` from ``iso_fortran_env`` for the numeric callbacks.

.. code-block:: fortran

   subroutine cb_no_args(this, message)
     class(fyajl_callbacks) :: this
     character(:), allocatable, intent(out) :: message
   end subroutine

   subroutine cb_integer(this, value, message)
     class(fyajl_callbacks) :: this
     integer(int64), intent(in) :: value
     character(:), allocatable, intent(out) :: message
   end subroutine

   subroutine cb_double(this, value, message)
     class(fyajl_callbacks) :: this
     real(real64), intent(in) :: value
     character(:), allocatable, intent(out) :: message
   end subroutine

   subroutine cb_logical(this, value, message)
     class(fyajl_callbacks) :: this
     logical, intent(in) :: value
     character(:), allocatable, intent(out) :: message
   end subroutine

   subroutine cb_string(this, value, message)
     class(fyajl_callbacks) :: this
     character(*), intent(in) :: value
     character(:), allocatable, intent(out) :: message
   end subroutine

Leave ``message`` unallocated to continue parsing. To reject a token,
assign a short explanation such as ``message = 'max_steps must be positive'``.
An allocated message stops parsing immediately with
``FYAJL_STATUS_CLIENT_CANCELED``. A blank message uses the generic explanation
``Client canceled parsing.``. The parser replaces ASCII control characters
in the message with spaces so the explanation stays on one line.

To migrate from fYAJL 1.x, change ``use yajl_fort`` to
``use fyajl_parser_type``. Replace each integer-returning callback with a
subroutine and replace the terminate return value with a message assignment.
Already delivered events remain in effect.

:``start_map``:
    called when a ``{`` is parsed, marking the start of an *object*
:``end_map``:
    called when a ``}`` is parsed, marking the end of an *object*.
:``start_array``:
    called when a ``[`` is parsed, marking the start of an *array*.
:``end_array``:
    called when a ``]`` is parsed, marking the end of an *array*.
:``map_key``:
    called when the *name* of a *name* ``:`` *value* pair is parsed,
    and the parsed name string is passed to the function.
:``integer_value``:
    called when an integer *value* is parsed, and the value is passed
    to the function.
:``double_value``:
    called when a real *value* is parsed, and the value is passed to
    the function.
:``string_value``:
    called when a string *value* is parsed, and the value is passed
    to the function.
:``logical_value``:
    called when the *value* token ``true`` or ``false`` is parsed, and
    the corresponding Fortran logical value is passed to the function.
:``null_value``:
    called when the *value* token ``null`` is parsed.

Object members are reported in encounter order, including duplicate keys.
Strings and keys are delivered with their exact decoded lengths, including
trailing spaces. Copy a string argument during the callback if the application
needs it afterward.

Parsing
=======

Extend ``fyajl_callbacks``, implement its deferred bindings, then create
a callback object and initialize the parser with it.

The application owns the callback object. Declare it with ``target`` and
keep it alive while the parser uses it. The parser's allocatable storage is
released automatically. Calls on a single parser must not overlap or be
made recursively from its callbacks.

An input session starts with ``init``. The first input call selects unit,
whole-string, or chunk input. Use ``init`` again before switching input
methods or units. Intrinsic assignment copies parsing state and retains a
reference to the same callback object. A copy of a unit parser also refers
to the same external unit and its connection position.

Parsing a string
----------------

Pass the complete document as a scalar default-character string.

.. code-block:: fortran

   call parser%init(callbacks)
   call parser%parse(text, stat)

The character overload of ``parse`` calls ``parse_string(text, stat)`` and
signals EOF internally. It returns ``FYAJL_STATUS_OK`` after exactly one
complete value, with optional whitespace and valid enabled comments.
Call ``init`` before parsing another string. Whole-string input requires
``FYAJL_STOP_AFTER_DOCUMENT`` to be disabled.

Parsing a unit
--------------

Open the unit with ``access='stream'``, ``form='unformatted'``, and an
action that permits reading. The application owns the connection.

.. code-block:: fortran

   open(newunit=unit, file=filename, status='old', action='read', &
        access='stream', form='unformatted')
   call parser%init(callbacks)
   call parser%parse(unit, stat)
   close(unit)

The integer overload of ``parse`` calls ``parse_unit(unit, stat)``. In
single-document mode it returns ``FYAJL_STATUS_OK`` after one complete
value followed only by whitespace and valid enabled comments through EOF.
The parser supplies its own input buffer and signals EOF internally.

With ``FYAJL_STOP_AFTER_DOCUMENT`` enabled, each call to ``parse_unit``
returns ``FYAJL_STATUS_DONE`` at a document boundary. Call it again with
the same unit for the next document. The parser retains the unconsumed
suffix of its input buffer and keeps source locations relative to the
start of the session. EOF before another value starts returns
``FYAJL_STATUS_NO_DOCUMENT``. A malformed comment or incomplete value
returns ``FYAJL_STATUS_ERROR``.
The unit's read position can be ahead of the document boundary because
``parse_unit`` fills a chunk before parsing it. On a pipe, filling the
chunk may wait for more input or EOF.

In stop mode, ``next_document(unit, stat)`` can be called before the first
document or after ``FYAJL_STATUS_DONE``. It skips whitespace and enabled
comments without invoking callbacks, using the buffered suffix first.
It returns ``FYAJL_STATUS_OK`` with the first prospective input byte
buffered, ``FYAJL_STATUS_NO_DOCUMENT`` at EOF, or ``FYAJL_STATUS_ERROR``
on failure. After ``FYAJL_STATUS_OK``, the
caller can prepare callback storage and call ``parse_unit`` to parse the
value. The parser reads forward without seeking, so the caller must keep
the same unit connection and let the parser manage its input position for
the duration of the session.

Supplying chunks
----------------

.. code-block:: fortran

   type(my_callbacks), target :: callbacks
   type(fyajl_parser) :: parser
   integer :: stat

   call parser%init(callbacks)
   call parser%parse_buffer(buffer, stat)
   ! Check stat after each chunk.
   call parser%complete_parse(stat)

``buffer`` may be a scalar default-character string or a rank-one array of
length-one default characters. Chunks may end at any byte, and callers may
reuse the buffer after each call. An empty buffer has no effect on an
initialized, active parser beyond selecting chunk input for the session.
Change existing calls from ``parse(buffer, stat)`` to
``parse_buffer(buffer, stat)`` when migrating to this interface.

Call ``complete_parse`` to signal end of input. Completion can deliver a
final bare number or literal. With ``FYAJL_STOP_AFTER_DOCUMENT`` disabled,
successful completion requires exactly one complete value. JSON whitespace
and valid enabled comments may follow it. The parser checks for trailing
input in the same chunk and in later chunks. Repeated completion returns
the same terminal status. Call ``init`` before starting
another document after completion, error, or cancellation.

``parser%bytes_consumed()`` gives the number of bytes accepted by the scanner
in the latest ``parse_buffer`` call. It includes recognized bytes that led to grammar
errors or cancellation, such as a closing quote. A rejected lexical byte or
an unconsumed delimiter is excluded. Completion leaves the latest count in
place. The count is zero for unit and whole-string input.

Error handling
--------------

The parsing methods return a default integer status. Use the named
constants in comparisons or ``select case``. When migrating from
fYAJL 1.x, replace ``type(fyajl_status)`` declarations with ``integer``.

``FYAJL_STATUS_OK`` (``0``)
  The call succeeded.
``FYAJL_STATUS_CLIENT_CANCELED`` (``1``)
  A callback supplied an allocated message and stopped parsing.
``FYAJL_STATUS_ERROR`` (``2``)
  The parser encountered an error.
``FYAJL_STATUS_DONE`` (``3``)
  The parser accepted a complete document with ``FYAJL_STOP_AFTER_DOCUMENT``
  enabled.
``FYAJL_STATUS_NO_DOCUMENT`` (``4``)
  The parser reached EOF before a document began with
  ``FYAJL_STOP_AFTER_DOCUMENT`` enabled.

Use ``parser%get_error()`` to get a diagnostic string for the application
to print. The first line identifies a
``JSON syntax error``, ``Validation error`` from a callback, or ``Parser error``
such as a numeric conversion or resource failure.

When the error has a source location, the first line also gives the
one-based line, byte column, and absolute byte. The next line shows a
bounded excerpt, followed by a caret and a short explanation. An ellipsis
marks omitted context. EOF errors mark the insertion position. Tabs,
control bytes, and malformed UTF-8 bytes in the excerpt are shown as
escapes. Clipping preserves complete UTF-8 characters. The caret counts
each UTF-8 character as one column, with zero additional width for
combining accents U+0300 through U+036F. This aligns ordinary Western
text in a monospace display. Scripts and symbols with other display
widths may render differently. API usage errors give the category and
explanation on a single line.

Pass ``verbose=.false.`` for just the explanation. When migrating from
fYAJL 1.x, replace ``fyajl_get_error(parser)`` with ``parser%get_error()``.
The parser retains the source context, so the method takes only the
optional ``verbose`` argument. A read failure reports ``FYAJL_STATUS_ERROR``
with the runtime's ``IOSTAT`` and ``IOMSG`` in the explanation, without a
source location.

Parsing options
---------------

Pass the complete options mask as the optional default integer ``options``
argument to ``init``. Combine flags with ``ior`` or ``iany``.

.. code-block:: fortran

   integer :: flags

   flags = ior(FYAJL_STOP_AFTER_DOCUMENT, FYAJL_ALLOW_COMMENTS)
   call parser%init(callbacks, options=flags)

Omit ``options`` or pass zero for strict JSON with UTF-8 validation.
Every call to ``init`` sets a new configuration. If the mask contains
unsupported bits, ``init`` records a parser error. Use ``get_error()``
to read the diagnostic. The next parsing or completion call
returns ``FYAJL_STATUS_ERROR``.

``FYAJL_ALLOW_COMMENTS``
  Permit ``//`` line comments and non-nested ``/* ... */`` block comments.
``FYAJL_DONT_VALIDATE_STRINGS``
  Pass literal non-ASCII bytes through in strings and object keys without
  checking their UTF-8 encoding. Escape syntax, surrogate pairing, and the
  rules for unescaped control bytes still apply.
``FYAJL_ALLOW_BANG_COMMENTS``
  Permit ``!`` line comments.
``FYAJL_STOP_AFTER_DOCUMENT``
  Return ``FYAJL_STATUS_DONE`` at the end of the document, including when
  it ends at the end of a chunk. For chunk input, ``bytes_consumed()``
  gives the number of bytes accepted from that chunk and identifies the
  start of the remaining input.

  A top-level number may need the next byte to establish its boundary.
  That byte remains unconsumed, so ``parse_buffer`` can return
  ``FYAJL_STATUS_DONE`` with zero bytes consumed from the latest chunk.
  If the caller's chunk input
  reaches EOF before ``FYAJL_STATUS_DONE``, call ``complete_parse()``. It
  reports ``FYAJL_STATUS_DONE`` for a complete document or
  ``FYAJL_STATUS_NO_DOCUMENT`` if the input was empty or contained only
  whitespace and valid enabled comments. Incomplete documents and
  malformed comments return ``FYAJL_STATUS_ERROR``.

  For another document from chunk input, save the consumed-byte count,
  initialize the parser with the appropriate callbacks and options, and
  pass the unconsumed suffix to ``parse_buffer``. With unit input, call
  ``parse_unit`` again on the same unit.
``FYAJL_ALLOW_TRAILING_COMMAS``
  Permit one final comma in a nonempty array or object, such as ``[1,]``.
``FYAJL_ALLOW_LEADING_DECIMAL_POINT``
  Permit a decimal point without a preceding digit, as in ``.5``, ``-.5``,
  and ``.5e-3``.

When enabled, comments can appear wherever whitespace is allowed. With
``FYAJL_STOP_AFTER_DOCUMENT`` enabled, comments after the document remain
unconsumed. A line comment ends at LF, CRLF, CR, or EOF. CRLF counts as one
line ending.

Encoding, numbers, and limits
-----------------------------

The parser assumes eight-bit default character storage that preserves input
bytes. Syntax is recognized using ASCII. String and object-key callbacks
receive UTF-8 bytes. The parser decodes JSON escapes including ``\uXXXX``,
combines UTF-16 surrogate pairs, and preserves an embedded zero byte from
``\u0000``. It rejects unpaired surrogates and unescaped control bytes.
Literal UTF-8 is validated by default. The parser measures string lengths
and source positions in bytes.

Numbers with a decimal point or exponent use the real callback. Other
numbers use the integer callback. After syntax validation, the parser uses
Fortran formatted input for conversion and rejects integer overflow and
failed or non-finite real conversions. A finite subnormal or zero result from
underflow is accepted when the compiler's conversion succeeds.

The parser permits up to 4096 nested containers and 64 MiB per decoded
string, decoded key, or number token. Storage grows with the deepest
nesting and largest buffered token. Diagnostic source context is bounded.

Examples
========

Configuration readers
---------------------

In the :ref:`examples <configuration-examples>`, callbacks populate
Fortran variables and reject invalid settings as they arrive.
Start with ``example/run-config.f90``. Its ``map_key`` callback selects a
setting, and the typed value callbacks validate and store it.

All three examples share ``read_config`` in ``example/config_example.f90``.
It opens the file for unformatted stream input and passes the unit to
``parser%parse``.

.. note::

   When a ``READ`` returns ``IOSTAT_END``, every item in that statement's
   input list becomes undefined. A single ``READ`` of an array therefore
   leaves the whole array undefined at EOF, even if some bytes were
   transferred. See the `Fortran 2018 draft, section 12.11.3
   <https://j3-fortran.org/doc/year/18/18-007r1.pdf#page=270>`_.

   The unit reader uses one character per read and passes only bytes from
   successful reads to the parser, including those in the final short chunk.

.. literalinclude:: ../../example/config_example.f90
   :language: fortran
   :start-at: subroutine read_config
   :end-at: end subroutine read_config
   :dedent: 2

Petaca
------

The ``parameter_list_type`` module from the `Petaca library
<https://github.com/nncarlson/petaca>`_ defines a hierarchical data structure
that is very similar to JSON, but that is much better suited to Fortran use.
A subset of JSON maps naturally to this data structure, and the
`parameter_list_json
<https://github.com/nncarlson/petaca/blob/master/src/parameter_list_json.F90>`_
module provides procedures built on ``fyajl_parser_type`` for populating this
structure with JSON data read from a file or string. This illustrates a
major advantage of the customized callback approach, in that the callbacks
implement the grammar of this JSON subset so that syntax errors are
detected promptly during parsing.
