Tutorial: Reading a Laser Toolpath
==================================

This tutorial develops a reader for a small input language describing the
motion of a laser in a plane. A manufacturing application might use such a
path to scan tracks on a layer of material, turning the beam off while moving
between tracks. We will read the commands and construct a sequence of timed
path segments that an application can use directly.

The example is adapted from the `Truchas toolpath language
<https://www.truchas.org/docs/reference-manual/TOOLPATH_Namelist/index.html#the-toolpath-command-language>`_,
with two-dimensional, constant-speed motion and a single laser setting.
It requires fYAJL 2.0 or later. Familiarity with Fortran modules, derived types,
and type-bound procedures will be useful. The :doc:`User Guide <user_guide>`
describes the parser interfaces used here.

A short scan
------------

Save the following text as ``toolpath.json``:

.. code-block:: json

   [
     ["laser", true],
     ["moverel", [10, 0], 5],
     ["laser", false],
     ["moverel", [0, 1], 2],
     ["laser", true],
     ["moverel", [-10, 0], 5],
     ["laser", false],
     ["dwell", 0.5]
   ]


The laser scans a horizontal track, moves to the next track with the beam
off, scans back in the opposite direction, and finally waits for half a unit
of time with the beam off.

A document is an array of commands. Each command is itself an array whose
first element names the operation:

.. list-table:: Toolpath commands
   :header-rows: 1
   :widths: 45 55

   * - Command
     - Meaning
   * - ``["laser", setting]``
     - Turn the laser on or off using ``true`` or ``false``.
   * - ``["moverel", [dx, dy], speed]``
     - Move by the specified displacement at a positive speed.
   * - ``["dwell", duration]``
     - Stay at the current position for a positive duration.

The path starts at position ``(0, 0)`` and time zero, with the laser off.
A laser setting persists until another laser command changes it. Changing
the setting takes no time; a dwell preserves the current setting, so a dwell
with the beam on is permitted.

Choose consistent units for coordinates, speed, and time. For example,
coordinates can be in millimetres, speeds in millimetres per second, and
durations in seconds. Integer and real number spellings are both accepted:
``5``, ``5.0``, and ``5e0`` have the same meaning as a speed.

There are exactly two displacement components, speeds and durations must be
positive, and a move must have nonzero displacement. Motion starts and stops
instantaneously. An empty command list is permitted and produces no segments.
Command names are case sensitive and must match the names shown above exactly.

Representing the path
---------------------

A segment records the position and laser setting over a finite time interval:

.. code-block:: fortran

     type :: path_segment
       real(real64) :: t0, t1, p0(2), p1(2)
       logical :: laser_on
     end type


For a move, the endpoint is the starting position plus the displacement, and
the duration is the displacement length divided by the speed. For a dwell,
the two positions are equal. In both cases the end time is the start time
plus the duration. A laser command changes the setting for subsequent segments
without creating a segment itself.

For the sample input, the resulting segments are:

.. list-table:: Expected path
   :header-rows: 1

   * - Segment
     - Time interval
     - Start position
     - End position
     - Laser
   * - 1
     - 0–2
     - (0, 0)
     - (10, 0)
     - on
   * - 2
     - 2–2.5
     - (10, 0)
     - (10, 1)
     - off
   * - 3
     - 2.5–4.5
     - (10, 1)
     - (0, 1)
     - on
   * - 4
     - 4.5–5
     - (0, 1)
     - (0, 1)
     - off

An application could interpolate between a segment's endpoints to find the
laser position at a time within that segment. Our program will print the
segment data so that we can inspect the result.

From JSON events to commands
----------------------------

fYAJL recognizes JSON and reports events by calling methods of an
application-supplied callback object. It does not construct a JSON tree.
Here those methods will interpret the events and build path segments.

Consider the command ``["moverel", [10, 0], 5]`` within the outer array.
It generates the following callbacks in order:

.. code-block:: text

   start_array()
   string_value('moverel')
   start_array()
   integer_value(10_int64)
   integer_value(0_int64)
   end_array()
   integer_value(5_int64)
   end_array()


These calls are schematic: each actual callback also receives the callback
object and an output argument for an error message. Commas and colons do not
produce application callbacks. The surrounding command list has its own
``start_array`` and ``end_array`` events.

The callback object needs to remember what it expects next. After the command
name, an array means a displacement vector; after the first coordinate, a
number means the second coordinate. An array in either of those positions
has a different role from the outer command list.

