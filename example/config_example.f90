!!
!! Shared callbacks and file input for the configuration examples.
!! READ_CONFIG opens the input unit and prints the parser diagnostic on failure.
!!
!! SPDX-License-Identifier: MIT
!!

module config_example

  use, intrinsic :: iso_fortran_env, only: error_unit, int64, real64
  use fyajl_parser_type
  implicit none
  private
  public :: example_callbacks, read_config

  ! Each example overrides the callbacks for the events its grammar allows.
  type, extends(fyajl_callbacks) :: example_callbacks
  contains
    ! The required callbacks below reject every parsing event by default.
    procedure :: start_object => unexpected_object
    procedure :: end_object => unexpected_object
    procedure :: start_array => unexpected_array
    procedure :: end_array => unexpected_array
    procedure :: member_name => unexpected_key
    procedure :: null_value => unexpected_null
    procedure :: logical_value => unexpected_logical
    procedure :: integer_value => unexpected_integer
    procedure :: real_value => unexpected_real
    procedure :: string_value => unexpected_string
  end type example_callbacks

contains

  subroutine unexpected_object(this, message)
    class(example_callbacks), intent(inout) :: this
    character(:), allocatable, intent(out) :: message
    message = 'unexpected object'
  end subroutine unexpected_object

  subroutine unexpected_array(this, message)
    class(example_callbacks), intent(inout) :: this
    character(:), allocatable, intent(out) :: message
    message = 'unexpected array'
  end subroutine unexpected_array

  subroutine unexpected_key(this, value, message)
    class(example_callbacks), intent(inout) :: this
    character(*), intent(in) :: value
    character(:), allocatable, intent(out) :: message
    message = 'unexpected key'
  end subroutine unexpected_key

  subroutine unexpected_null(this, message)
    class(example_callbacks), intent(inout) :: this
    character(:), allocatable, intent(out) :: message
    message = 'unexpected null value'
  end subroutine unexpected_null

  subroutine unexpected_logical(this, value, message)
    class(example_callbacks), intent(inout) :: this
    logical, intent(in) :: value
    character(:), allocatable, intent(out) :: message
    message = 'unexpected logical value'
  end subroutine unexpected_logical

  subroutine unexpected_integer(this, value, message)
    class(example_callbacks), intent(inout) :: this
    integer(int64), intent(in) :: value
    character(:), allocatable, intent(out) :: message
    message = 'unexpected integer'
  end subroutine unexpected_integer

  subroutine unexpected_real(this, value, message)
    class(example_callbacks), intent(inout) :: this
    real(real64), intent(in) :: value
    character(:), allocatable, intent(out) :: message
    message = 'unexpected real number'
  end subroutine unexpected_real

  subroutine unexpected_string(this, value, message)
    class(example_callbacks), intent(inout) :: this
    character(*), intent(in) :: value
    character(:), allocatable, intent(out) :: message
    message = 'unexpected string'
  end subroutine unexpected_string

  subroutine read_config(program_name, callbacks)

    character(*), intent(in) :: program_name
    class(example_callbacks), target, intent(inout) :: callbacks

    type(fyajl_parser) :: parser
    integer :: stat
    character(:), allocatable :: filename
    character(256) :: iom
    integer :: arglen, lun, ios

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
    call parser%parse_unit(lun, stat)
    close(lun)

    if (stat /= FYAJL_STATUS_OK) then
      write(error_unit, '(a)') parser%get_error()
      stop 1
    end if

  end subroutine read_config

end module config_example
