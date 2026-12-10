!!
!! Shared callbacks and file input for the configuration examples.
!! READ_CONFIG fills chunks with one-character reads so a read that
!! encounters EOF leaves the earlier bytes available to the parser.
!! It reports parser diagnostics and any reason supplied by a callback.
!!
!! SPDX-License-Identifier: MIT
!!

module config_example

  use, intrinsic :: iso_fortran_env, only: error_unit, iostat_end
  use yajl_fort
  implicit none
  private
  public :: example_callbacks, read_config

  ! Each example overrides the callbacks for the events its grammar allows.
  type, extends(fyajl_callbacks) :: example_callbacks
    character(:), allocatable :: message
  contains
    procedure :: reject  ! convenience function for the examples
    ! The required callbacks below reject every parsing event by default.
    procedure :: start_map => unexpected_object
    procedure :: end_map => unexpected_object
    procedure :: start_array => unexpected_array
    procedure :: end_array => unexpected_array
    procedure :: map_key => unexpected_key
    procedure :: null_value => unexpected_null
    procedure :: logical_value => unexpected_logical
    procedure :: integer_value => unexpected_integer
    procedure :: double_value => unexpected_real
    procedure :: string_value => unexpected_string
  end type example_callbacks

contains

  integer function reject(this, message) result(code)
    class(example_callbacks) :: this
    character(*), intent(in) :: message
    this%message = message
    code = FYAJL_TERMINATE_PARSING
  end function reject

  integer function unexpected_object(this) result(code)
    class(example_callbacks) :: this
    code = this%reject('unexpected object')
  end function unexpected_object

  integer function unexpected_array(this) result(code)
    class(example_callbacks) :: this
    code = this%reject('unexpected array')
  end function unexpected_array

  integer function unexpected_key(this, value) result(code)
    class(example_callbacks) :: this
    character(*), intent(in) :: value
    code = this%reject('unexpected key "' // value // '"')
  end function unexpected_key

  integer function unexpected_null(this) result(code)
    class(example_callbacks) :: this
    code = this%reject('unexpected null value')
  end function unexpected_null

  integer function unexpected_logical(this, value) result(code)
    class(example_callbacks) :: this
    logical, intent(in) :: value
    code = this%reject('unexpected logical value')
  end function unexpected_logical

  integer function unexpected_integer(this, value) result(code)
    class(example_callbacks) :: this
    integer(FYAJL_INTEGER_KIND), intent(in) :: value
    code = this%reject('unexpected integer')
  end function unexpected_integer

  integer function unexpected_real(this, value) result(code)
    class(example_callbacks) :: this
    real(FYAJL_REAL_KIND), intent(in) :: value
    code = this%reject('unexpected real number')
  end function unexpected_real

  integer function unexpected_string(this, value) result(code)
    class(example_callbacks) :: this
    character(*), intent(in) :: value
    code = this%reject('unexpected string')
  end function unexpected_string

  subroutine read_config(program_name, callbacks)

    character(*), intent(in) :: program_name
    class(example_callbacks), target, intent(inout) :: callbacks

    type(fyajl_parser) :: parser
    type(fyajl_status) :: stat
    character(:), allocatable :: filename
    character(256) :: iom
    character :: buffer(64)
    integer :: arglen, lun, ios, n

    if (command_argument_count() /= 1) then
      write(error_unit, '(a)') 'usage: ' // program_name // ' input.json'
      stop 1
    end if
    call get_command_argument(1, length=arglen)
    allocate(character(arglen) :: filename)
    call get_command_argument(1, filename)
    open(newunit=lun, file=filename, status='old', action='read', access='stream', form='unformatted', &
         iostat=ios, iomsg=iom)
    if (ios /= 0) then
      write(error_unit, '(a)') trim(iom)
      error stop
    end if

    call parser%init(callbacks)
    do
      ! A read that encounters EOF leaves its input item undefined.
      ! Read one character at a time to preserve the successful bytes.
      n = 0
      do while (n < size(buffer))
        read(lun, iostat=ios, iomsg=iom) buffer(n+1)
        if (ios /= 0) exit
        n = n + 1
      end do
      if (ios /= 0 .and. ios /= iostat_end) then
        write(error_unit, '(a)') trim(iom)
        stop 1
      end if
      if (n > 0) then
        call parser%parse(buffer(:n), stat)
        if (stat /= FYAJL_STATUS_OK) exit
      end if
      if (ios == iostat_end) then
        call parser%complete_parse(stat)
        exit
      end if
    end do
    close(lun)

    if (stat /= FYAJL_STATUS_OK) then
      write(error_unit, '(a)') fyajl_get_error(parser)
      if (allocated(callbacks%message)) write(error_unit, '(a)') callbacks%message
      stop 1
    end if

  end subroutine read_config

end module config_example
