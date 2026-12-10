!!
!! This example defines a derived type for a named probe and builds an
!! allocatable array of probes from a JSON array. The callbacks fill
!! one probe at a time and append it when its object closes. A duplicate
!! name is rejected as soon as its string value arrives.
!!
!! SPDX-License-Identifier: MIT
!!

module probe_config_reader

  use config_example, only: example_callbacks
  use yajl_fort, only: FYAJL_INTEGER_KIND, FYAJL_REAL_KIND, FYAJL_CONTINUE_PARSING
  implicit none
  private

  integer, parameter :: name_key = 1, x_key = 2

  type :: probe_config
    character(:), allocatable :: name
    real(FYAJL_REAL_KIND) :: x = 0
  end type

  type, extends(example_callbacks), public :: probe_config_callbacks
    type(probe_config), allocatable :: probes(:)
    type(probe_config) :: current
    logical :: in_probe = .false., have_x = .false.
    integer :: key = 0
  contains
    ! The probe configuration grammar uses the following parsing events.
    procedure :: start_array
    procedure :: end_array
    procedure :: start_map
    procedure :: end_map
    procedure :: map_key
    procedure :: string_value
    procedure :: integer_value
    procedure :: double_value
  end type

contains

  integer function start_array(this) result(code)
    class(probe_config_callbacks) :: this
    if (allocated(this%probes)) then
      code = this%reject('unexpected nested array in the probe list')
      return
    end if
    allocate(this%probes(0))
    code = FYAJL_CONTINUE_PARSING
  end function start_array

  integer function end_array(this) result(code)
    class(probe_config_callbacks) :: this
    code = FYAJL_CONTINUE_PARSING
  end function end_array

  integer function start_map(this) result(code)
    class(probe_config_callbacks) :: this
    if (.not. allocated(this%probes) .or. this%in_probe) then
      code = this%reject('each probe must be an object in the top-level array')
      return
    end if
    this%in_probe = .true.
    this%have_x = .false.
    this%key = 0
    if (allocated(this%current%name)) deallocate(this%current%name)
    code = FYAJL_CONTINUE_PARSING
  end function start_map

  integer function end_map(this) result(code)
    class(probe_config_callbacks) :: this
    if (.not. allocated(this%current%name) .or. .not. this%have_x) then
      code = this%reject('a probe requires both name and x')
      return
    end if
    ! Append only after this probe has been validated.
    this%probes = [this%probes, this%current]
    this%in_probe = .false.
    code = FYAJL_CONTINUE_PARSING
  end function end_map

  integer function map_key(this, value) result(code)
    class(probe_config_callbacks) :: this
    character(*), intent(in) :: value
    this%key = 0
    select case (value)
    case ('name')
      this%key = name_key
    case ('x')
      this%key = x_key
    end select
    if (this%key == 0) then
      code = this%reject('unknown probe field "' // value // '"')
      return
    end if
    if ((this%key == name_key .and. allocated(this%current%name)) .or. (this%key == x_key .and. this%have_x)) then
      code = this%reject('duplicate probe field "' // value // '"')
      return
    end if
    code = FYAJL_CONTINUE_PARSING
  end function map_key

  integer function string_value(this, value) result(code)
    class(probe_config_callbacks) :: this
    character(*), intent(in) :: value
    integer :: i
    if (.not. this%in_probe .or. this%key /= name_key) then
      code = this%reject('a string is only valid for a probe name')
      return
    end if
    if (len_trim(value) == 0) then
      code = this%reject('probe name must contain a nonblank character')
      return
    end if
    do i = 1, size(this%probes)
      if (this%probes(i)%name == value) then
        code = this%reject('duplicate probe name "' // value // '"')
        return
      end if
    end do
    this%current%name = value
    code = FYAJL_CONTINUE_PARSING
  end function string_value

  integer function integer_value(this, value) result(code)
    class(probe_config_callbacks) :: this
    integer(FYAJL_INTEGER_KIND), intent(in) :: value
    code = this%double_value(real(value, FYAJL_REAL_KIND))
  end function integer_value

  integer function double_value(this, value) result(code)
    class(probe_config_callbacks) :: this
    real(FYAJL_REAL_KIND), intent(in) :: value
    if (.not. this%in_probe .or. this%key /= x_key) then
      code = this%reject('a number is only valid for a probe position x')
      return
    end if
    this%current%x = value
    this%have_x = .true.
    code = FYAJL_CONTINUE_PARSING
  end function double_value

end module probe_config_reader

program probe_config_example

  use config_example, only: read_config
  use probe_config_reader, only: probe_config_callbacks
  implicit none

  type(probe_config_callbacks), target :: callbacks
  integer :: i

  call read_config('probe-config', callbacks)
  do i = 1, size(callbacks%probes)
    write(*,'(a,a,es12.5)') callbacks%probes(i)%name, ' x = ', callbacks%probes(i)%x
  end do

end program probe_config_example