Defining the builder
--------------------

The callback object extends the abstract ``fyajl_callbacks`` type. Its
components hold both the result under construction and the state needed to
interpret the next event. In the module ``toolpath_type``, we import:

.. code-block:: fortran

   use, intrinsic :: iso_fortran_env, only: int64, real64
   use fyajl_parser_type, only: fyajl_callbacks


We use named integer constants for the parsing states:

.. code-block:: fortran

     integer, parameter :: expect_document=1, expect_command=2, expect_name=3, &
         expect_vector=4, expect_dx=5, expect_dy=6, expect_vector_end=7, &
         expect_speed=8, expect_move_end=9, expect_duration=10, &
         expect_dwell_end=11, expect_setting=12, expect_laser_end=13, finished=14


The builder type is:

.. code-block:: fortran

     type, extends(fyajl_callbacks) :: path_builder
       type(path_segment), allocatable :: segments(:)
       integer :: count = 0
       integer :: state = expect_document
       real(real64) :: time = 0, position(2) = 0
       logical :: laser_on = .false.
       real(real64) :: displacement(2), speed, duration
       logical :: pending_setting
     contains
       procedure :: start_array, end_array, string_value
       procedure :: integer_value, real_value, logical_value
       procedure :: start_object => reject_value
       procedure :: end_object => reject_value
       procedure :: null_value => reject_value
       procedure :: member_name => reject_member
       procedure, private :: append_segment
     end type


The current ``time``, ``position``, and ``laser_on`` describe the path we
have already built. The ``state`` component describes progress through the
input language. Pending command arguments are separate: they become part of
the path only when the command is complete.

Default component initialization prepares a newly declared builder for its
first document. Only ``segments(:count)`` contains constructed segments;
additional allocated elements are spare capacity. ``append_segment`` manages
that storage and updates the current position and time.

Every deferred callback binding must be implemented, including those for
JSON values that our language forbids. Bindings with the same interface can
share a procedure: ``start_object``, ``end_object``, and ``null_value`` all
use ``reject_value``. The other callbacks are explained below.

Recognizing arrays and command names
------------------------------------

There are only three places where an array can begin: the document, a command,
and a displacement vector. The current state tells us which one it is:

.. code-block:: fortran

     subroutine start_array(this, message)
       class(path_builder), intent(inout) :: this
       character(:), allocatable, intent(out) :: message
       select case (this%state)
       case (expect_document)
         this%state = expect_command
       case (expect_command)
         this%state = expect_name
       case (expect_vector)
         this%state = expect_dx
       case default
         message = 'Array not expected here'
       end select
     end subroutine


Each callback has an allocatable ``message`` argument with ``intent(out)``.
Leaving it unallocated accepts the event. Assigning an explanation allocates
it and tells fYAJL to stop with ``FYAJL_STATUS_CLIENT_CANCELED``. No separate
error flag is needed.

After a command array begins, the next event must be its name:

.. code-block:: fortran

     subroutine string_value(this, value, message)
       class(path_builder), intent(inout) :: this
       character(*), intent(in) :: value
       character(:), allocatable, intent(out) :: message
       if (this%state /= expect_name) then
         message = 'Expected a command argument or array boundary, not a string'
         return
       end if
       ! Fortran comparisons pad strings; reject trailing spaces explicitly.
       if (len(value) /= len_trim(value)) then
         message = 'Command names must not have trailing spaces'
         return
       end if
       select case (value)
       case ('moverel')
         this%state = expect_vector
       case ('dwell')
         this%state = expect_duration
       case ('laser')
         this%state = expect_setting
       case default
         message = 'Unknown toolpath command: ' // value
       end select
     end subroutine


Recognizing the name selects the first expected argument. An unknown name is
rejected immediately. Fortran pads character operands when comparing them,
so the explicit trailing-space check prevents ``"laser "`` from being accepted
as ``"laser"``.

The following table collects the expectations that drive the callbacks:

.. list-table:: Parsing states
   :header-rows: 1

   * - State
     - Expected input
   * - ``expect_document``
     - The opening array of the document.
   * - ``expect_command``
     - Another command array, or the end of the document array.
   * - ``expect_name``
     - A recognized command name.
   * - ``expect_vector``
     - The opening displacement array.
   * - ``expect_dx``, ``expect_dy``
     - The next displacement component.
   * - ``expect_vector_end``
     - The closing displacement bracket.
   * - ``expect_speed``, ``expect_duration``
     - A positive numeric argument.
   * - ``expect_setting``
     - A boolean laser setting.
   * - ``expect_move_end``, ``expect_dwell_end``, ``expect_laser_end``
     - The closing bracket of the corresponding command.
   * - ``finished``
     - No further application events.

