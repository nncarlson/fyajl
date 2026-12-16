.. _fyajl:

================
fYAJL User Guide
================

Overview
--------

The ``fyajl_parser_type`` module provides the ``fyajl_parser`` type and the
abstract ``fyajl_callbacks`` type. The parser recognizes JSON and calls
application procedures for values, object member names, and container
boundaries.
Callbacks can build application data structures directly and reject values
that violate application requirements. The parser does not build a JSON tree.

A *document* is one complete top-level JSON value, including a scalar such
as ``42`` or ``null``.

.. code-block:: fortran

   use fyajl_parser_type

   type(my_callbacks), target :: callbacks
   type(fyajl_parser) :: parser

Here ``my_callbacks`` is an application-defined extension of
``fyajl_callbacks``. See the :doc:`installation guide <installation_guide>` for
building and linking fYAJL.

Choosing an input method
~~~~~~~~~~~~~~~~~~~~~~~~

.. list-table::
   :header-rows: 1
   :widths: 37 32 31

   * - Input and purpose
     - Interface
     - Guide section
   * - One document in a character string
     - ``parse_string``
     - :ref:`fyajl-single-document`
   * - One document in an ordinary file
     - ``parse_unit``
     - :ref:`fyajl-single-document`
   * - Successive documents in an ordinary file
     - Repeated ``parse_unit`` calls in stop mode
     - :ref:`fyajl-successive-documents`
   * - Application-managed input chunks
     - ``parse_buffer`` and ``complete_parse``
     - :ref:`fyajl-chunked-input`

String and unit methods handle end of input internally. Use chunked input
when the application needs to obtain the bytes itself or control when to
request more input.

.. _fyajl-callbacks:

Defining callbacks
------------------

JSON values are objects, arrays, strings, numbers, the boolean literals
``true`` and ``false``, or ``null``. An *object* contains comma-separated
name–value pairs enclosed in braces (``{`` and ``}``). Each name is a
double-quoted string followed by a colon and its value. An *array* contains
comma-separated values enclosed in brackets (``[`` and ``]``). Objects
and arrays can contain other objects and arrays, allowing nested structures.
A JSON document consists of one value, which may be an object or array, or
a scalar such as a string or number. The parser reports this structure
through callbacks for container boundaries, object member names, and scalar
values, as described below.

See `RFC 8259 <https://www.rfc-editor.org/rfc/rfc8259>`_ for the
complete JSON syntax and interoperability guidance.

The callback type
~~~~~~~~~~~~~~~~~

The application supplies a callback object. Its methods handle parser events,
and its components hold the state needed to interpret them. A configuration
reader, for example, can remember the current setting name and use it to choose
where to store the next value.

Extend ``fyajl_callbacks`` and implement every deferred binding. A binding
can return without taking action for an event the application can ignore.
For an event the application forbids, use :ref:`callback rejection
<fyajl-callback-rejection>`. Declare the callback object with ``target`` and
keep it alive and definable while any parser uses it.

.. literalinclude:: ../../src/fyajl_parser_type.F90
   :language: fortran
   :start-at: type, abstract, public :: fyajl_callbacks
   :end-at: end type fyajl_callbacks
   :dedent: 2

Callback events
~~~~~~~~~~~~~~~

.. list-table::
   :header-rows: 1
   :widths: 23 45 32

   * - Binding
     - Event
     - Value argument
   * - ``start_object``
     - Start of an object
     - None
   * - ``end_object``
     - End of an object
     - None
   * - ``member_name``
     - Object member name
     - Default-character string
   * - ``start_array``
     - Start of an array
     - None
   * - ``end_array``
     - End of an array
     - None
   * - ``null_value``
     - ``null``
     - None
   * - ``logical_value``
     - ``true`` or ``false``
     - Default ``logical``
   * - ``integer_value``
     - Number with integer syntax
     - ``integer(int64)``
   * - ``real_value``
     - Number containing a decimal point or exponent
     - ``real(real64)``
   * - ``string_value``
     - String value
     - Default-character string

The parser invokes each callback as soon as it recognizes the corresponding
event, so callbacks run in input order. A container start precedes its
contents, and its end follows them. For each object member, the name callback
runs before the callbacks for its value. The parser reports duplicate names
individually, leaving their interpretation to the application.

For ``{"items":[true,null]}``, the callbacks run in this order.

