module parser_test_callbacks
  use, intrinsic :: iso_fortran_env, only: int64, real64
  use fyajl_parser_type
  implicit none

  type, extends(fyajl_callbacks) :: recorder
    character(:), allocatable :: trace
    character(64) :: rejection = 'Value rejected by test callback.'
    integer :: events = 0, stop_at = -1
    logical :: keep_trace = .true.
  contains
    procedure :: start_object, end_object, member_name, null_value, logical_value
    procedure :: integer_value, real_value, string_value, start_array, end_array
  end type recorder

contains

  subroutine record (this, event, message)
    class(recorder), intent(inout) :: this
    character(*), intent(in) :: event
    character(:), allocatable, intent(out) :: message

    this%events = this%events + 1
    if (this%keep_trace) this%trace = this%trace // event // '|'
    if (this%events == this%stop_at) message = trim(this%rejection)
  end subroutine record

  subroutine start_object (this, message)
    class(recorder), intent(inout) :: this
    character(:), allocatable, intent(out) :: message
    call record(this, '{', message)
  end subroutine start_object

  subroutine end_object (this, message)
    class(recorder), intent(inout) :: this
    character(:), allocatable, intent(out) :: message
    call record(this, '}', message)
  end subroutine end_object

  subroutine start_array (this, message)
    class(recorder), intent(inout) :: this
    character(:), allocatable, intent(out) :: message
    call record(this, '[', message)
  end subroutine start_array

  subroutine end_array (this, message)
    class(recorder), intent(inout) :: this
    character(:), allocatable, intent(out) :: message
    call record(this, ']', message)
  end subroutine end_array

  subroutine null_value (this, message)
    class(recorder), intent(inout) :: this
    character(:), allocatable, intent(out) :: message
    call record(this, 'null', message)
  end subroutine null_value

  subroutine logical_value (this, value, message)
    class(recorder), intent(inout) :: this
    logical, intent(in) :: value
    character(:), allocatable, intent(out) :: message

    if (value) then
      call record(this, 'true', message)
    else
      call record(this, 'false', message)
    end if
  end subroutine logical_value

  subroutine integer_value (this, value, message)
    class(recorder), intent(inout) :: this
    integer(int64), intent(in) :: value
    character(:), allocatable, intent(out) :: message
    character(24) :: number

    if (this%keep_trace) then
      write(number, '(i0)') value
      call record(this, 'I' // trim(number), message)
    else
      call record(this, '', message)
    end if
  end subroutine integer_value

  subroutine real_value (this, value, message)
    class(recorder), intent(inout) :: this
    real(real64), intent(in) :: value
    character(:), allocatable, intent(out) :: message
    call record(this, real_event(value), message)
  end subroutine real_value

  function real_event (value) result(event)
    real(real64), intent(in) :: value
    character(17) :: event

    write(event, '("R",z16.16)') transfer(value, 0_int64)
  end function real_event

  subroutine member_name (this, value, message)
    class(recorder), intent(inout) :: this
    character(*), intent(in) :: value
    character(:), allocatable, intent(out) :: message
    call record(this, 'K' // value, message)
  end subroutine member_name

  subroutine string_value (this, value, message)
    class(recorder), intent(inout) :: this
    character(*), intent(in) :: value
    character(:), allocatable, intent(out) :: message
    call record(this, 'S' // value, message)
  end subroutine string_value

end module parser_test_callbacks

program native_parser_test
  use, intrinsic :: iso_c_binding, only: c_double
  use, intrinsic :: iso_fortran_env, only: output_unit, real64
  use fyajl_parser_type
  use parser_test_callbacks, only: recorder, real_event
  implicit none

  character, parameter :: lf = achar(10), cr = achar(13), tab = achar(9), bs = achar(92)
  integer, parameter :: comments = FYAJL_ALLOW_COMMENTS, bang = FYAJL_ALLOW_BANG_COMMENTS, &
      trailing = FYAJL_ALLOW_TRAILING_COMMAS, point = FYAJL_ALLOW_LEADING_DECIMAL_POINT
  integer, parameter :: stop_at_document = FYAJL_STOP_AFTER_DOCUMENT
  character(:), allocatable :: case_detail
  logical :: case_skipped = .false.
  integer :: passed = 0, failed = 0, skipped = 0
  character(32) :: stream_argument
  integer :: blocks

  if (command_argument_count() > 0) then
    call get_command_argument(1, stream_argument)
    read(stream_argument, *) blocks
  else
    call partition_tests()
    call status_tests()
    call document_boundary_tests()
    call unit_tests()
    call string_tests()
    call unicode_tests()
    call diagnostic_tests()
    call buffer_and_depth_tests()
    call restore_ieee_state(0)
    call report_case('numbers / READ rounding and IEEE state restoration')
    call strtod_tests()
    blocks = 2000
  end if
  call stream_test(blocks)
  call report_case('streaming / large stream')

  write(output_unit, '(i0,a,i0,a,i0,a)') passed, ' passed, ', failed, ' failed, ', skipped, ' skipped'
  flush(output_unit)
  if (failed /= 0) stop 1

contains

  subroutine report_case (name)
    character(*), intent(in) :: name

    if (case_skipped) then
      write(output_unit, '(2a)') 'SKIP  ', name
      skipped = skipped + 1
    else if (allocated(case_detail)) then
      write(output_unit, '(2a)') 'FAIL  ', name
      failed = failed + 1
    else
      write(output_unit, '(2a)') 'PASS  ', name
      passed = passed + 1
    end if
    if (allocated(case_detail)) then
      write(output_unit, '(2a)') '      ', case_detail
      deallocate(case_detail)
    end if
    case_skipped = .false.
  end subroutine report_case

  logical function check (condition, message)
    logical, intent(in) :: condition
    character(*), intent(in) :: message

    check = condition
    if (.not. condition) case_detail = message
  end function check

  logical function check_ok (parser, stat)
    type(fyajl_parser), intent(in) :: parser
    integer, intent(in) :: stat

    check_ok = stat == FYAJL_STATUS_OK
    if (.not. check_ok) case_detail = parser%get_error()
  end function check_ok

  subroutine skip_case (reason)
    character(*), intent(in) :: reason

    case_skipped = .true.
    case_detail = reason
  end subroutine skip_case

  function decimal (value) result(string)
    integer, intent(in) :: value
    character(:), allocatable :: string
    character(32) :: buffer

    write(buffer, '(i0)') value
    string = trim(buffer)
  end function decimal

  ! Show control and non-ASCII bytes without sending them to the terminal.
  function show_bytes (input) result(string)
    character(*), intent(in) :: input
    character(:), allocatable :: string
    character(4*len(input)+2) :: buffer
    integer :: byte, i, pos

    buffer(1:1) = '"'
    pos = 2
    do i = 1, len(input)
      byte = iachar(input(i:i))
      select case (byte)
      case (34, 92)
        buffer(pos:pos+1) = bs // input(i:i)
        pos = pos + 2
      case (32:33, 35:91, 93:126)
        buffer(pos:pos) = input(i:i)
        pos = pos + 1
      case default
        write(buffer(pos:pos+3), '(a,z2.2)') bs // 'x', byte
        pos = pos + 4
      end select
    end do
    string = buffer(:pos-1) // '"'
  end function show_bytes

  subroutine partition_tests ()
    character(*), parameter :: quoted = '"' // bs // '"' // bs // bs // bs // '/' // &
        bs // 'b' // bs // 'f' // bs // 'n' // bs // 'r' // bs // 't' // '  "'
    character(*), parameter :: decoded = '"' // bs // '/' // achar(8) // achar(12) // lf // cr // tab // '  '
    character(16), parameter :: malformed(*) = [character(16) :: &
        '', 'nul', 'nullx', 'trUe', 'false true', '[]0', '[}', '[,]', '[1,]', '[1,,2]', &
        '[1 2]', '[1:', '[1', '{"a"}', '{"a":}', '{"a":1,}', '{"a":1', '{a:1}', &
        '+1', '01', '-01', '0x1', '5.', '1e', '1e+-2', '1D0', '1_8', 'NaN', 'Infinity', &
        '.5', '-.5', '.', '-.', '/*x*/1', '1//x', '1!x']

    call verify_partitions('grammar / nested objects and arrays, escapes, and all callback types', &
        '{"a": [0,-1,3.5,1e2,true,false,null,{},[],""],"a":' // quoted // &
        '," ": "a  ","": "b"}', &
        '{|Ka|[|I0|I-1|' // real_event(3.5_real64) // '|' // real_event(100.0_real64) // &
        '|true|false|null|{|}|[|]|S|]|Ka|S' // decoded // '|K |Sa  |K|Sb|}|')
    call verify_partitions('grammar / top-level integer', '42', 'I42|')
    call verify_partitions('grammar / top-level null', 'null', 'null|')
    call verify_partitions('grammar / top-level true', 'true', 'true|')
    call verify_partitions('grammar / top-level false', 'false', 'false|')
    call verify_partitions('grammar / top-level empty string', '""', 'S|')
    call verify_partitions('numbers / real underflow to zero', '1e-999', real_event(0.0_real64) // '|')
    call verify_partitions('numbers / negative real underflow to zero', '-1e-999', real_event(-0.0_real64) // '|')
    call verify_partitions('numbers / real subnormal', '1.1125369292536007e-308', &
        real_event(tiny(0.0_real64)/2) // '|')
    call verify_partitions('numbers / largest finite real', '1.7976931348623157e308', &
        real_event(huge(0.0_real64)) // '|')
    call verify_partitions('numbers / full token buffer followed by a shorter real', &
        '[1.25' // repeat('0', 124) // ',2.5]', &
        '[|' // real_event(1.25_real64) // '|' // real_event(2.5_real64) // '|]|')
    call verify_partitions('numbers / signed integer bounds', '[-9223372036854775808,9223372036854775807]', &
        '[|I-9223372036854775808|I9223372036854775807|]|')
    call verify_partitions('numbers / positive integer overflow', '9223372036854775808')
    call verify_partitions('numbers / negative integer overflow', '-9223372036854775809')
    call verify_partitions('numbers / positive real overflow', '1e999')
    call verify_partitions('numbers / negative real overflow', '-1e999')
    call verify_partitions('strings / invalid escape', '"' // bs // 'q"')
    call verify_partitions('strings / unfinished escape', '"' // bs)
    call verify_partitions('strings / unclosed string', '"open')
    call verify_partitions('strings / unescaped zero', '"a' // achar(0) // '"')
    call verify_partitions('strings / unescaped newline', '"a' // lf // '"')
    call verify_partitions('grammar / two array elements', '[1,2]', '[|I1|I2|]|')
    call verify_partitions('options / comment markers inside strings', &
        '["//","/*","!"]', '[|S//|S/*|S!|]|', ior(comments, bang))
    call verify_partitions('options / line and block comments before a value', &
        '// a' // cr // lf // '/* b **/ 42', 'I42|', comments)
    call verify_partitions('options / bang comments, including CR', &
        '!start' // cr // 'true', 'true|', bang)
    call verify_partitions('options / comments alone do not form a document', '// EOF', options=comments)
    call verify_partitions('options / trailing slash line comment at EOF', '42// EOF', 'I42|', comments)
    call verify_partitions('options / trailing bang comment at EOF', 'true!EOF', 'true|', bang)
    call verify_partitions('options / mixed trailing comments and whitespace', &
        '[]/* block **/ ! bang' // cr // lf // '// slash' // lf // tab, '[|]|', ior(comments, bang))
    call verify_partitions('options / trailing slash comment requires its flag', '[]/* comment */', options=bang)
    call verify_partitions('options / trailing bang comment requires its flag', '[]!EOF', options=comments)
    call verify_partitions('options / trailing block comment must close', '[]/* incomplete *', options=comments)
    call verify_partitions('options / trailing slash must open a comment', '[]/', options=comments)
    call verify_partitions('options / invalid trailing comment opener', '[]/ ', options=comments)
    call verify_partitions('options / reject another value after a trailing comment', '[]/* comment */ {}', options=comments)
    call verify_partitions('options / comment does not replace a comma', '[1/* comment */ 2]', options=comments)
    call verify_partitions('options / comment does not join a split number', '[1/* comment */e2]', options=comments)
    call verify_partitions('options / comment does not join a split literal', '[tr/* comment */ue]', options=comments)
    call verify_partitions('options / unterminated block comment', '[42/* unterminated *', options=comments)
    call verify_partitions('options / slash at end of input', '[42/', options=comments)
    call verify_partitions('options / invalid slash comment opener', '[42/ ', options=comments)
    call verify_partitions('options / slash comments do not enable bang comments', '!x' // lf // '42', options=comments)
    call verify_partitions('options / bang comments do not enable slash comments', '//x' // lf // '42', options=bang)
    call verify_partitions('options / trailing commas in arrays and objects', &
        '[1,{"x":2,},]', '[|I1|{|Kx|I2|}|]|', trailing)
    call verify_partitions('options / trailing comma in an empty array', '[,]', options=trailing)
    call verify_partitions('options / two trailing commas', '[1,,]', options=trailing)
    call verify_partitions('options / trailing comma in an empty object', '{,}', options=trailing)
    call verify_partitions('options / trailing comma without an object value', '{"a":,}', options=trailing)
    call verify_partitions('options / leading decimal point with sign and exponent', &
        '[.5,-.5,.5e-3]', '[|' // real_event(0.5_real64) // '|' // &
        real_event(-0.5_real64) // '|' // real_event(0.0005_real64) // '|]|', point)
    call verify_partitions('options / leading decimal point requires a digit', '.', options=point)
    call verify_partitions('options / signed leading decimal point requires a digit', '-.', options=point)
    call verify_partitions('options / leading decimal point option still rejects 5.', '5.', options=point)
    call verify_partitions('options / leading decimal point option still rejects +.5', '+.5', options=point)
    call verify_partitions('options / comments, leading decimal point, and trailing comma together', &
        '[/*start*/ .5, !last' // cr // lf // ']', &
        '[|' // real_event(0.5_real64) // '|]|', iany([comments, bang, trailing, point]))
    block
      integer :: i
      do i = 1, size(malformed)
        call verify_partitions('grammar / reject ' // show_bytes(trim(malformed(i))), trim(malformed(i)))
      end do
    end block
  end subroutine partition_tests

  subroutine strtod_tests ()
    if (c_double /= real64) then
      call skip_case('strtod requires c_double == real64')
      call report_case('numbers / strtod conversion')
      return
    end if

    call verify_partitions('numbers / strtod full token buffer and signed zero', &
        '[1.25' // repeat('0', 124) // ',-0.0]', &
        '[|' // real_event(1.25_real64) // '|' // real_event(-0.0_real64) // '|]|', FYAJL_USE_STRTOD)
    call verify_partitions('numbers / strtod subnormal and underflow to signed zero', &
        '[1.1125369292536007e-308,-1e-999]', &
        '[|' // real_event(tiny(0.0_real64)/2) // '|' // real_event(-0.0_real64) // '|]|', FYAJL_USE_STRTOD)
    call verify_partitions('numbers / strtod positive overflow', '1e999', options=FYAJL_USE_STRTOD)
    call verify_partitions('numbers / strtod negative overflow', '-1e999', options=FYAJL_USE_STRTOD)
    call restore_ieee_state(FYAJL_USE_STRTOD)
    call report_case('numbers / strtod rounding and IEEE state restoration')
  end subroutine strtod_tests

  subroutine verify_partitions (name, input, expected, options)
    character(*), intent(in) :: name, input
    character(*), intent(in), optional :: expected
    integer, intent(in), optional :: options

    call check_partitions(input, expected, options)
    call report_case(name)
  end subroutine verify_partitions

  subroutine check_partitions (input, expected, options)
    character(*), intent(in) :: input
    character(*), intent(in), optional :: expected
    integer, intent(in), optional :: options
    character(:), allocatable :: reference
    integer :: split, i, j, p, seed
    integer :: sizes(len(input))

    call partition_trace(input, [len(input)], reference, present(expected), options)
    if (allocated(case_detail)) then
      case_detail = 'Whole buffer: ' // case_detail
      return
    end if
    if (present(expected)) then
      if (.not. check_trace(reference, expected)) then
        case_detail = 'Whole buffer: ' // case_detail
        return
      end if
    end if

    do split = 0, len(input)
      if (.not. compare_trace(input, [split, 0, len(input) - split], reference, present(expected), &
                              'Split after byte ' // decimal(split), options)) return
    end do
    sizes = 1
    if (.not. compare_trace(input, sizes, reference, present(expected), 'One byte per buffer', options)) return

    seed = 11
    do i = 1, 6
      p = 0
      j = 0
      do while (p < len(input))
        seed = modulo(25173*seed + 13849, 65536)
        j = j + 1
        sizes(j) = min(len(input) - p, 1 + modulo(seed, 11))
        p = p + sizes(j)
      end do
      if (.not. compare_trace(input, sizes(:j), reference, present(expected), &
                              'Variable buffer sizes, run ' // decimal(i), options)) return
    end do
  end subroutine check_partitions

  logical function check_trace (actual, expected)
    character(*), intent(in) :: actual, expected

    check_trace = actual == expected .and. len(actual) == len(expected)
    if (.not. check_trace) then
      case_detail = 'Expected events ' // show_bytes(expected) // ', got ' // show_bytes(actual)
    end if
  end function check_trace

  logical function compare_trace (input, partition, reference, valid, context, options)
    character(*), intent(in) :: input, reference, context
    integer, intent(in) :: partition(:)
    logical, intent(in) :: valid
    integer, intent(in), optional :: options
    character(:), allocatable :: trace

    call partition_trace(input, partition, trace, valid, options)
    compare_trace = .false.
    if (.not. allocated(case_detail)) compare_trace = check_trace(trace, reference)
    if (.not. compare_trace) case_detail = context // ': ' // case_detail
  end function compare_trace

  subroutine partition_trace (input, sizes, trace, valid, options)
    character(*), intent(in) :: input
    integer, intent(in) :: sizes(:)
    character(:), allocatable, intent(out) :: trace
    logical, intent(in) :: valid
    integer, intent(in), optional :: options
    type(fyajl_parser) :: parser
    type(recorder), target :: callbacks
    integer :: stat
    integer :: i, start, finish

    callbacks%trace = ''
    if (present(options)) then
      call parser%init(callbacks, options, stat)
      if (.not. check_ok(parser, stat)) return
    else
      call parser%init(callbacks)
    end if

    stat = FYAJL_STATUS_OK
    start = 1
    do i = 1, size(sizes)
      finish = start + sizes(i) - 1
      call parser%parse_buffer(input(start:finish), stat)
      if (stat /= FYAJL_STATUS_OK) exit
      if (.not. check(parser%bytes_consumed() == sizes(i), 'Expected ' // decimal(sizes(i)) // &
                 ' consumed bytes, got ' // decimal(parser%bytes_consumed()))) return
      start = finish + 1
    end do
    if (stat == FYAJL_STATUS_OK) call parser%complete_parse(stat)

    if (valid) then
      if (.not. check_ok(parser, stat)) return
    else
      if (.not. check(stat == FYAJL_STATUS_ERROR, &
        'Expected a parser error, got status ' // decimal(stat))) return
    end if
    trace = callbacks%trace
  end subroutine partition_trace

  subroutine status_tests ()
    integer, parameter :: codes(*) = [FYAJL_STATUS_OK, FYAJL_STATUS_CLIENT_CANCELED, &
        FYAJL_STATUS_ERROR, FYAJL_STATUS_DONE, FYAJL_STATUS_NO_DOCUMENT]
    integer, parameter :: consumed(*) = [1, 2, 5, 8, 9, 14, 15]
    integer, parameter :: starts(*) = [1, 2, 3, 7, 9, 11, 15]
    integer :: i

    if (any(codes /= [0, 1, 2, 3, 4])) case_detail = 'Incorrect integer status codes'
    call report_case('status / integer codes')
    call reject_uninitialized()
    call report_case('lifecycle / parse before initialization')
    do i = 1, size(consumed)
      call cancel_at_event(i, consumed(i), starts(i))
      call report_case('lifecycle / cancel at callback ' // decimal(i))
    end do
    call cancel_at_completion()
    call report_case('lifecycle / cancel during completion')
    call cancel_without_explanation()
    call report_case('lifecycle / blank cancellation message and parser reset')
    call reset_options()
    call report_case('options / copy the mask and restore strict defaults with zero')
    call unsupported_option()
    call report_case('options / reject a mask with an unsupported bit')
    call interleave_and_copy()
    call report_case('lifecycle / interleaved parsers, assignment, and repeated completion')
  end subroutine status_tests

  subroutine reject_uninitialized ()
    type(fyajl_parser) :: parser
    integer :: stat

    call parser%parse_buffer('', stat)
    if (.not. check(stat == FYAJL_STATUS_ERROR, 'Uninitialized parser accepted input')) return
    if (.not. check(parser%get_error() == 'Parser error: Initialize the parser before supplying input', &
        parser%get_error())) return
  end subroutine reject_uninitialized

  subroutine cancel_at_event (event, consumed, start)
    integer, intent(in) :: event, consumed, start
    type(fyajl_parser) :: parser
    integer :: stat
    type(recorder), target :: callbacks
    character(*), parameter :: input = '[{"x":42},null]'
    character(:), allocatable :: location, message

    callbacks%trace = ''
    callbacks%stop_at = event
    call parser%init(callbacks)
    call parser%parse_buffer(input, stat)
    if (.not. check(stat == FYAJL_STATUS_CLIENT_CANCELED, 'Callback cancellation status')) return
    if (.not. check(parser%bytes_consumed() == consumed, 'Incorrect cancellation byte count')) return
    if (.not. check(callbacks%events == event, 'Extra event after callback canceled')) return
    call parser%complete_parse(stat)
    if (.not. check(stat == FYAJL_STATUS_CLIENT_CANCELED .and. callbacks%events == event, 'Canceled completion')) return
    call parser%parse_buffer('[]', stat)
    if (.not. check(stat == FYAJL_STATUS_CLIENT_CANCELED .and. callbacks%events == event, &
        'Canceled parser resumed')) return
    if (.not. check(parser%bytes_consumed() == 0, 'Canceled parser consumed bytes')) return
    location = decimal(start)
    message = parser%get_error()
    if (.not. check(message == 'Validation error (line 1, byte column ' // location // ', byte ' // location // ')' &
        // lf // input // lf // repeat(' ', start - 1) // '^ ' // trim(callbacks%rejection), message)) return
    if (.not. check(parser%get_error(verbose=.false.) == callbacks%rejection, 'Incorrect brief cancellation message')) return
  end subroutine cancel_at_event

  subroutine cancel_at_completion ()
    type(fyajl_parser) :: parser
    integer :: stat
    type(recorder), target :: callbacks

    callbacks%trace = ''
    callbacks%stop_at = 1
    call parser%init(callbacks)
    call parser%parse_buffer('42', stat)
    if (.not. check_ok(parser, stat)) return
    call parser%complete_parse(stat)
    if (.not. check(stat == FYAJL_STATUS_CLIENT_CANCELED .and. callbacks%events == 1, &
        'Cancellation at completion')) return
    if (.not. check(parser%bytes_consumed() == 2, 'Completion changed parse byte count')) return
    if (.not. check(parser%get_error() == 'Validation error (line 1, byte column 1, byte 1)' // lf // &
        '42' // lf // '^ ' // trim(callbacks%rejection), parser%get_error())) return
  end subroutine cancel_at_completion

  subroutine cancel_without_explanation ()
    type(fyajl_parser) :: parser
    integer :: stat
    type(recorder), target :: callbacks

    callbacks%trace = ''
    callbacks%stop_at = 1
    callbacks%rejection = ''
    call parser%init(callbacks)
    call parser%parse_buffer('{}', stat)
    if (.not. check(stat == FYAJL_STATUS_CLIENT_CANCELED, 'Blank callback message did not cancel parsing')) return
    if (.not. check(parser%get_error(verbose=.false.) == 'Client canceled parsing', parser%get_error())) return
    call parser%init(callbacks)
    if (.not. check(parser%get_error() == '', 'Parser initialization retained an old diagnostic')) return
    call parser%parse_buffer('{}', stat)
    if (.not. check_ok(parser, stat)) return
    call parser%complete_parse(stat)
    if (.not. check_ok(parser, stat)) return
  end subroutine cancel_without_explanation

  subroutine reset_options ()
    type(fyajl_parser) :: parser
    integer :: stat, flags
    type(recorder), target :: callbacks

    callbacks%trace = ''
    flags = ior(comments, stop_at_document)
    call parser%init(callbacks, options=flags, stat=stat)
    if (.not. check_ok(parser, stat)) return
    flags = 0
    call parser%parse_buffer('/*x*/[] tail', stat)
    if (.not. check(stat == FYAJL_STATUS_DONE, 'Changing the mask affected an initialized parser')) return
    if (.not. check(parser%bytes_consumed() == 7, 'The parser consumed bytes after the document')) return

    call parser%init(callbacks, flags, stat)
    if (.not. check_ok(parser, stat)) return
    call parser%parse_buffer('/*x*/[]', stat)
    if (.not. check(stat == FYAJL_STATUS_ERROR, 'A zero mask did not restore strict JSON')) return
  end subroutine reset_options

  subroutine unsupported_option ()
    type(fyajl_parser) :: parser
    integer :: stat
    integer, parameter :: unsupported_bit = ibset(0, bit_size(0) - 1)
    type(recorder), target :: callbacks

    callbacks%trace = ''
    call parser%init(callbacks, options=ior(comments, unsupported_bit), stat=stat)
    if (.not. check(stat == FYAJL_STATUS_ERROR, 'Initialization did not report invalid options')) return
    if (.not. check(parser%get_error() == 'Parser error: Unsupported parser option bits', parser%get_error())) return
    call parser%parse_buffer('[]', stat)
    if (.not. check(stat == FYAJL_STATUS_ERROR, 'Unsupported option bit was accepted')) return
    if (.not. check(parser%bytes_consumed() == 0 .and. callbacks%events == 0, 'Invalid options allowed input')) return
    call parser%complete_parse(stat)
    if (.not. check(stat == FYAJL_STATUS_ERROR, 'Completion lost the invalid options error')) return
    call parser%init(callbacks)
    call parser%parse_buffer('[]', stat)
    if (.not. check_ok(parser, stat)) return
    call parser%complete_parse(stat)
    if (.not. check_ok(parser, stat)) return
  end subroutine unsupported_option

  subroutine interleave_and_copy ()
    type(fyajl_parser) :: parser, other, copy
    integer :: stat
    type(recorder), target :: callbacks, separate

    callbacks%trace = ''
    separate%trace = ''
    call parser%init(callbacks)
    call other%init(separate)
    call parser%parse_buffer('[1', stat)
    if (.not. check_ok(parser, stat)) return
    call other%parse_buffer('true', stat)
    if (.not. check_ok(other, stat)) return
    copy = parser
    call parser%parse_buffer(']', stat)
    if (.not. check_ok(parser, stat)) return
    call other%complete_parse(stat)
    if (.not. check_ok(other, stat)) return
    call parser%complete_parse(stat)
    if (.not. check_ok(parser, stat)) return
    call parser%complete_parse(stat)
    if (.not. check_ok(parser, stat)) return
    call copy%parse_buffer('2]', stat)
    if (.not. check_ok(copy, stat)) return
    call copy%complete_parse(stat)
    if (.not. check_ok(copy, stat)) return
    if (.not. check(callbacks%trace == '[|I1|]|I12|]|', 'Parser assignment did not copy parsing state')) return
    if (.not. check(separate%trace == 'true|', 'Independent parser interfered with callbacks')) return
    call parser%parse_buffer('null', stat)
    if (.not. check(stat == FYAJL_STATUS_ERROR, 'Completed parser accepted another document')) return
  end subroutine interleave_and_copy

  subroutine document_boundary_tests ()

    call verify_partitions('documents / accept trailing whitespace through EOF', &
        '[]' // cr // lf // tab // ' ', '[|]|')
    call verify_partitions('documents / reject a second top-level value', '[] {}')
    call verify_partitions('documents / default mode rejects whitespace alone', tab // lf)
    call reject_trailing_input()
    call report_case('documents / reject first non-whitespace byte in a later chunk')

    call verify_document_end('documents / stop after an object', &
        ' {"x":[1,true]}', ' /*' // achar(0), '{|Kx|[|I1|true|]|}|')
    call verify_document_end('documents / stop after a string', '"x"', '"unfinished', 'Sx|')
    call verify_document_end('documents / stop after a literal', 'true', 'x', 'true|')
    call verify_document_end('documents / stop after an integer with the next byte unconsumed', &
        '42', ' [1]', 'I42|', needs_lookahead=.true.)
    call verify_document_end('documents / stop after a real before adjacent input', &
        '1.25e2', 'x', real_event(125.0_real64) // '|', needs_lookahead=.true.)
    call verify_document_end('documents / finish a bare number at EOF', '42', '', 'I42|', needs_lookahead=.true.)
    call verify_document_end('documents / stop at an exact buffer boundary', '[]', '', '[|]|')
    call verify_no_document('', '', stop_at_document)
    call report_case('documents / stop option reports no document on empty input')
    call verify_no_document(tab // ' ', cr // lf, stop_at_document)
    call report_case('documents / stop option reports no document on whitespace alone')
    call verify_no_document(tab, lf, ior(stop_at_document, comments))
    call report_case('documents / whitespace alone with comments enabled')
    call verify_no_document('/', '* block */ // line', ior(stop_at_document, comments))
    call report_case('documents / stop option reports no document on slash comments alone')
    call verify_no_document('! line' // lf, '! no newline', ior(stop_at_document, bang))
    call report_case('documents / stop option reports no document on bang comments alone')
    call verify_partitions('documents / stop option rejects disabled comments', '/* comment */', options=stop_at_document)
    call verify_partitions('documents / stop option rejects an unfinished block comment', &
        '/* unfinished', options=ior(stop_at_document, comments))
    call verify_partitions('documents / stop option rejects an incomplete array', '[1', options=stop_at_document)
    call verify_partitions('documents / stop option rejects an incomplete object', '{"x":', options=stop_at_document)
    call verify_partitions('documents / stop option rejects an incomplete string', '"abc', options=stop_at_document)
    call verify_partitions('documents / stop option requires delimiters inside an array', &
        '[truex]', options=stop_at_document)
    call verify_partitions('documents / stop option rejects invalid numbers inside an array', &
        '[42x]', options=stop_at_document)
    call verify_partitions('documents / stop option rejects an incomplete exponent', '1e+x', options=stop_at_document)

    call reset_stop_after_document()
    call report_case('documents / omit the mask to restore the default document mode')
    call cancel_at_document_end()
    call report_case('documents / callback cancellation takes precedence over DONE')
    call restart_at_document_boundary()
    call report_case('documents / reinitialize and parse the unconsumed tail')
  end subroutine document_boundary_tests

  subroutine verify_no_document (first, second, options)
    character(*), intent(in) :: first, second
    integer, intent(in) :: options
    type(fyajl_parser) :: parser
    type(recorder), target :: callbacks
    integer :: stat

    callbacks%trace = ''
    call parser%init(callbacks, options, stat)
    if (.not. check_ok(parser, stat)) return

    call parser%parse_buffer(first, stat)
    if (.not. check_ok(parser, stat)) return
    call parser%parse_buffer(second, stat)
    if (.not. check_ok(parser, stat)) return
    call parser%complete_parse(stat)
    if (.not. check(stat == FYAJL_STATUS_NO_DOCUMENT, 'Expected NO_DOCUMENT, got status ' // decimal(stat))) return
    if (.not. check(parser%bytes_consumed() == len(second), 'Completion changed the byte count')) return
    if (.not. check(callbacks%events == 0, 'A callback ran without a document')) return
    if (.not. check(parser%get_error() == '', 'Missing document returned a diagnostic in stop mode')) return
    call parser%complete_parse(stat)
    if (.not. check(stat == FYAJL_STATUS_NO_DOCUMENT, 'Repeated completion changed the status')) return
  end subroutine verify_no_document

  subroutine reject_trailing_input ()
    type(fyajl_parser) :: parser
    integer :: stat
    type(recorder), target :: callbacks
    character(:), allocatable :: message

    callbacks%trace = ''
    call parser%init(callbacks)
    call parser%parse_buffer('[]', stat)
    if (.not. check_ok(parser, stat)) return
    call parser%parse_buffer(' "unfinished', stat)
    if (.not. check(stat == FYAJL_STATUS_ERROR, 'Trailing input was not rejected immediately')) return
    if (.not. check(parser%bytes_consumed() == 1, 'The first non-whitespace byte was consumed')) return
    message = parser%get_error()
    if (.not. check(message == 'JSON syntax error (line 1, byte column 4, byte 4)' // lf // '[] "unfinished' // lf // &
        '   ^ Unexpected input after the top-level JSON value', message)) return
    if (.not. check_trace(callbacks%trace, '[|]|')) return
  end subroutine reject_trailing_input

  subroutine reset_stop_after_document ()
    type(fyajl_parser) :: parser
    integer :: stat
    type(recorder), target :: callbacks

    callbacks%trace = ''
    call parser%init(callbacks, stop_at_document, stat)
    if (.not. check_ok(parser, stat)) return
    call parser%parse_buffer('[]x', stat)
    if (.not. check(stat == FYAJL_STATUS_DONE, 'The parser did not stop after the document')) return
    call parser%init(callbacks)
    call parser%parse_buffer('[]x', stat)
    if (.not. check(stat == FYAJL_STATUS_ERROR, 'Reinitialization did not restore trailing input checks')) return
  end subroutine reset_stop_after_document

  subroutine cancel_at_document_end ()
    type(fyajl_parser) :: parser
    integer :: stat
    type(recorder), target :: callbacks

    callbacks%trace = ''
    callbacks%stop_at = 1
    call parser%init(callbacks, stop_at_document, stat)
    if (.not. check_ok(parser, stat)) return
    call parser%parse_buffer('truex', stat)
    if (.not. check(stat == FYAJL_STATUS_CLIENT_CANCELED, 'Callback cancellation at document end was lost')) return
    if (.not. check(parser%bytes_consumed() == 4, 'Cancellation consumed part of the suffix')) return
  end subroutine cancel_at_document_end

  subroutine verify_document_end (name, prefix, suffix, expected, needs_lookahead)
    character(*), intent(in) :: name, prefix, suffix, expected
    logical, intent(in), optional :: needs_lookahead
    integer :: split, boundary

    boundary = len(prefix)
    if (present(needs_lookahead)) then
      if (needs_lookahead) boundary = boundary + 1
    end if
    do split = 0, len(prefix) + len(suffix)
      call check_document_end(prefix, suffix, expected, split, boundary)
      if (allocated(case_detail)) then
        case_detail = 'Split after byte ' // decimal(split) // ': ' // case_detail
        exit
      end if
    end do
    call report_case(name)
  end subroutine verify_document_end

  subroutine check_document_end (prefix, suffix, expected, split, boundary)
    character(*), intent(in) :: prefix, suffix, expected
    integer, intent(in) :: split, boundary
    character(len(prefix)+len(suffix)) :: input
    type(fyajl_parser) :: parser
    integer :: stat, consumed
    type(recorder), target :: callbacks

    input = prefix // suffix
    callbacks%trace = ''
    call parser%init(callbacks, stop_at_document, stat)
    if (.not. check_ok(parser, stat)) return
    call parser%parse_buffer(input(:split), stat)
    if (.not. check(stat == merge(FYAJL_STATUS_DONE, FYAJL_STATUS_OK, split >= boundary), &
        'Wrong first-buffer status ' // decimal(stat))) return
    if (.not. check(parser%bytes_consumed() == min(split, len(prefix)), 'Wrong byte count in the first buffer')) return

    if (stat == FYAJL_STATUS_OK) then
      call parser%parse_buffer(input(split+1:), stat)
      if (.not. check(stat == merge(FYAJL_STATUS_DONE, FYAJL_STATUS_OK, len(input) >= boundary), &
          'Wrong second-buffer status ' // decimal(stat))) return
      if (.not. check(parser%bytes_consumed() == len(prefix) - split, 'Wrong byte count in the second buffer')) return
    end if

    consumed = parser%bytes_consumed()
    call parser%complete_parse(stat)
    if (.not. check(stat == FYAJL_STATUS_DONE, 'Completion did not report DONE')) return
    if (.not. check(parser%bytes_consumed() == consumed, 'Completion changed the byte count')) return
    if (.not. check_trace(callbacks%trace, expected)) return
  end subroutine check_document_end

  subroutine restart_at_document_boundary ()
    character(*), parameter :: next_document = '/* next */[1]'
    character(*), parameter :: input = '{} ' // lf // next_document // tab
    integer, parameter :: flags = ior(stop_at_document, comments)
    type(fyajl_parser) :: parser
    type(recorder), target :: first, second
    integer :: stat, consumed, next

    first%trace = ''
    second%trace = ''
    call parser%init(first, flags, stat)
    if (.not. check_ok(parser, stat)) return
    call parser%parse_buffer(input, stat)
    if (.not. check(stat == FYAJL_STATUS_DONE, 'The first document did not finish')) return
    if (.not. check_trace(first%trace, '{|}|')) return
    consumed = parser%bytes_consumed()
    if (.not. check(consumed == 2, 'The first parse consumed part of the tail')) return
    next = verify(input(consumed+1:), ' ' // tab // cr // lf)
    if (.not. check(next > 0, 'The tail is missing the next document')) return

    call parser%parse_buffer(input(consumed+next:), stat)
    if (.not. check(stat == FYAJL_STATUS_ERROR, 'The parser accepted another document before reinitialization')) return
    if (.not. check(parser%bytes_consumed() == 0 .and. first%events == 2, 'The completed parser consumed input')) return

    call parser%init(second, flags, stat)
    if (.not. check_ok(parser, stat)) return
    call parser%parse_buffer(input(consumed+next:), stat)
    if (.not. check(stat == FYAJL_STATUS_DONE, 'The second document did not finish')) return
    if (.not. check(parser%bytes_consumed() == len(next_document), 'Wrong byte count for the next document')) return
    if (.not. check_trace(second%trace, '[|I1|]|')) return
  end subroutine restart_at_document_boundary

  subroutine unit_tests ()
    integer, parameter :: stop_with_comments = iany([stop_at_document, comments, bang])
    character(:), allocatable :: long_text

    long_text = repeat('x', 10000)
    call verify_unit_input('unit / span chunks and parse the final short chunk', &
        '["' // long_text // '",42]', FYAJL_STATUS_OK, '[|S' // long_text // '|I42|]|')
    call verify_unit_input('unit / finish a number at a full buffer boundary', &
        repeat(' ', 4094) // '42', FYAJL_STATUS_OK, 'I42|')
    call verify_unit_input('unit / start at a caller-selected position', &
        'prefix' // repeat(' ', 4096) // '42', FYAJL_STATUS_OK, 'I42|', skip=6)
    call verify_unit_input('unit / start at the terminal position', '42', FYAJL_STATUS_NO_DOCUMENT, '', &
        stop_at_document, skip=2)
    call verify_unit_input('unit / finish a number at EOF', '42', FYAJL_STATUS_OK, 'I42|')
    call verify_unit_input('unit / accept trailing comments', '{}/* tail */', FYAJL_STATUS_OK, '{|}|', comments)
    call verify_unit_input('unit / reject a second value', '{} []', FYAJL_STATUS_ERROR, '{|}|')
    call verify_unit_input('unit / require a value in single-document mode', '', FYAJL_STATUS_ERROR, '')
    call verify_unit_input('unit / finish a final number in stop mode', '42', FYAJL_STATUS_DONE, 'I42|', stop_at_document)
    call verify_unit_input('unit / reject an incomplete value', '[1,', FYAJL_STATUS_ERROR, '[|I1|', stop_at_document)
    call verify_unit_input('unit / report no document on empty input', '', FYAJL_STATUS_NO_DOCUMENT, '', stop_at_document)
    call verify_unit_input('unit / report no document on comment-only input', &
        '/* a */ ! tail', FYAJL_STATUS_NO_DOCUMENT, '', stop_with_comments)

    call verify_unit_documents(.false., stop_with_comments)
    call report_case('unit / successive documents without a probe')
    call verify_unit_documents(.true., stop_with_comments)
    call report_case('unit / probe at the beginning and between documents')
    call verify_bad_probe()
    call report_case('unit / report an unterminated comment while probing')
    call verify_unit_connections()
    call verify_input_modes()
  end subroutine unit_tests

  subroutine open_test_unit (unit, input)
    integer, intent(out) :: unit
    character(*), intent(in) :: input

    open(newunit=unit, status='scratch', access='stream', form='unformatted')
    if (len(input) > 0) write(unit) input
    rewind(unit)
  end subroutine open_test_unit

  subroutine verify_unit_input (name, input, expected_status, expected_trace, options, skip)
    character(*), intent(in) :: name, input, expected_trace
    integer, intent(in) :: expected_status
    integer, intent(in), optional :: options, skip
    type(fyajl_parser) :: parser
    type(recorder), target :: callbacks
    integer :: unit, stat, char_units, end_position, file_size
    logical :: opened

    call open_test_unit(unit, input)
    if (present(skip)) then
      inquire(iolength=char_units) ' '
      read(unit, pos=1 + skip*char_units)
    end if
    callbacks%trace = ''
    if (present(options)) then
      call parser%init(callbacks, options, stat)
      if (.not. check_ok(parser, stat)) then
        close(unit)
        call report_case(name)
        return
      end if
    else
      call parser%init(callbacks)
    end if
    call parser%parse_unit(unit, stat)
    inquire(unit=unit, opened=opened)
    if (stat /= expected_status) then
      case_detail = 'Unexpected status ' // decimal(stat) // ' ' // parser%get_error()
    else if (callbacks%trace /= expected_trace) then
      case_detail = 'Unexpected callback trace.'
    else if (.not. opened) then
      case_detail = 'Parsing closed the input unit.'
    else if (stat == FYAJL_STATUS_OK .or. stat == FYAJL_STATUS_NO_DOCUMENT) then
      inquire(unit=unit, pos=end_position, size=file_size)
      if (end_position /= file_size + 1) case_detail = 'The unit did not reach the terminal position.'
    end if
    if (opened) close(unit)
    call report_case(name)
  end subroutine verify_unit_input

  subroutine verify_unit_documents (probe, options)
    logical, intent(in) :: probe
    integer, intent(in) :: options
    type(fyajl_parser) :: parser
    type(recorder), target :: callbacks
    integer :: unit, stat, read_position, next_position, char_units

    call open_test_unit(unit, '/* lead */42[1] ! separator' // lf // &
        '/*' // repeat('x', 10000) // '*/ true /* block */ // tail')
    callbacks%trace = ''
    call parser%init(callbacks, options, stat)
    documents: block
      if (.not. check_ok(parser, stat)) exit documents
      if (probe) then
        call parser%next_document(unit, stat)
        if (.not. check_ok(parser, stat)) exit documents
        if (.not. check(callbacks%events == 0, 'A callback ran during the first probe')) exit documents
        inquire(iolength=char_units) ' '
        inquire(unit=unit, pos=next_position)
        if (.not. check(next_position == 1 + len('/* lead */4')*char_units, &
            'The first probe read past the first character of the document')) exit documents
      end if

      call parser%parse_unit(unit, stat)
      if (.not. check(stat == FYAJL_STATUS_DONE, 'The integer did not finish')) exit documents
      if (.not. check_trace(callbacks%trace, 'I42|')) exit documents
      inquire(unit=unit, pos=read_position)

      if (probe) then
        call parser%next_document(unit, stat)
        if (.not. check_ok(parser, stat)) exit documents
        if (.not. check(callbacks%events == 1, 'A callback ran during a later probe')) exit documents
      end if
      callbacks%trace = ''
      call parser%parse_unit(unit, stat)
      if (.not. check(stat == FYAJL_STATUS_DONE, 'The array did not finish')) exit documents
      if (.not. check_trace(callbacks%trace, '[|I1|]|')) exit documents
      inquire(unit=unit, pos=next_position)
      if (.not. check(next_position == read_position, 'Parsing a buffered value advanced the unit')) exit documents

      if (probe) then
        call parser%next_document(unit, stat)
        if (.not. check_ok(parser, stat)) exit documents
        if (.not. check_trace(callbacks%trace, '[|I1|]|')) exit documents
      end if
      callbacks%trace = ''
      call parser%parse_unit(unit, stat)
      if (.not. check(stat == FYAJL_STATUS_DONE, 'The literal did not finish')) exit documents
      if (.not. check_trace(callbacks%trace, 'true|')) exit documents
      callbacks%trace = ''
      if (probe) then
        call parser%next_document(unit, stat)
      else
        call parser%parse_unit(unit, stat)
      end if
      if (.not. check(stat == FYAJL_STATUS_NO_DOCUMENT, 'Trailing comments did not end at EOF')) exit documents
      call parser%parse_unit(unit, stat)
      if (.not. check(stat == FYAJL_STATUS_NO_DOCUMENT, 'Cached EOF did not return NO_DOCUMENT')) exit documents
      if (.not. check_trace(callbacks%trace, '')) exit documents
    end block documents
    close(unit)
  end subroutine verify_unit_documents

  subroutine verify_bad_probe ()
    type(fyajl_parser) :: parser
    type(recorder), target :: callbacks
    integer :: unit, stat

    call open_test_unit(unit, '[]' // lf // '/* unfinished')
    callbacks%trace = ''
    call parser%init(callbacks, ior(stop_at_document, comments), stat)
    if (stat == FYAJL_STATUS_OK) call parser%parse_unit(unit, stat)
    if (.not. check(stat == FYAJL_STATUS_DONE, 'The first document did not finish')) then
      close(unit)
      return
    end if
    call parser%next_document(unit, stat)
    close(unit)
    if (.not. check(stat == FYAJL_STATUS_ERROR, 'Unfinished comment did not raise an error')) return
    if (.not. check(index(parser%get_error(), 'JSON syntax error (line 2,') == 1, parser%get_error())) return
    if (.not. check_trace(callbacks%trace, '[|]|')) return
  end subroutine verify_bad_probe

  subroutine verify_unit_connections ()
    type(fyajl_parser) :: parser
    type(recorder), target :: callbacks
    integer :: unit, stat

    call parser%init(callbacks)
    call parser%parse_unit(37, stat)
    call report_parser_error('unit / require an open unit', parser, stat, 'Input unit is not open')

    open(newunit=unit, status='scratch', access='stream', form='formatted')
    call parser%init(callbacks)
    call parser%parse_unit(unit, stat)
    close(unit)
    call report_parser_error('unit / reject formatted input', parser, stat, 'Input unit must have unformatted stream access')

    open(newunit=unit, status='scratch', access='sequential', form='unformatted')
    call parser%init(callbacks)
    call parser%parse_unit(unit, stat)
    close(unit)
    call report_parser_error('unit / reject sequential input', parser, stat, 'Input unit must have unformatted stream access')

    open(newunit=unit, status='scratch', access='stream', form='unformatted', action='write')
    call parser%init(callbacks)
    call parser%parse_unit(unit, stat)
    close(unit)
    call report_parser_error('unit / reject a write-only unit', parser, stat, 'Input unit is not open for reading')
  end subroutine verify_unit_connections

  subroutine report_parser_error (name, parser, stat, expected_message)
    character(*), intent(in) :: name, expected_message
    type(fyajl_parser), intent(in) :: parser
    integer, intent(in) :: stat

    if (stat /= FYAJL_STATUS_ERROR) then
      case_detail = 'Expected ERROR, got status ' // decimal(stat)
    else if (parser%get_error(.false.) /= expected_message) then
      case_detail = 'Unexpected diagnostic ' // parser%get_error()
    end if
    call report_case(name)
  end subroutine report_parser_error

  subroutine verify_input_modes ()
    type(fyajl_parser) :: parser
    type(recorder), target :: callbacks
    integer :: unit, other, stat
    character(*), parameter :: wrong_mode = 'Call init() before changing input methods'

    call open_test_unit(unit, '[]')
    call open_test_unit(other, '{}')
    callbacks%trace = ''
    call parser%init(callbacks, stop_at_document, stat)
    if (stat == FYAJL_STATUS_OK) call parser%next_document(unit, stat)
    if (stat == FYAJL_STATUS_OK) call parser%parse_buffer('true', stat)
    if (callbacks%events /= 0) case_detail = 'A callback ran during the mode switch.'
    call report_parser_error('input mode / reject a chunk after a unit probe', parser, stat, wrong_mode)

    call parser%init(callbacks)
    call parser%parse_buffer('', stat)
    if (stat == FYAJL_STATUS_OK) call parser%parse_unit(other, stat)
    if (callbacks%events /= 0) case_detail = 'A callback ran during the mode switch.'
    call report_parser_error('input mode / reject unit input after an empty chunk', parser, stat, wrong_mode)

    rewind(unit)
    call parser%init(callbacks, stop_at_document, stat)
    if (stat == FYAJL_STATUS_OK) call parser%parse_unit(unit, stat)
    if (stat == FYAJL_STATUS_DONE) call parser%complete_parse(stat)
    call report_parser_error('input mode / reject chunk completion after unit input', parser, stat, wrong_mode)

    rewind(unit)
    call parser%init(callbacks, stop_at_document, stat)
    if (stat == FYAJL_STATUS_OK) call parser%parse_unit(unit, stat)
    if (stat == FYAJL_STATUS_DONE) call parser%next_document(other, stat)
    call report_parser_error('input mode / require init before switching units', parser, stat, &
        'Call init() before changing input units')

    call parser%init(callbacks)
    call parser%next_document(other, stat)
    call report_parser_error('input mode / require stop mode for next_document', parser, stat, &
        'next_document() requires FYAJL_STOP_AFTER_DOCUMENT')

    call parser%init(callbacks)
    call parser%parse_buffer('', stat)
    if (stat == FYAJL_STATUS_OK) call parser%parse_string('[]', stat)
    call report_parser_error('input mode / reject a whole string after chunk input', parser, stat, wrong_mode)

    rewind(unit)
    call parser%init(callbacks)
    call parser%parse_unit(unit, stat)
    if (stat == FYAJL_STATUS_OK) call parser%parse_string('[]', stat)
    call report_parser_error('input mode / reject a whole string after unit input', parser, stat, wrong_mode)

    call parser%init(callbacks)
    call parser%parse_string('[]', stat)
    if (stat == FYAJL_STATUS_OK) call parser%complete_parse(stat)
    call report_parser_error('input mode / reject chunk completion after a whole string', parser, stat, wrong_mode)

    call parser%init(callbacks)
    call parser%parse_string('[]', stat)
    if (stat == FYAJL_STATUS_OK) call parser%parse_unit(unit=other, stat=stat)
    call report_parser_error('input mode / reject unit input after a whole string', parser, stat, wrong_mode)
    close(unit)
    close(other)
  end subroutine verify_input_modes

  subroutine string_tests ()
    type(fyajl_parser) :: parser
    type(recorder), target :: callbacks
    integer :: stat

    callbacks%trace = ''
    call parser%init(callbacks, options=comments, stat=stat)
    if (stat == FYAJL_STATUS_OK) call parser%parse_string(text='[] /* tail */', stat=stat)
    if (stat /= FYAJL_STATUS_OK) then
      case_detail = parser%get_error()
    else if (callbacks%trace /= '[|]|') then
      case_detail = 'Unexpected callback trace.'
    end if
    call report_case('string / accept enabled comments')

    callbacks%trace = ''
    call parser%init(callbacks)
    call parser%parse_string('42', stat)
    if (stat /= FYAJL_STATUS_OK) then
      case_detail = parser%get_error()
    else if (callbacks%trace /= 'I42|') then
      case_detail = 'The final number did not reach its callback.'
    end if
    call report_case('string / finish a number at EOF')

    call parser%init(callbacks)
    call parser%parse_string('', stat)
    call report_parser_error('string / require a value', parser, stat, 'Expected a JSON value before end of input')

    callbacks%trace = ''
    call parser%init(callbacks)
    call parser%parse_string('[] {}', stat)
    if (callbacks%trace /= '[|]|') case_detail = 'Unexpected callback trace.'
    call report_parser_error('string / reject a second value', parser, stat, 'Unexpected input after the top-level JSON value')

    callbacks%trace = ''
    call parser%init(callbacks, stop_at_document, stat)
    if (stat == FYAJL_STATUS_OK) call parser%parse_string('[]', stat)
    if (callbacks%trace /= '') case_detail = 'A callback ran with the stop option enabled.'
    call report_parser_error('string / reject the stop option before parsing', parser, stat, &
        'parse_string() requires FYAJL_STOP_AFTER_DOCUMENT to be disabled')

    callbacks%stop_at = callbacks%events + 1
    call parser%init(callbacks)
    call parser%parse_string('42', stat)
    if (stat /= FYAJL_STATUS_CLIENT_CANCELED .or. parser%get_error(.false.) /= callbacks%rejection) then
      case_detail = 'The EOF callback did not report cancellation.'
    end if
    call report_case('string / preserve cancellation at EOF')
  end subroutine string_tests

  subroutine unicode_tests ()

    character(*), parameter :: u = bs // 'u'
    character(*), parameter :: e_acute = char(195) // char(169), euro = char(226) // char(130) // char(172), &
        clef = char(240) // char(157) // char(132) // char(158)
    character(*), parameter :: first_three_bytes = char(224) // char(160) // char(128), &
        first_four_bytes = char(240) // char(144) // char(128) // char(128), &
        last_four_bytes = char(244) // char(143) // char(191) // char(191)
    integer, parameter :: unchecked = FYAJL_DONT_VALIDATE_STRINGS
    character(6), parameter :: bad_utf8(*) = [character(6) :: &
        '"' // char(128) // '"', &                                 ! stray continuation
        '"' // char(192) // char(128) // '"', &                    ! overlong two-byte sequence
        '"' // char(224) // char(159) // char(191) // '"', &       ! overlong three-byte sequence
        '"' // char(237) // char(160) // char(128) // '"', &       ! encoded surrogate
        '"' // char(240) // char(143) // char(191) // char(191) // '"', &  ! overlong four-byte sequence
        '"' // char(244) // char(144) // char(128) // char(128) // '"', &  ! above U+10FFFF
        '"' // char(245) // char(128) // char(128) // char(128) // '"', &  ! invalid leading byte
        '"' // char(226) // char(130) // '"', &                    ! closing quote instead of continuation
        '"' // char(194) // 'x"']                                  ! ASCII instead of continuation
    integer :: i

    call verify_partitions('unicode / escaped ASCII and embedded zero', &
        '"' // u // '0041' // u // '0000B"', 'SA' // achar(0) // 'B|')
    call verify_partitions('unicode / decode escapes in keys and values and combine surrogates', &
        '{"' // u // '00e9":"' // u // '20AC' // u // 'D834' // u // 'dD1e"}', &
        '{|K' // e_acute // '|S' // euro // clef // '|}|')
    call verify_partitions('unicode / escaped UTF-8 boundaries', &
        '"' // u // '0800' // u // 'D800' // u // 'DC00' // u // 'DBFF' // u // 'DFFF"', &
        'S' // first_three_bytes // first_four_bytes // last_four_bytes // '|')
    call verify_partitions('unicode / literal UTF-8 in keys and values', &
        '{"' // e_acute // '":"' // euro // clef // '"}', '{|K' // e_acute // '|S' // euro // clef // '|}|')
    call verify_partitions('unicode / literal UTF-8 boundaries', &
        '"' // first_three_bytes // first_four_bytes // last_four_bytes // '"', &
        'S' // first_three_bytes // first_four_bytes // last_four_bytes // '|')
    call verify_partitions('unicode / surrogate pair across token buffer growth', &
        '"' // repeat('x', 127) // u // 'D834' // u // 'DD1E"', &
        'S' // repeat('x', 127) // clef // '|')

    call verify_partitions('unicode / invalid hexadecimal digit', '"' // u // '12x4"')
    call verify_partitions('unicode / quote in a short escape', '"' // u // '123"')
    call verify_partitions('unicode / unchecked string rejects a short escape', &
        '"' // u // '123', options=unchecked)
    call verify_partitions('unicode / missing low surrogate', '"' // u // 'D800"')
    call verify_partitions('unicode / reject an unpaired high surrogate at EOF', '"' // u // 'D800')
    call verify_partitions('unicode / reject an unfinished surrogate escape at EOF', '"' // u // 'D800' // bs)
    call verify_partitions('unicode / ordinary escape instead of a low surrogate', '"' // u // 'D800' // bs // 'n"')
    call verify_partitions('unicode / non-surrogate after a high surrogate', '"' // u // 'D800' // u // '0041"')
    call verify_partitions('unicode / two high surrogates', '"' // u // 'D800' // u // 'D800"')
    call verify_partitions('unicode / validation option rejects a lone low surrogate', &
        '"' // u // 'DC00"', options=unchecked)
    call verify_partitions('unicode / validation option rejects an unescaped zero', &
        '"' // achar(0) // '"', options=unchecked)

    do i = 1, size(bad_utf8)
      call verify_partitions('unicode / reject malformed UTF-8 ' // show_bytes(trim(bad_utf8(i))), trim(bad_utf8(i)))
    end do
    call verify_partitions('unicode / escape instead of a UTF-8 continuation byte', '"' // char(194) // bs // 'n"')
    call verify_partitions('unicode / reject incomplete UTF-8 at EOF', '"' // char(226) // char(130))
    call verify_partitions('unicode / unchecked string still requires a closing quote', &
        '"' // char(226) // char(130), options=unchecked)
    call verify_partitions('unicode / unchecked string preserves raw bytes and decodes escapes', &
        '"' // char(255) // u // '0041"', 'S' // char(255) // 'A|', unchecked)
    call verify_partitions('unicode / invalid UTF-8 in an object key', '{"' // char(255) // '":null}')
    call verify_partitions('unicode / unchecked object key preserves invalid UTF-8', &
        '{"' // char(255) // '":null}', '{|K' // char(255) // '|null|}|', unchecked)

    call reenable_utf8()
    call report_case('unicode / re-enable UTF-8 validation')
  end subroutine unicode_tests

  subroutine reenable_utf8 ()
    type(fyajl_parser) :: parser
    integer :: stat
    type(recorder), target :: callbacks
    integer, parameter :: unchecked = FYAJL_DONT_VALIDATE_STRINGS

    callbacks%trace = ''
    call parser%init(callbacks, unchecked, stat)
    if (.not. check_ok(parser, stat)) return
    call parser%parse_buffer('"' // char(255) // '"', stat)
    if (.not. check_ok(parser, stat)) return
    call parser%complete_parse(stat)
    if (.not. check_ok(parser, stat)) return
    call parser%init(callbacks)
    call parser%parse_buffer('"' // char(255) // '"', stat)
    if (.not. check(stat == FYAJL_STATUS_ERROR, 'Reinitialization did not restore UTF-8 validation')) return
  end subroutine reenable_utf8

  subroutine diagnostic_tests ()

    call diagnostic_crlf()
    call report_case('diagnostics / cross-buffer CRLF, caret, and brief diagnostics')
    call diagnostic_eof()
    call report_case('diagnostics / caret at end of input')
    call diagnostic_grammar()
    call report_case('diagnostics / caret on a trailing comma')
    call diagnostic_control()
    call report_case('diagnostics / escape an unescaped zero in the excerpt')
    call diagnostic_escape()
    call report_case('diagnostics / malformed Unicode escape across buffers')
    call diagnostic_utf8()
    call report_case('diagnostics / invalid UTF-8 continuation across buffers')
    call diagnostic_utf8_width()
    call report_case('diagnostics / display width of accents across buffers')
    call diagnostic_utf8_clip_left()
    call report_case('diagnostics / left clipping preserves whole accented letters')
    call diagnostic_utf8_clip_right()
    call report_case('diagnostics / right clipping preserves whole accented letters')
    call diagnostic_history()
    call report_case('diagnostics / token start retained for parser errors')
    call diagnostic_split_rejection()
    call report_case('diagnostics / validation error across chunks')
    call diagnostic_long_rejection()
    call report_case('diagnostics / token start retained and left context shortened')
  end subroutine diagnostic_tests

  subroutine diagnostic_crlf ()
    type(fyajl_parser) :: parser
    integer :: stat
    type(recorder), target :: callbacks
    character(:), allocatable :: message

    callbacks%trace = ''
    call parser%init(callbacks)
    call parser%parse_buffer('{' // cr, stat)
    if (.not. check_ok(parser, stat)) return
    call parser%parse_buffer(lf // tab // '"a":[1,2, f', stat)
    if (.not. check_ok(parser, stat)) return
    call parser%parse_buffer('oo, 3]}', stat)
    if (.not. check(stat == FYAJL_STATUS_ERROR, 'Malformed literal accepted')) return
    message = parser%get_error()
    if (.not. check(index(message, '(line 2, byte column 12, byte 15)') > 0, message)) return
    if (.not. check(index(message, lf // bs // 't"a":[1,2, foo, 3]}' // lf // repeat(' ', 12) // '^') > 0, message)) return
    if (.not. check(index(parser%get_error(verbose=.false.), lf) == 0, 'Brief diagnostic showed an excerpt')) return
  end subroutine diagnostic_crlf

  subroutine diagnostic_eof ()
    type(fyajl_parser) :: parser
    integer :: stat
    type(recorder), target :: callbacks
    character(:), allocatable :: message

    callbacks%trace = ''
    call parser%init(callbacks)
    call parser%parse_buffer('[1,', stat)
    if (.not. check_ok(parser, stat)) return
    call parser%complete_parse(stat)
    if (.not. check(stat == FYAJL_STATUS_ERROR, 'Truncated array accepted')) return
    message = parser%get_error()
    if (.not. check(message == 'JSON syntax error (line 1, byte column 4, byte 4)' // lf // '[1,' // lf // &
        '   ^ End of input. Expected a JSON value', message)) return
  end subroutine diagnostic_eof

  subroutine diagnostic_grammar ()
    type(fyajl_parser) :: parser
    integer :: stat
    type(recorder), target :: callbacks
    character(:), allocatable :: message

    callbacks%trace = ''
    call parser%init(callbacks)
    call parser%parse_buffer('[1,]', stat)
    if (.not. check(stat == FYAJL_STATUS_ERROR, 'Trailing comma accepted by default')) return
    message = parser%get_error()
    if (.not. check(message == 'JSON syntax error (line 1, byte column 4, byte 4)' // lf // '[1,]' // lf // &
        '   ^ Expected a JSON value', message)) return
  end subroutine diagnostic_grammar

  subroutine diagnostic_control ()
    type(fyajl_parser) :: parser
    integer :: stat
    type(recorder), target :: callbacks
    character(:), allocatable :: message

    callbacks%trace = ''
    call parser%init(callbacks)
    call parser%parse_buffer('"' // achar(0) // '"', stat)
    if (.not. check(stat == FYAJL_STATUS_ERROR, 'Unescaped zero byte accepted')) return
    message = parser%get_error()
    if (.not. check(index(message, lf // '"' // bs // 'x00"' // lf // ' ^') > 0, message)) return
  end subroutine diagnostic_control

  subroutine diagnostic_escape ()
    type(fyajl_parser) :: parser
    integer :: stat
    type(recorder), target :: callbacks
    character(:), allocatable :: message

    callbacks%trace = ''
    call parser%init(callbacks)
    call parser%parse_buffer('"' // bs // 'u12', stat)
    if (.not. check_ok(parser, stat)) return
    call parser%parse_buffer('x4"', stat)
    if (.not. check(stat == FYAJL_STATUS_ERROR, 'Malformed Unicode escape accepted')) return
    message = parser%get_error()
    if (.not. check(index(message, 'hexadecimal digit') > 0 .and. index(message, ', byte 6)') > 0, message)) return
    if (.not. check(parser%bytes_consumed() == 0, 'Consumed an invalid hexadecimal digit')) return
  end subroutine diagnostic_escape

  subroutine diagnostic_utf8 ()
    type(fyajl_parser) :: parser
    integer :: stat
    type(recorder), target :: callbacks
    character(:), allocatable :: message

    callbacks%trace = ''
    call parser%init(callbacks)
    call parser%parse_buffer('"' // char(224), stat)
    if (.not. check_ok(parser, stat)) return
    call parser%parse_buffer(char(159) // char(191) // '"', stat)
    if (.not. check(stat == FYAJL_STATUS_ERROR, 'Overlong UTF-8 accepted across buffers')) return
    message = parser%get_error()
    if (.not. check(message == 'JSON syntax error (line 1, byte column 3, byte 3)' // lf // &
        '"' // bs // 'xE0' // bs // 'x9F' // bs // 'xBF"' // lf // &
        '     ^ Invalid UTF-8 continuation byte in JSON string', message)) return
    if (.not. check(parser%bytes_consumed() == 0, 'Consumed an invalid UTF-8 continuation byte')) return
  end subroutine diagnostic_utf8

  subroutine diagnostic_utf8_width ()
    type(fyajl_parser) :: parser
    integer :: stat
    type(recorder), target :: callbacks
    character(*), parameter :: first = '["' // achar(195) // achar(169) // '","e' // achar(204)
    character(*), parameter :: second = achar(129) // '",0]'
    character(:), allocatable :: message

    callbacks%trace = ''
    callbacks%stop_at = 4
    call parser%init(callbacks)
    call parser%parse_buffer(first, stat)
    if (.not. check_ok(parser, stat)) return
    call parser%parse_buffer(second, stat)
    if (.not. check(stat == FYAJL_STATUS_CLIENT_CANCELED, 'Number callback did not cancel parsing')) return
    message = parser%get_error()
    if (.not. check(message == 'Validation error (line 1, byte column 13, byte 13)' // lf // first // second // &
        lf // repeat(' ', 9) // '^ ' // trim(callbacks%rejection), message)) return
  end subroutine diagnostic_utf8_width

  subroutine diagnostic_utf8_clip_left ()
    type(fyajl_parser) :: parser
    integer :: stat
    type(recorder), target :: callbacks
    character(*), parameter :: source_tail = repeat('x', 30) // '",]'
    character(:), allocatable :: message

    callbacks%trace = ''
    call parser%init(callbacks)
    call parser%parse_buffer('["e' // achar(204) // achar(129) // source_tail, stat)
    if (.not. check(stat == FYAJL_STATUS_ERROR, 'Trailing comma accepted by default')) return
    message = parser%get_error()
    if (.not. check(message == 'JSON syntax error (line 1, byte column 38, byte 38)' // lf // '...' // source_tail // &
        lf // repeat(' ', 35) // '^ Expected a JSON value', message)) return
  end subroutine diagnostic_utf8_clip_left

  subroutine diagnostic_utf8_clip_right ()
    type(fyajl_parser) :: parser
    integer :: stat
    type(recorder), target :: callbacks
    character(*), parameter :: prefix = '"' // repeat('x', 62)
    character(3), parameter :: accents(*) = [character(3) :: achar(195) // achar(169), 'e' // achar(204) // achar(129)]
    character(:), allocatable :: message
    integer :: i

    do i = 1, size(accents)
      callbacks%trace = ''
      callbacks%events = 0
      callbacks%stop_at = 1
      call parser%init(callbacks)
      call parser%parse_buffer(prefix // trim(accents(i)) // repeat('x', 128), stat)
      if (.not. check_ok(parser, stat)) return
      call parser%parse_buffer('"', stat)
      if (.not. check(stat == FYAJL_STATUS_CLIENT_CANCELED, 'Long token was accepted')) return
      message = parser%get_error()
      if (.not. check(message == 'Validation error (line 1, byte column 1, byte 1)' // lf // prefix // '...' // &
          lf // '^ ' // trim(callbacks%rejection), message)) return
    end do
  end subroutine diagnostic_utf8_clip_right

  subroutine diagnostic_history ()
    type(fyajl_parser) :: parser
    integer :: stat
    type(recorder), target :: callbacks
    character(:), allocatable :: message

    callbacks%trace = ''
    call parser%init(callbacks)
    call parser%parse_buffer(repeat('9', 2048), stat)
    if (.not. check_ok(parser, stat)) return
    call parser%complete_parse(stat)
    if (.not. check(stat == FYAJL_STATUS_ERROR, 'Long overflowing integer accepted')) return
    message = parser%get_error()
    if (.not. check(message == 'Parser error (line 1, byte column 1, byte 1)' // lf // repeat('9', 64) // '...' // &
        lf // '^ Integer outside signed 64-bit range', message)) return
    if (.not. check(callbacks%events == 0, 'Out-of-range number reached a callback')) return
  end subroutine diagnostic_history

  subroutine diagnostic_split_rejection ()
    type(fyajl_parser) :: parser
    integer :: stat
    type(recorder), target :: callbacks
    character(:), allocatable :: message

    callbacks%trace = ''
    callbacks%stop_at = 3
    callbacks%rejection = 'max_steps must' // lf // 'be positive'
    call parser%init(callbacks)
    call parser%parse_buffer('{"max_steps": -', stat)
    if (.not. check_ok(parser, stat)) return
    call parser%parse_buffer(['1', '}'], stat)
    if (.not. check(stat == FYAJL_STATUS_CLIENT_CANCELED, 'Split token was accepted')) return
    if (.not. check(parser%bytes_consumed() == 1, 'Cancellation consumed the number delimiter')) return
    message = parser%get_error()
    if (.not. check(message == 'Validation error (line 1, byte column 15, byte 15)' // lf // '{"max_steps": -1}' // &
        lf // repeat(' ', 14) // '^ max_steps must be positive', message)) return
  end subroutine diagnostic_split_rejection

  subroutine diagnostic_long_rejection ()
    type(fyajl_parser) :: parser
    integer :: stat
    type(recorder), target :: callbacks
    character(:), allocatable :: message

    callbacks%trace = ''
    callbacks%stop_at = 1
    call parser%init(callbacks)
    call parser%parse_buffer(repeat(tab, 25) // '"' // repeat('x', 256), stat)
    if (.not. check_ok(parser, stat)) return
    call parser%parse_buffer('"', stat)
    if (.not. check(stat == FYAJL_STATUS_CLIENT_CANCELED, 'Long token was accepted')) return
    message = parser%get_error()
    if (.not. check(message == 'Validation error (line 1, byte column 26, byte 26)' // lf // &
        '...' // repeat(bs // 't', 16) // '"' // repeat('x', 63) // '...' // lf // &
        repeat(' ', 35) // '^ ' // trim(callbacks%rejection), message)) return
  end subroutine diagnostic_long_rejection

  subroutine buffer_and_depth_tests ()

    call array_buffer()
    call report_case('streaming / strided and empty arrays, then scalar input')
    call long_token()
    call report_case('streaming / long string survives token buffer growth')
    call max_depth()
    call report_case('limits / accept maximum nesting depth')
    call too_deep()
    call report_case('limits / reject excessive nesting depth')
  end subroutine buffer_and_depth_tests

  subroutine array_buffer ()
    type(fyajl_parser) :: parser
    integer :: stat
    type(recorder), target :: callbacks
    character :: buffer(6)

    callbacks%trace = ''
    call parser%init(callbacks)
    buffer = ['"', 'x', 'a', 'x', ' ', 'x']
    call parser%parse_buffer(buffer(::2), stat)
    if (.not. check_ok(parser, stat)) return
    buffer = 'x'
    call parser%parse_buffer(buffer(:0), stat)
    if (.not. check_ok(parser, stat)) return
    if (.not. check(parser%bytes_consumed() == 0, 'Empty array buffer consumed bytes')) return
    call parser%parse_buffer('"', stat)
    if (.not. check_ok(parser, stat)) return
    call parser%complete_parse(stat)
    if (.not. check_ok(parser, stat)) return
    if (.not. check(callbacks%trace == 'Sa |', 'Parser retained a reference to the input buffer')) return
  end subroutine array_buffer

  subroutine long_token ()
    type(fyajl_parser) :: parser
    integer :: stat
    type(recorder), target :: callbacks
    character(:), allocatable :: long_string

    callbacks%trace = ''
    call parser%init(callbacks)
    long_string = repeat('a ', 50000)
    call parser%parse_buffer('"' // long_string, stat)
    if (.not. check_ok(parser, stat)) return
    call parser%parse_buffer('"', stat)
    if (.not. check_ok(parser, stat)) return
    call parser%complete_parse(stat)
    if (.not. check_ok(parser, stat)) return
    if (.not. check(callbacks%trace == 'S' // long_string // '|', 'Long buffered string was corrupted')) return
  end subroutine long_token

  subroutine max_depth ()
    type(fyajl_parser) :: parser
    integer :: stat
    type(recorder), target :: callbacks

    callbacks%keep_trace = .false.
    call parser%init(callbacks)
    call parser%parse_buffer(repeat('[', 4096), stat)
    if (.not. check_ok(parser, stat)) return
    call parser%parse_buffer(repeat(']', 4096), stat)
    if (.not. check_ok(parser, stat)) return
    call parser%complete_parse(stat)
    if (.not. check_ok(parser, stat)) return
    if (.not. check(callbacks%events == 8192, 'Deep nesting lost events')) return
  end subroutine max_depth

  subroutine too_deep ()
    type(fyajl_parser) :: parser
    integer :: stat
    type(recorder), target :: callbacks

    callbacks%trace = ''
    call parser%init(callbacks)
    call parser%parse_buffer(repeat('[', 4097), stat)
    if (.not. check(stat == FYAJL_STATUS_ERROR, 'Parser accepted nesting past its depth limit')) return
    if (.not. check(index(parser%get_error(), 'nesting depth') > 0, 'Missing depth limit diagnostic')) return
  end subroutine too_deep

  subroutine restore_ieee_state (options)
    use, intrinsic :: ieee_arithmetic, only: ieee_down, ieee_round_type, ieee_support_rounding, &
        ieee_get_rounding_mode, ieee_set_rounding_mode, operator(==)
    use, intrinsic :: ieee_exceptions, only: ieee_status_type, ieee_get_status, ieee_set_status, ieee_inexact, &
        ieee_support_halting, ieee_get_halting_mode, ieee_set_halting_mode, ieee_get_flag, ieee_set_flag
    integer, intent(in) :: options
    type(fyajl_parser) :: parser
    integer :: stat
    type(recorder), target :: callbacks
    type(ieee_status_type) :: saved
    type(ieee_round_type) :: rounding
    logical :: halting, raised

    if (.not. ieee_support_halting(ieee_inexact)) then
      call skip_case('Compiler does not support halting on inexact')
      return
    end if

    if (.not. ieee_support_rounding(ieee_down, 0.0_real64)) then
      call skip_case('Compiler does not support downward IEEE rounding')
      return
    end if

    callbacks%trace = ''
    call parser%init(callbacks, options, stat)
    if (.not. check_ok(parser, stat)) return
    call ieee_get_status(saved)
    call ieee_set_rounding_mode(ieee_down)
    call ieee_set_flag(ieee_inexact, .false.)
    call ieee_set_halting_mode(ieee_inexact, .true.)

#ifdef LFORTRAN_ISSUE22341
    ! LFortran reports IEEE support even when the setters have no effect.
    ! https://github.com/lfortran/lfortran/issues/22341
    call ieee_get_rounding_mode(rounding)
    call ieee_get_halting_mode(ieee_inexact, halting)
    if (.not. (rounding == ieee_down .and. halting)) then
      call ieee_set_status(saved)
      call skip_case('Could not enable downward rounding and halting on inexact (LFortran #22341)')
      return
    end if
#endif

    call parser%parse_buffer('[0.1,-0.1]', stat)
    call ieee_get_rounding_mode(rounding)
    call ieee_get_halting_mode(ieee_inexact, halting)
    call ieee_get_flag(ieee_inexact, raised)
    call ieee_set_status(saved)

    if (.not. check_ok(parser, stat)) return
    if (.not. check_trace(callbacks%trace, '[|' // real_event(0.1_real64) // '|' // real_event(-0.1_real64) // '|]|')) return
    if (.not. check(rounding == ieee_down, 'Parser changed the caller rounding mode')) return
    if (.not. check(halting, 'Parser left inexact halting disabled')) return
    if (.not. check(.not. raised, 'Conversion left the inexact flag set')) return
    call parser%complete_parse(stat)
    if (.not. check_ok(parser, stat)) return
  end subroutine restore_ieee_state

  subroutine stream_test (blocks)
    integer, intent(in) :: blocks
    integer, parameter :: values_per_block = 128
    character(*), parameter :: chunk = repeat('0,', values_per_block)
    type(fyajl_parser) :: parser
    integer :: stat
    type(recorder), target :: callbacks
    integer :: i

    callbacks%keep_trace = .false.
    call parser%init(callbacks)
    call parser%parse_buffer('[', stat)
    if (.not. check_ok(parser, stat)) return
    do i = 1, blocks
      call parser%parse_buffer(chunk, stat)
      if (.not. check_ok(parser, stat)) return
    end do
    call parser%parse_buffer('0]', stat)
    if (.not. check_ok(parser, stat)) return
    call parser%complete_parse(stat)
    if (.not. check_ok(parser, stat)) return
    if (.not. check(callbacks%events == blocks*values_per_block + 3, 'Large stream lost events')) return
  end subroutine stream_test

end program native_parser_test
