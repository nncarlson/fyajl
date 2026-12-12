!!
!! This example defines a derived type for a named probe and builds an
!! allocatable array of probes from a JSON array. The callbacks fill
!! one probe at a time and append it when its object closes. A duplicate
!! name is rejected as soon as its string value arrives.
!!
!! SPDX-License-Identifier: MIT
!!

module probe_config_reader

  use, intrinsic :: iso_fortran_env, only: int64, real64
  use config_example, only: example_callbacks
  implicit none
  private

  integer, parameter :: name_key = 1, x_key = 2

  type :: probe_config
    character(:), allocatable :: name
    real(real64) :: x = 0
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
    procedure :: start_object
    procedure :: end_object
    procedure :: member_name
    procedure :: string_value
    procedure :: integer_value
    procedure :: real_value
  end type

contains

  subroutine start_array(this, message)
    class(probe_config_callbacks), intent(inout) :: this
    character(:), allocatable, intent(out) :: message
    if (allocated(this%probes)) then
      message = 'unexpected nested array in the probe list'
      return
    end if
    allocate(this%probes(0))
  end subroutine start_array

  subroutine end_array(this, message)
    class(probe_config_callbacks), intent(inout) :: this
    character(:), allocatable, intent(out) :: message
  end subroutine end_array

  subroutine start_object(this, message)
    class(probe_config_callbacks), intent(inout) :: this
    character(:), allocatable, intent(out) :: message
    if (.not. allocated(this%probes) .or. this%in_probe) then
      message = 'each probe must be an object in the top-level array'
      return
    end if
    this%in_probe = .true.
    this%have_x = .false.
    this%key = 0
    if (allocated(this%current%name)) deallocate(this%current%name)
  end subroutine start_object

  subroutine end_object(this, message)
    class(probe_config_callbacks), intent(inout) :: this
    character(:), allocatable, intent(out) :: message
    if (.not. allocated(this%current%name) .or. .not. this%have_x) then
      message = 'a probe requires both name and x'
      return
    end if
    ! Append only after this probe has been validated.
    this%probes = [this%probes, this%current]
    this%in_probe = .false.
  end subroutine end_object

  subroutine member_name(this, value, message)
    class(probe_config_callbacks), intent(inout) :: this
    character(*), intent(in) :: value
    character(:), allocatable, intent(out) :: message
    this%key = 0
    select case (value)
    case ('name')
      this%key = name_key
    case ('x')
      this%key = x_key
    end select
    if (this%key == 0) then
      message = 'unknown probe field'
      return
    end if
    if ((this%key == name_key .and. allocated(this%current%name)) .or. (this%key == x_key .and. this%have_x)) then
      message = 'duplicate probe field'
      return
    end if
  end subroutine member_name

  subroutine string_value(this, value, message)
    class(probe_config_callbacks), intent(inout) :: this
    character(*), intent(in) :: value
    character(:), allocatable, intent(out) :: message
    integer :: i
    if (.not. this%in_probe .or. this%key /= name_key) then
      message = 'a string is only valid for a probe name'
      return
    end if
    if (len_trim(value) == 0) then
      message = 'probe name must contain a nonblank character'
      return
    end if
    do i = 1, size(this%probes)
      if (this%probes(i)%name == value) then
        message = 'duplicate probe name'
        return
      end if
    end do
    this%current%name = value
  end subroutine string_value

  subroutine integer_value(this, value, message)
    class(probe_config_callbacks), intent(inout) :: this
    integer(int64), intent(in) :: value
    character(:), allocatable, intent(out) :: message
    call this%real_value(real(value, real64), message)
  end subroutine integer_value

  subroutine real_value(this, value, message)
    class(probe_config_callbacks), intent(inout) :: this
    real(real64), intent(in) :: value
    character(:), allocatable, intent(out) :: message
    if (.not. this%in_probe .or. this%key /= x_key) then
      message = 'a number is only valid for a probe position x'
      return
    end if
    this%current%x = value
    this%have_x = .true.
  end subroutine real_value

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