.. code-block:: text

   start_object
   member_name('items')
   start_array
   logical_value(.true.)
   null_value
   end_array
   end_object

Callback interfaces
~~~~~~~~~~~~~~~~~~~

The following abstract interfaces group bindings with the same signature.
In each override, declare the passed-object dummy as
``class(my_callbacks), intent(inout) :: this``, using the application's
extension type. Import ``int64`` and ``real64`` from the intrinsic
``iso_fortran_env`` module for numeric callbacks.

.. literalinclude:: ../../src/fyajl_parser_type.F90
   :language: fortran
   :start-at: abstract interface
   :end-at: end interface
   :dedent: 2

.. _fyajl-callback-rejection:

Accepting or rejecting input
~~~~~~~~~~~~~~~~~~~~~~~~~~~~

Leave ``message`` unallocated to continue. To reject the input, allocate
``message``, usually by assigning a short explanation. The parsing call returns
``FYAJL_STATUS_CLIENT_CANCELED`` immediately. The default
:ref:`get_error() <fyajl-get-error>` result includes the explanation and available
source location.

The parser replaces ASCII control characters, including DEL, with spaces.
An empty or all-blank message uses ``Client canceled parsing``. See
:ref:`fyajl-errors` for the state of the application after a failure.

This ``integer_value`` callback rejects nonpositive integer values.

.. code-block:: fortran

   subroutine integer_value(this, value, message)
     use, intrinsic :: iso_fortran_env, only: int64
     class(my_callbacks), intent(inout) :: this
     integer(int64), intent(in) :: value
     character(:), allocatable, intent(out) :: message

     if (value < 1_int64) message = 'Expected a positive integer.'
   end subroutine integer_value

Value arguments
~~~~~~~~~~~~~~~

String values and object member names have their exact decoded lengths, including
trailing spaces. Copy any value you need after the callback returns into
application storage. See :ref:`fyajl-representation` for encoding, numeric
conversion, and size limits.

.. _fyajl-parser:

Initializing and using a parser
-------------------------------

.. _fyajl-init:

Initialization
~~~~~~~~~~~~~~

.. method-doc::

   call parser%init(callbacks)
   call parser%init(callbacks, options, stat)

   Initialize a new ``fyajl_parser`` or reset an existing one. Initialization
   discards the parser's previous parsing state, buffered input, and diagnostic.
   The passed-object argument has ``intent(out)``.

   * ``callbacks`` is a scalar polymorphic ``class(fyajl_callbacks)``
     argument with ``intent(in)`` and ``target``. Supply an object of a concrete
     :ref:`extension <fyajl-callbacks>`. The parser retains a reference to it.
   * In the second form, ``options`` is a scalar default ``integer`` mask
     with ``intent(in)``. Pass zero to select the defaults.
   * In the second form, ``stat`` returns ``FYAJL_STATUS_OK`` on success
     or ``FYAJL_STATUS_ERROR`` if the mask contains unsupported bits.

   Successful initialization starts a fresh input session. The first form
   selects the defaults described under :ref:`fyajl-options`.
   For the second form, check ``stat`` before parsing. On failure, retrieve
   the diagnostic with :ref:`get_error <fyajl-get-error>` and call ``init``
   again with valid options before supplying input.

Input sessions
~~~~~~~~~~~~~~

An *input session* is the use of a parser between calls to ``init``. The first
input call selects whole-string, unit, or chunked input. Call ``init`` again to
change input methods or units, or before parsing another whole string.
Successive documents on a unit use the same session. For successive documents
from application chunks, follow the :ref:`chunked workflow <fyajl-chunked-successive>`.

The callback object retains its application data when you call ``init``.
If a new document needs fresh application data, reset it separately or
supply a fresh callback object when you initialize the parser.

Calls on a single parser must not overlap or recurse through its callbacks.
Parsing and completion methods take the parser with ``intent(inout)``.
The query functions
:ref:`get_error <fyajl-get-error>` and :ref:`bytes_consumed <fyajl-bytes-consumed>`
take it with ``intent(in)``.

Ownership and copying
~~~~~~~~~~~~~~~~~~~~~

The application owns the callback object and any open unit. Fortran releases
the parser's allocatable storage automatically.

Copying a parser by intrinsic assignment is not supported. Assignment shares
the callback object and any unit connection with the original, and the library
does not guarantee that the copy can be used correctly.
To start an independent parse, initialize a separate parser with its own
callbacks and input.

.. _fyajl-statuses:

Return statuses
~~~~~~~~~~~~~~~

Methods with a ``stat`` argument return a scalar default ``integer`` through
that ``intent(out)`` argument. The following named constants give the
possible status values.

.. _fyajl-status-ok:

``FYAJL_STATUS_OK`` (0)
   The call succeeded. The method determines whether a document is complete.

.. _fyajl-status-client-canceled:

``FYAJL_STATUS_CLIENT_CANCELED`` (1)
   A callback rejected the input by allocating its ``message`` argument.

.. _fyajl-status-error:

``FYAJL_STATUS_ERROR`` (2)
   A syntax, I/O, or parser error stopped the operation.

.. _fyajl-status-done:

``FYAJL_STATUS_DONE`` (3)
   The parser completed one document with ``FYAJL_STOP_AFTER_DOCUMENT`` enabled.

.. _fyajl-status-no-document:

``FYAJL_STATUS_NO_DOCUMENT`` (4)
   In stop mode, end of input arrived before another document began.

.. _fyajl-options:

Parsing options
---------------

Specifying options
~~~~~~~~~~~~~~~~~~

Pass the complete mask to :ref:`init <fyajl-init>`. The default mask of zero
selects strict JSON syntax and UTF-8 validation. Combine flags with ``ior`` or
``iany``.

.. code-block:: fortran

   integer :: flags, stat

   flags = ior(FYAJL_ALLOW_COMMENTS, FYAJL_ALLOW_TRAILING_COMMAS)
   call parser%init(callbacks, options=flags, stat=stat)
   if (stat /= FYAJL_STATUS_OK) then
     print '(a)', parser%get_error()
     error stop
   end if

.. _fyajl-syntax-extensions:

Syntax extensions
~~~~~~~~~~~~~~~~~

.. _fyajl-allow-comments:

``FYAJL_ALLOW_COMMENTS``
   Permit ``//`` line comments and non-nested ``/* ... */`` block comments.

.. _fyajl-allow-bang-comments:

``FYAJL_ALLOW_BANG_COMMENTS``
   Permit ``!`` line comments.

.. _fyajl-allow-trailing-commas:

``FYAJL_ALLOW_TRAILING_COMMAS``
   Permit one final comma in a nonempty array or object, as in ``[1,]``
   or ``{"x":1,}``.

.. _fyajl-allow-leading-decimal-point:

``FYAJL_ALLOW_LEADING_DECIMAL_POINT``
   Permit a decimal point without a preceding digit, as in ``.5``, ``-.5``,
   and ``.5e-3``.

Enabled comments can appear wherever whitespace is allowed. A line comment
ends at LF, CRLF, CR, or end of input. CRLF counts as one line ending.

.. _fyajl-string-validation:

String validation
~~~~~~~~~~~~~~~~~

``FYAJL_DONT_VALIDATE_STRINGS``
   Pass literal non-ASCII bytes in string values and member names through
   without checking their UTF-8 encoding. The rules for escape syntax,
   surrogate pairs, and unescaped control bytes still apply.

.. _fyajl-stop-option:

Document boundaries
~~~~~~~~~~~~~~~~~~~

``FYAJL_STOP_AFTER_DOCUMENT``
   Return ``FYAJL_STATUS_DONE`` at the end of one top-level value and leave
   subsequent input for another parse. This option applies to
   :ref:`unit input <fyajl-successive-documents>` and
   :ref:`chunked input <fyajl-chunked-successive>`. Whole-string parsing
   requires it to be disabled.

Real conversion
~~~~~~~~~~~~~~~

``FYAJL_USE_STRTOD``
   Use the C runtime's ``strtod`` for real numbers. The default is Fortran
   internal ``READ``. This option requires ``c_double == real64``. The caller
   must keep the C numeric locale active while parsing. ``strtod`` can change
   C ``errno``, including when the parser accepts a finite underflowed value.
   Use the parser's status to determine whether parsing succeeded.

.. _fyajl-single-document:

Parsing a single document
-------------------------

A single-document parse reads one complete value through the end of the
input. Whitespace and valid, enabled comments may surround the value.
Empty input, incomplete values, and additional non-comment input after the
value are errors.

.. _fyajl-parse-string:

Parsing a string
~~~~~~~~~~~~~~~~