fYAJL checks JSON syntax, including matching brackets and separators. The
builder checks that valid JSON events form valid toolpath commands.

Reading numeric arguments
-------------------------

fYAJL chooses a numeric callback from the token's spelling. An integer token
such as ``5`` invokes ``integer_value``; a token with a decimal point or
exponent invokes ``real_value``. All our numeric arguments represent real
quantities, so the integer callback converts its value and delegates:

.. code-block:: fortran

     subroutine integer_value(this, value, message)
       class(path_builder), intent(inout) :: this
       integer(int64), intent(in) :: value
       character(:), allocatable, intent(out) :: message
       call this%real_value(real(value, real64), message)
     end subroutine


This conversion has the usual floating-point rounding for large integers.
We need real-valued coordinates and times, rather than exact integer storage.
The shared handling is:

.. code-block:: fortran

     subroutine real_value(this, value, message)
       class(path_builder), intent(inout) :: this
       real(real64), intent(in) :: value
       character(:), allocatable, intent(out) :: message
       select case (this%state)
       case (expect_dx)
         this%displacement(1) = value
         this%state = expect_dy
       case (expect_dy)
         this%displacement(2) = value
         this%state = expect_vector_end
       case (expect_speed)
         if (value <= 0) then
           message = 'Move speed must be positive'
         else
           this%speed = value
           this%state = expect_move_end
         end if
       case (expect_duration)
         if (value <= 0) then
           message = 'Dwell duration must be positive'
         else
           this%duration = value
           this%state = expect_dwell_end
         end if
       case default
         message = 'Number not expected here'
       end select
     end subroutine


Signed displacement components are allowed. Speed and duration must be
positive. After the second displacement component, the builder expects the
vector's closing bracket; a third component is rejected as soon as its number
arrives. Likewise, an extra numeric argument after the speed is rejected.

Reading a laser setting
-----------------------

The logical callback accepts a value only where a laser setting is expected:

.. code-block:: fortran

     subroutine logical_value(this, value, message)
       class(path_builder), intent(inout) :: this
       logical, intent(in) :: value
       character(:), allocatable, intent(out) :: message
       if (this%state == expect_setting) then
         this%pending_setting = value
         this%state = expect_laser_end
       else
         message = 'Boolean not expected here'
       end if
     end subroutine


The setting is held in ``pending_setting`` until the closing bracket confirms
that the command has no additional arguments. The numeric values ``0`` and
``1`` do not stand for boolean settings in this language.

Completing commands
-------------------

Closing an array can finish a displacement, finish a command, or finish the
whole command list. Again, the current state distinguishes the cases:

.. code-block:: fortran

     subroutine end_array(this, message)
       class(path_builder), intent(inout) :: this
       character(:), allocatable, intent(out) :: message
       real(real64) :: endpoint(2), dt
       select case (this%state)
       case (expect_command)
         this%state = finished
       case (expect_vector_end)
         if (all(this%displacement == 0)) then
           message = 'Move displacement must be nonzero'
         else
           this%state = expect_speed
         end if
       case (expect_move_end)
         endpoint = this%position + this%displacement
         dt = norm2(this%displacement) / this%speed
         call this%append_segment(endpoint, dt)
         this%state = expect_command
       case (expect_dwell_end)
         endpoint = this%position
         dt = this%duration
         call this%append_segment(endpoint, dt)
         this%state = expect_command
       case (expect_laser_end)
         this%laser_on = this%pending_setting
         this%state = expect_command
       case default
         message = 'Array ended before its required arguments were complete'
       end select
     end subroutine


Once a displacement array closes, both components are available, so we can
reject a zero-length move before reading its speed. Once a command closes,
all its arguments have been checked and no extra arguments can follow within
that command. We can now append a segment or update the laser setting.

This is why receiving the last required argument does not execute the command:
``["dwell", 1, 2]`` has an extra argument and must be rejected. The builder
waits for ``end_array`` before changing the constructed path.

