!!
!! Shared callbacks and file input for the configuration examples.
!! READ_CONFIG fills chunks with one-character reads so a read that
!! encounters EOF leaves the earlier bytes available to the parser.
!! It prints the parser diagnostic for syntax errors and callback rejections.
!!
!! SPDX-License-Identifier: MIT
!!

module config_example

  use, intrinsic :: iso_fortran_env, only: error_unit, iostat_end
  use fyajl_parser_type
  implicit none
  private
  public :: example_callbacks, read_config

  ! Each example overrides the callbacks for the events its grammar allows.
  type, extends(fyajl_callbacks) :: example_callbacks
  contains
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

  subroutine unexpected_object(this, message)
    class(example_callbacks) :: this
    character(:), allocatable, intent(out) :: message
    message = 'unexpected object'
  end subroutine unexpected_object

  subroutine unexpected_array(this, message)
    class(example_callbacks) :: this
    character(:), allocatable, intent(out) :: message
    message = 'unexpected array'
  end subroutine unexpected_array

  subroutine unexpected_key(this, value, message)
    class(example_callbacks) :: this
    character(*), intent(in) :: value
    character(:), allocatable, intent(out) :: message
    message = 'unexpected key'
  end subroutine unexpected_key

  subroutine unexpected_null(this, message)
    class(example_callbacks) :: this
    character(:), allocatable, intent(out) :: message
    message = 'unexpected null value'
  end subroutine unexpected_null

  subroutine unexpected_logical(this, value, message)
    class(example_callbacks) :: this
    logical, intent(in) :: value
    character(:), allocatable, intent(out) :: message
    message = 'unexpected logical value'
  end subroutine unexpected_logical

  subroutine unexpected_integer(this, value, message)
    class(example_callbacks) :: this
    integer(FYAJL_INTEGER_KIND), intent(in) :: value
    character(:), allocatable, intent(out) :: message
    message = 'unexpected integer'
  end subroutine unexpected_integer

  subroutine unexpected_real(this, value, message)
    class(example_callbacks) :: this
    real(FYAJL_REAL_KIND), intent(in) :: value
    character(:), allocatable, intent(out) :: message
    message = 'unexpected real number'
  end subroutine unexpected_real

  subroutine unexpected_string(this, value, message)
    class(example_callbacks) :: this
    character(*), intent(in) :: value
    character(:), allocatable, intent(out) :: message
    message = 'unexpected string'
  end subroutine unexpected_string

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
      stop 1
    end if

  end subroutine read_config

end module config_example