.. method-doc::

   call parser%parse_string(text, stat)

   Parse one JSON document from ``text`` and signal end of input internally.

   * ``text`` is a scalar default-character string with ``intent(in)``.
   * ``stat`` is ``FYAJL_STATUS_OK`` on success through end of input,
     ``FYAJL_STATUS_CLIENT_CANCELED`` if a callback rejects input, or
     ``FYAJL_STATUS_ERROR`` on failure.

   Call ``init`` with ``FYAJL_STOP_AFTER_DOCUMENT`` disabled. The method rejects
   that option before invoking callbacks. Call ``init`` again before parsing
   a new string.

.. _fyajl-parse-unit:

Parsing a unit
~~~~~~~~~~~~~~

.. method-doc::

   call parser%parse_unit(unit, stat)

   * ``unit`` is a scalar default ``integer`` with ``intent(in)``. It identifies
     an open unit connected to an ordinary file, including a scratch file,
     with ``access='stream'``, ``form='unformatted'``, and ``action='read'``
     or ``action='readwrite'``. The file's contents and size must remain
     unchanged throughout the parsing session. The unit remains open.
   * With stop mode disabled, ``stat`` is ``FYAJL_STATUS_OK`` on success through
     end of input, ``FYAJL_STATUS_CLIENT_CANCELED`` on callback rejection, or
     ``FYAJL_STATUS_ERROR`` for syntax, unit, read, or other parser errors.

   Parsing begins at the unit's current position, which must be
   determinate. [#unit-position]_ In single-document mode, a successful parse
   reads through the end of the file. In stop mode, parsing stops at the
   document boundary and retains any input already read past it.
   See :ref:`fyajl-successive-documents` for the return statuses and unit
   positioning behavior.

   Call ``init`` before the first parse and before starting another
   single-document parse. For input from pipes, terminals, devices, or
   generated pseudo-files, supply chunks through
   :ref:`parse_buffer <fyajl-parse-buffer>`.

.. [#unit-position] An I/O error on the unit can leave its position
   indeterminate.

The following sequence uses the parser and callback object declared in the
overview.

.. code-block:: fortran

   integer :: unit, stat

   open(newunit=unit, file='config.json', status='old', action='read', &
        access='stream', form='unformatted')
   call parser%init(callbacks)
   call parser%parse_unit(unit, stat)
   close(unit)

   if (stat /= FYAJL_STATUS_OK) then
     print '(a)', parser%get_error()
     error stop
   end if

.. _fyajl-successive-documents:

Parsing successive documents
----------------------------

A unit may contain a sequence of JSON documents. In stop mode,
each call to ``parse_unit`` parses one document and returns, allowing the
application to process the result before parsing the next document.
The parser retains any input it has already read beyond the boundary.

Continuing on the same unit
~~~~~~~~~~~~~~~~~~~~~~~~~~~

Set ``FYAJL_STOP_AFTER_DOCUMENT`` in ``init`` and use
:ref:`parse_unit <fyajl-parse-unit>` repeatedly on the same open connection.
On ``FYAJL_STATUS_DONE``, process the completed result and prepare the
callback object for the next document. The parser measures source positions
from the start of the session.

Separate successive numbers with whitespace. For example, ``1 2`` contains
two documents, and ``12`` contains one number.

Clean EOF before another value starts returns ``FYAJL_STATUS_NO_DOCUMENT``.
Remaining whitespace and valid, enabled comments can precede that EOF.
Further calls on the same unit return the same status.
An incomplete value, malformed comment, or read failure returns
``FYAJL_STATUS_ERROR``. Callback rejection returns
``FYAJL_STATUS_CLIENT_CANCELED``.

In this loop, the application supplies ``prepare_result`` to reset or select
callback storage and ``use_result`` to process a complete result. The unit is
already open for unformatted stream input.

.. code-block:: fortran

   call parser%init(callbacks, FYAJL_STOP_AFTER_DOCUMENT, stat)
   if (stat /= FYAJL_STATUS_OK) then
     print '(a)', parser%get_error()
     error stop
   end if
   do
     call prepare_result(callbacks)
     call parser%parse_unit(unit, stat)
     select case (stat)
     case (FYAJL_STATUS_DONE)
       call use_result(callbacks)
     case (FYAJL_STATUS_NO_DOCUMENT)
       exit
     case default
       print '(a)', parser%get_error()
       exit
     end select
   end do

.. _fyajl-next-document:

Looking ahead
~~~~~~~~~~~~~

The loop above prepares callback storage before it knows whether more input
is available. If preparing that storage is expensive or has other effects,
call ``next_document`` first.

.. method-doc::

   call parser%next_document(unit, stat)

   Look for the beginning of another document. Initialize in stop mode, then
   call before the first document or after ``FYAJL_STATUS_DONE``. The method
   skips whitespace and enabled comments without invoking callbacks.

   * ``unit`` is a scalar default ``integer`` with ``intent(in)``. It follows the
     same connection requirements as :ref:`parse_unit <fyajl-parse-unit>`.
   * ``stat`` is ``FYAJL_STATUS_OK`` if input is available after skipping
     whitespace and enabled comments, ``FYAJL_STATUS_NO_DOCUMENT`` at clean
     EOF, or ``FYAJL_STATUS_ERROR`` for a malformed comment, read failure, or
     other parser error.

   On ``FYAJL_STATUS_OK``, call ``parse_unit`` to validate and parse the
   next value.

.. code-block:: fortran

   call parser%next_document(unit, stat)
   if (stat == FYAJL_STATUS_OK) then
     call prepare_result(callbacks)
     call parser%parse_unit(unit, stat)
   end if

Handle ``stat`` as in the preceding loop.

Unit position and buffering
~~~~~~~~~~~~~~~~~~~~~~~~~~~

The parser reads ahead to fill its buffer, so the external unit can be
positioned beyond the last completed document. Keep the same connection open
and leave the input position under the parser's control for the session.

.. _fyajl-errors:

Errors and diagnostics
----------------------

.. _fyajl-get-error:

Retrieving a diagnostic
~~~~~~~~~~~~~~~~~~~~~~~

.. method-doc::

   message = parser%get_error([verbose])

   Return the current diagnostic as a default-character string with no
   blank padding. Call this function after ``FYAJL_STATUS_ERROR`` or
   ``FYAJL_STATUS_CLIENT_CANCELED`` to retrieve the explanation. With no
   recorded diagnostic, return an empty string.

   * ``verbose`` is an optional scalar default ``logical`` with ``intent(in)``.
     The default is ``.true.``, which includes the category and available
     source context. Pass ``.false.`` to return only the explanation.

Error categories
~~~~~~~~~~~~~~~~

* ``JSON syntax error`` indicates input that violates the selected JSON syntax.
* ``Validation error`` carries an application explanation from a callback
  that rejected the input.
* ``Parser error`` includes numeric conversion, resource, and API usage
  failures. Unit read and inquiry failures use this category and give the
  runtime ``IOSTAT`` code and ``IOMSG`` text in the explanation.

Diagnostic format
~~~~~~~~~~~~~~~~~

A source diagnostic includes a category and one-based line, byte column, and
absolute byte position. The next line shows a bounded source excerpt. The
caret marks the problem byte, or the insertion position for an EOF error.
The explanation appears beside the caret.

.. code-block:: text

   JSON syntax error (line 1, byte column 4, byte 4)
   [] {}
      ^ Unexpected input after the top-level JSON value

Ellipses indicate omitted context. The excerpt escapes tabs, control bytes,
and malformed UTF-8 bytes. Clipping preserves complete UTF-8 characters.
With ``verbose=.false.`` the example returns
``Unexpected input after the top-level JSON value``. Diagnostics without a
source location use a single line in verbose mode.

.. note::

   Locations count bytes. The displayed caret uses one column per UTF-8
   character, with zero extra width for combining accents U+0300 through
   U+036F. Characters with other display widths can affect alignment.

Application state after failure
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

Changes already made by callbacks are retained after a failed parse. Discard
or clean up the result unless the application is designed to retain data
from a failed parse. Call ``init`` before starting a new session.

.. _fyajl-representation:

Strings, numbers, and limits
----------------------------

Character representation
~~~~~~~~~~~~~~~~~~~~~~~~

fYAJL assumes eight-bit default-character storage that preserves input bytes.
It recognizes JSON syntax using ASCII. String value and member name callbacks
receive UTF-8 bytes by default.

The parser decodes JSON escapes, including ``\uXXXX``, combines valid UTF-16
surrogate pairs, and preserves embedded zero bytes produced by ``\u0000``.
It rejects invalid escapes, unpaired surrogates, and unescaped control
bytes. See :ref:`fyajl-string-validation` for the option that disables
validation of literal UTF-8 bytes. Character string lengths and source
positions count bytes.

Numeric representation
~~~~~~~~~~~~~~~~~~~~~~

The token syntax selects the callback. Integer syntax calls
``integer_value`` with an ``integer(int64)``. A decimal point or exponent
calls ``real_value`` with a ``real(real64)``, so ``1.0`` and ``1e0`` both use the
real callback.

The parser reports integer overflow and failed or non-finite real
conversions as errors. If the runtime conversion succeeds, real underflow
can yield a finite subnormal value or signed zero.

Real conversion requests round-to-nearest and masks supported overflow,
underflow, and inexact traps. The other IEEE modes come from entry to the
public parsing call that completes the number. A single ``parse_unit`` call
uses the same conversion modes across its internal buffers and at end of
input. Each direct ``parse_buffer`` call and ``complete_parse`` use their own
entry modes. Keep the relevant modes consistent across calls if the input
is split across calls and requires consistent conversion behavior. The
parser restores the current IEEE state before delivering a value or reporting
a conversion error.

Resource limits
~~~~~~~~~~~~~~~

The parser accepts up to 4096 nested containers and 64 MiB per decoded
string, decoded member name, or number token. A whole string passed to
``parse_string`` or a single chunk passed to ``parse_buffer`` can contain at
most ``huge(0)`` bytes.

Parser storage grows with the deepest nesting and largest buffered token.
Diagnostic context is bounded. The application manages any storage used
by its callbacks.

.. _fyajl-chunked-input:

Advanced: application-managed chunked input
-------------------------------------------

Use chunked input when the application obtains the bytes itself or needs to
control when it asks for more. Initialize the parser once for the document,
supply chunks as they arrive, and signal end of input explicitly.

.. _fyajl-parse-buffer:

Supplying input
~~~~~~~~~~~~~~~

.. method-doc::

   call parser%parse_buffer(buffer, stat)

   Pass the next chunk to an initialized parser in chunk mode. A chunk may
   end at any byte, including inside a token, comment, or UTF-8 sequence.
   The caller can reuse the buffer when the call returns.

   * ``buffer`` has ``intent(in)``. Supply a scalar default-character string or
     a rank-one array of length-one default characters. An empty chunk on
     an active parser selects chunk mode or leaves that mode in place
     without advancing the parse.
   * ``stat`` is ``FYAJL_STATUS_OK`` when the parser can accept another chunk.
     ``FYAJL_STATUS_DONE`` marks a completed value in stop mode.
     ``FYAJL_STATUS_CLIENT_CANCELED`` and ``FYAJL_STATUS_ERROR`` stop the parse.

   At end of input, call :ref:`complete_parse <fyajl-complete-parse>` if the
   parser is still accepting chunks. After ``FYAJL_STATUS_DONE``, see
   :ref:`fyajl-chunked-successive` for how to use the remaining input.

.. _fyajl-complete-parse:

Signaling end of input
~~~~~~~~~~~~~~~~~~~~~~

A chunk can end inside a token, so the parser preserves incomplete tokens
between calls. When the source ends, ``complete_parse`` lets the parser
finish a pending number or literal and check that the document is complete.

.. method-doc::

   call parser%complete_parse(stat)

   Signal end of input to an initialized chunk parser, including when the
   source supplies no bytes.

   * With stop mode disabled, ``stat`` is ``FYAJL_STATUS_OK`` if there was one
     complete value with only permitted whitespace and comments through
     end of input.
   * With stop mode enabled, ``stat`` is ``FYAJL_STATUS_DONE`` for a completed
     document or ``FYAJL_STATUS_NO_DOCUMENT`` for clean EOF before a value
     begins.
   * Incomplete input and other parser errors return
     ``FYAJL_STATUS_ERROR``. Rejection by a final callback causes this method
     to return ``FYAJL_STATUS_CLIENT_CANCELED``.

   Repeated completion on a finished, failed, or canceled chunk parser
   returns its existing status. Call ``init`` before supplying chunks for a
   new document. Unit and whole-string methods handle completion internally.

This single-document loop assumes the application supplies ``read_chunk``,
which sets ``buffer`` to the bytes obtained and sets ``at_eof`` on the last
delivery. That delivery may still contain bytes.

.. code-block:: fortran

   character(:), allocatable :: buffer
   logical :: at_eof
   integer :: stat

   call parser%init(callbacks)
   do
     call read_chunk(buffer, at_eof)
     call parser%parse_buffer(buffer, stat)
     if (stat /= FYAJL_STATUS_OK) exit
     if (at_eof) then
       call parser%complete_parse(stat)
       exit
     end if
   end do
   if (stat /= FYAJL_STATUS_OK) print '(a)', parser%get_error()

.. _fyajl-bytes-consumed:

Locating remaining input
~~~~~~~~~~~~~~~~~~~~~~~~

.. method-doc::

   n = parser%bytes_consumed()

   Return a scalar default ``integer`` giving the byte count from the most
   recent ``parse_buffer`` call. The count includes recognized bytes that
   led to a grammar error or callback rejection, such as a closing quote.
   It excludes rejected lexical bytes and unconsumed lookahead bytes.

   ``complete_parse`` preserves the count. The count is zero before the first
   chunk and for unit or whole-string input.

.. _fyajl-chunked-successive:

Successive documents from chunks
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

Enable ``FYAJL_STOP_AFTER_DOCUMENT`` to stop at the first complete value.
When ``parse_buffer`` returns ``FYAJL_STATUS_DONE``:

#. Save ``n = parser%bytes_consumed()``.
#. Process the completed result and prepare the callback storage for the
   next document.
#. Call ``init`` with the desired callbacks and options, including
   ``FYAJL_STOP_AFTER_DOCUMENT`` to continue stop mode. Check the returned
   status before feeding more input.
#. Feed any unconsumed suffix of the chunk before requesting more input.
   Pass ``buffer(n+1:)`` for a character string or a full one-based array.
   If you supplied an array section, skip the first ``n`` elements of that
   section.

For example, if one chunk ends with the top-level number ``12`` and the next
starts with a space, the space establishes the number's boundary. The parser
returns ``FYAJL_STATUS_DONE`` with zero bytes consumed from the second chunk,
so the next session receives that entire chunk.

If the source ends before the current parse returns ``FYAJL_STATUS_DONE``,
call ``complete_parse``. Process the final result on ``FYAJL_STATUS_DONE``,
stop on ``FYAJL_STATUS_NO_DOCUMENT``, and handle any error or callback
rejection. With :ref:`unit input <fyajl-successive-documents>`, the parser
carries the suffix in the same session.

API summary and version information
-----------------------------------

* **Types** — :ref:`fyajl_callbacks <fyajl-callbacks>` and
  :ref:`fyajl_parser <fyajl-parser>`.
* **Initialization** — :ref:`init <fyajl-init>` and
  :ref:`parsing options <fyajl-options>`.
* **Unit and string input** — :ref:`parse_string <fyajl-parse-string>`,
  :ref:`parse_unit <fyajl-parse-unit>`, and
  :ref:`next_document <fyajl-next-document>`.
* **Chunks** — :ref:`parse_buffer <fyajl-parse-buffer>`,
  :ref:`complete_parse <fyajl-complete-parse>`, and
  :ref:`bytes_consumed <fyajl-bytes-consumed>`.
* **Diagnostics** — :ref:`get_error <fyajl-get-error>`.
* **Status constants** —
  :ref:`FYAJL_STATUS_OK <fyajl-status-ok>`,
  :ref:`FYAJL_STATUS_CLIENT_CANCELED <fyajl-status-client-canceled>`,
  :ref:`FYAJL_STATUS_ERROR <fyajl-status-error>`,
  :ref:`FYAJL_STATUS_DONE <fyajl-status-done>`, and
  :ref:`FYAJL_STATUS_NO_DOCUMENT <fyajl-status-no-document>`.
* **Option flags** —
  :ref:`FYAJL_ALLOW_COMMENTS <fyajl-allow-comments>`,
  :ref:`FYAJL_ALLOW_BANG_COMMENTS <fyajl-allow-bang-comments>`,
  :ref:`FYAJL_ALLOW_TRAILING_COMMAS <fyajl-allow-trailing-commas>`,
  :ref:`FYAJL_ALLOW_LEADING_DECIMAL_POINT <fyajl-allow-leading-decimal-point>`,
  :ref:`FYAJL_DONT_VALIDATE_STRINGS <fyajl-string-validation>`, and
  :ref:`FYAJL_STOP_AFTER_DOCUMENT <fyajl-stop-option>`.

Version information
~~~~~~~~~~~~~~~~~~~

.. method-doc::

   version = fyajl_get_version()

   Return the fYAJL version as a default-character string with no blank
   padding. Builds from prepared release archives return the release
   version. Other source builds return ``development``.