After completing a command, the builder expects either another command or the
end of the outer array. Closing the outer array marks the builder finished,
but the driver still waits for a successful parser return. The default parser
also checks for unwanted input after that array and reads through end of file.

Rejecting other JSON values
---------------------------

Objects and null values have no role in the toolpath language:

.. code-block:: fortran

     subroutine reject_value(this, message)
       class(path_builder), intent(inout) :: this
       character(:), allocatable, intent(out) :: message
       message = 'Objects and null values are not part of the toolpath language'
     end subroutine


.. code-block:: fortran

     subroutine reject_member(this, value, message)
       class(path_builder), intent(inout) :: this
       character(*), intent(in) :: value
       character(:), allocatable, intent(out) :: message
       message = 'Object members are not part of the toolpath language'
     end subroutine


An object is rejected at its opening event, before a member name or closing
event can arrive. The latter bindings are still required by the abstract
callback type. Strings, numbers, and booleans are handled by their own
callbacks and accepted only in the appropriate states.

Storing a segment
-----------------

The storage helper captures the new segment, appends it, and updates the
current path state:

.. code-block:: fortran

     subroutine append_segment(this, endpoint, dt)
       class(path_builder), intent(inout) :: this
       real(real64), intent(in) :: endpoint(2), dt
       type(path_segment), allocatable :: expanded(:)
       type(path_segment) :: segment
       ! Capture arguments before updating the path's current state.
       segment = path_segment(this%time, this%time + dt, &
           this%position, endpoint, this%laser_on)
       if (.not. allocated(this%segments)) allocate(this%segments(16))
       if (this%count == size(this%segments)) then
         allocate(expanded(2 * size(this%segments)))
         expanded(:this%count) = this%segments(:this%count)
         call move_alloc(expanded, this%segments)
       end if
       this%count = this%count + 1
       this%segments(this%count) = segment
       this%time = segment%t1
       this%position = segment%p1
     end subroutine


Storage starts with room for 16 segments and doubles when full. This avoids
copying the entire path on every append. The helper concerns application
storage; fYAJL places no requirements on how we retain the segments.

Reading a file
--------------

The complete driver is short:

.. code-block:: fortran

   program read_toolpath
     use, intrinsic :: iso_fortran_env, only: error_unit
     use fyajl_parser_type, only: fyajl_parser, FYAJL_STATUS_OK
     use toolpath_type
     implicit none
     type(path_builder), target :: builder
     type(fyajl_parser) :: parser
     type(path_segment) :: segment
     character(:), allocatable :: filename
     character(512) :: iomsg
     integer :: unit, stat, i, length

     if (command_argument_count() /= 1) then
       write(error_unit, '(a)') 'Usage: read-toolpath toolpath.json'
       stop 1
     end if
     call get_command_argument(1, length=length)
     allocate(character(length) :: filename)
     call get_command_argument(1, filename)
     open(newunit=unit, file=filename, status='old', action='read', &
         access='stream', form='unformatted', iostat=stat, iomsg=iomsg)
     if (stat /= 0) then
       write(error_unit, '(a)') trim(iomsg)
       stop 1
     end if
     call parser%init(builder)
     call parser%parse_unit(unit, stat)
     close(unit)
     if (stat /= FYAJL_STATUS_OK) then
       write(error_unit, '(a)') parser%get_error()
       stop 1
     end if
     write(*, '(a)') ' seg      t0      t1      x0      y0      x1      y1 laser'
     do i = 1, builder%count
       segment = builder%segments(i)
       write(*, '(i4,6f8.3,1x,l1)') i, segment%t0, segment%t1, &
           segment%p0, segment%p1, segment%laser_on
     end do
   end program


The builder is declared with ``target`` because the parser retains a reference
to it. It remains alive for the entire parse. The application opens the input
file for unformatted stream access, keeps its contents and size fixed while
parsing, and closes the unit afterward. ``parse_unit`` handles buffering and
end-of-input processing.

Calling ``parser%init(builder)`` selects strict JSON and prepares a new parser
session. It does not reset the builder. This driver reads one document with a
fresh builder; an application that reuses the builder must reset its state and
stored result separately.

For this input method, ``FYAJL_STATUS_OK`` means that one complete document
was successfully read through end of input. Any other status prevents us from
using the result. Earlier callbacks may already have constructed segments
when an error occurs; the parser does not undo those changes. Here the program
reports the diagnostic and exits, discarding the partial path.

Building and running
--------------------

