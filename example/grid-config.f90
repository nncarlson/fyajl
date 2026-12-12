!!
!! This example defines a derived type for grid dimensions and spacing
!! and fills a variable of that type from a JSON object. The array callbacks
!! delimit the cells field, whose dimensions go into a fixed-size array.
!! A third dimension is rejected as it arrives. Too few dimensions are
!! detected when the array closes.
!!
!! SPDX-License-Identifier: MIT
!!

module grid_config_reader

  use, intrinsic :: iso_fortran_env, only: int64, real64
  use config_example, only: example_callbacks
  implicit none
  private

  integer, parameter :: cells_key = 1, spacing_key = 2

  type :: grid_config
    integer(int64) :: cells(2) = 0
    real(real64) :: spacing = 0
  end type

  type, extends(example_callbacks), public :: grid_config_callbacks
    type(grid_config) :: config
    logical :: in_object = .false., in_cells = .false.
    logical :: seen(2) = .false.
    integer :: key = 0, ncells = 0
  contains
    ! The grid configuration grammar uses the following parsing events.
    procedure :: start_object
    procedure :: end_object
    procedure :: member_name
    procedure :: start_array
    procedure :: end_array
    procedure :: integer_value
    procedure :: real_value
  end type

contains

  subroutine start_object(this, message)
    class(grid_config_callbacks), intent(inout) :: this
    character(:), allocatable, intent(out) :: message
    if (this%in_object) then
      message = 'nested objects are not valid in a grid config'
      return
    end if
    this%in_object = .true.
  end subroutine start_object

  subroutine end_object(this, message)
    class(grid_config_callbacks), intent(inout) :: this
    character(:), allocatable, intent(out) :: message
    if (.not.all(this%seen)) then
      message = 'grid config requires cells and spacing'
      return
    end if
    this%in_object = .false.
  end subroutine end_object

  subroutine member_name(this, value, message)
    class(grid_config_callbacks), intent(inout) :: this
    character(*), intent(in) :: value
    character(:), allocatable, intent(out) :: message
    this%key = 0
    select case (value)
    case ('cells')
      this%key = cells_key
    case ('spacing')
      this%key = spacing_key
    end select
    if (this%key == 0) then
      message = 'unknown grid config field'
      return
    end if
    if (this%seen(this%key)) then
      message = 'duplicate grid config field'
      return
    end if
    this%seen(this%key) = .true.
  end subroutine member_name

  subroutine start_array(this, message)
    class(grid_config_callbacks), intent(inout) :: this
    character(:), allocatable, intent(out) :: message
    if (this%key /= cells_key .or. this%in_cells) then
      message = 'only the cells field can contain an array'
      return
    end if
    this%in_cells = .true.
  end subroutine start_array

  subroutine end_array(this, message)
    class(grid_config_callbacks), intent(inout) :: this
    character(:), allocatable, intent(out) :: message
    if (this%ncells /= size(this%config%cells)) then
      message = 'cells requires two dimensions'
      return
    end if
    this%in_cells = .false.
  end subroutine end_array

  subroutine integer_value(this, value, message)
    class(grid_config_callbacks), intent(inout) :: this
    integer(int64), intent(in) :: value
    character(:), allocatable, intent(out) :: message
    if (.not. this%in_cells) then
      call this%real_value(real(value, real64), message)
      return
    end if
    if (this%ncells == size(this%config%cells)) then
      message = 'cells accepts only two dimensions'
      return
    end if
    if (value <= 0) then
      message = 'each cell dimension must be positive'
      return
    end if
    this%ncells = this%ncells + 1
    this%config%cells(this%ncells) = value
  end subroutine integer_value

  subroutine real_value(this, value, message)
    class(grid_config_callbacks), intent(inout) :: this
    real(real64), intent(in) :: value
    character(:), allocatable, intent(out) :: message
    if (this%in_cells) then
      message = 'cells must contain integers'
      return
    end if
    if (this%key /= spacing_key) then
      message = 'cells must be an array and spacing must be a number'
      return
    end if
    if (value <= 0) then
      message = 'spacing must be positive'
      return
    end if
    this%config%spacing = value
  end subroutine real_value

end module grid_config_reader

program grid_config_example

  use config_example, only: read_config
  use grid_config_reader, only: grid_config_callbacks
  implicit none

  type(grid_config_callbacks), target :: callbacks

  call read_config('grid-config', callbacks)
  write(*,'(a,i0,1x,i0)') 'cells = ', callbacks%config%cells
  write(*,'(a,es12.5)') 'spacing = ', callbacks%config%spacing

end program grid_config_example