The accompanying ``toolpath.f90`` contains the module and driver. Install
fYAJL using a compatible Fortran compiler, following the
:doc:`Installation Guide <installation_guide>`. The accompanying
``CMakeLists.txt`` builds the reader as a standalone project:

.. code-block:: cmake

   cmake_minimum_required(VERSION 3.20.2)
   project(laser_toolpath LANGUAGES Fortran)
   find_package(fYAJL CONFIG REQUIRED)
   add_executable(read-toolpath toolpath.f90)
   target_link_libraries(read-toolpath PRIVATE fYAJL::fyajl)


Run these commands from ``example/tutorial`` in the repository or from the
directory containing the three downloaded files. Replace the example prefix
with your fYAJL installation.

.. code-block:: console

   cmake -S . -B build -DCMAKE_PREFIX_PATH=/path/to/fyajl-install
   cmake --build build
   ./build/read-toolpath toolpath.json


The program prints:

.. code-block:: text

    seg      t0      t1      x0      y0      x1      y1 laser
      1   0.000   2.000   0.000   0.000  10.000   0.000 T
      2   2.000   2.500  10.000   0.000  10.000   1.000 F
      3   2.500   4.500  10.000   1.000   0.000   1.000 T
      4   4.500   5.000   0.000   1.000   0.000   1.000 F


There is one row per segment; ``T`` and ``F`` indicate the laser setting.
These values agree with the segment table near the start of the tutorial.

Trying invalid input
--------------------

Replace the input with a small invalid document and run the program again.
These inputs are all valid JSON, but each violates the toolpath language:

.. list-table:: Application errors
   :header-rows: 1

   * - Input
     - Rejection
   * - ``[["jump", 3]]``
     - Unknown command name.
   * - ``[["moverel", [10], 5]]``
     - Displacement array closes before the second component.
   * - ``[["moverel", [10, 0, 1], 5]]``
     - Unexpected third coordinate.
   * - ``[["moverel", [10, 0], -5]]``
     - Nonpositive speed.
   * - ``[["dwell", 1, 2]]``
     - Extra command argument.
   * - ``[["laser", 1]]``
     - Number where a boolean is required.
   * - ``[["moverel", [0, 0], 5]]``
     - Zero displacement.

For example, the negative-speed input produces this diagnostic (followed by
the runtime's stop message):

.. code-block:: text

   Validation error (line 1, byte column 20, byte 20)
   [["moverel",[10,0],-5]]
                      ^ Move speed must be positive


The callback explanation is included in ``parser%get_error()`` along with
the validation-error category and available source context. To see only the
explanation, use ``parser%get_error(verbose=.false.)``. For the negative-speed
example, that explanation is ``Move speed must be positive``.

Now remove a comma or a closing bracket. Those failures concern JSON syntax
and are diagnosed by fYAJL itself. Both kinds of failure are reported through
the parsing status and the same diagnostic interface.

Further experiments
-------------------

Change the scan speed and inspect the finishing time, add another track, or
leave the laser on during a dwell. None of these requires changing the parser
or callbacks: they are different programs in the same toolpath language.

For annotated command files, comments can be enabled by replacing the
initialization call with:

.. code-block:: fortran

   call parser%init(builder, options=FYAJL_ALLOW_COMMENTS, stat=stat)
   if (stat /= FYAJL_STATUS_OK) then
     write(error_unit, '(a)') parser%get_error()
     stop 1
   end if


Also import ``FYAJL_ALLOW_COMMENTS`` from ``fyajl_parser_type``. This permits
``//`` line comments and ``/* ... */`` block comments wherever whitespace is
allowed, without changes to the builder.

To extend the language itself, try an absolute-position move or a laser-power
setting. Decide how the new command affects the segment representation, then
add its expected arguments and completion action to the builder. The same
pattern applies: interpret events in context, reject invalid arguments, and
complete an operation when its command closes.

Complete example
----------------

Download :download:`toolpath.f90 <../../example/tutorial/toolpath.f90>`,
:download:`toolpath.json <../../example/tutorial/toolpath.json>`, and
:download:`CMakeLists.txt <../../example/tutorial/CMakeLists.txt>` into the
same directory (all three files are also in ``example/tutorial`` in the
repository). The example uses ordinary working-range coordinates and
times; it does not add application checks for overflow or loss of resolution
in computed endpoints and accumulated times. A production reader can add
those checks when validating and completing commands.
