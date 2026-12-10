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

  use config_example, only: example_callbacks
  use yajl_fort, only: FYAJL_INTEGER_KIND, FYAJL_REAL_KIND, FYAJL_CONTINUE_PARSING
  implicit none
  private

  integer, parameter :: cells_key = 1, spacing_key = 2

  type :: grid_config
    integer(FYAJL_INTEGER_KIND) :: cells(2) = 0
    real(FYAJL_REAL_KIND) :: spacing = 0
  end type

  type, extends(example_callbacks), public :: grid_config_callbacks
    type(grid_config) :: config
    logical :: in_object = .false., in_cells = .false.
    logical :: seen(2) = .false.
    integer :: key = 0, ncells = 0
  contains
    ! The grid configuration grammar uses the following parsing events.
    procedure :: start_map
    procedure :: end_map
    procedure :: map_key
    procedure :: start_array
    procedure :: end_array
    procedure :: integer_value
    procedure :: double_value
  end type

contains

  integer function start_map(this) result(code)
    class(grid_config_callbacks) :: this
    if (this%in_object) then
      code = this%reject('nested objects are not valid in a grid config')
      return
    end if
    this%in_object = .true.
    code = FYAJL_CONTINUE_PARSING
  end function start_map

  integer function end_map(this) result(code)
    class(grid_config_callbacks) :: this
    if (.not.all(this%seen)) then
      code = this%reject('grid config requires cells and spacing')
      return
    end if
    this%in_object = .false.
    code = FYAJL_CONTINUE_PARSING
  end function end_map

  integer function map_key(this, value) result(code)
    class(grid_config_callbacks) :: this
    character(*), intent(in) :: value
    this%key = 0
    select case (value)
    case ('cells')
      this%key = cells_key
    case ('spacing')
      this%key = spacing_key
    end select
    if (this%key == 0) then
      code = this%reject('unknown grid config field "' // value // '"')
      return
    end if
    if (this%seen(this%key)) then
      code = this%reject('duplicate grid config field "' // value // '"')
      return
    end if
    this%seen(this%key) = .true.
    code = FYAJL_CONTINUE_PARSING
  end function map_key

  integer function start_array(this) result(code)
    class(grid_config_callbacks) :: this
    if (this%key /= cells_key .or. this%in_cells) then
      code = this%reject('only the cells field can contain an array')
      return
    end if
    this%in_cells = .true.
    code = FYAJL_CONTINUE_PARSING
  end function start_array

  integer function end_array(this) result(code)
    class(grid_config_callbacks) :: this
    if (this%ncells /= size(this%config%cells)) then
      code = this%reject('cells requires two dimensions')
      return
    end if
    this%in_cells = .false.
    code = FYAJL_CONTINUE_PARSING
  end function end_array

  integer function integer_value(this, value) result(code)
    class(grid_config_callbacks) :: this
    integer(FYAJL_INTEGER_KIND), intent(in) :: value
    if (.not. this%in_cells) then
      code = this%double_value(real(value, FYAJL_REAL_KIND))
      return
    end if
    if (this%ncells == size(this%config%cells)) then
      code = this%reject('cells accepts only two dimensions')
      return
    end if
    if (value <= 0) then
      code = this%reject('each cell dimension must be positive')
      return
    end if
    this%ncells = this%ncells + 1
    this%config%cells(this%ncells) = value
    code = FYAJL_CONTINUE_PARSING
  end function integer_value

  integer function double_value(this, value) result(code)
    class(grid_config_callbacks) :: this
    real(FYAJL_REAL_KIND), intent(in) :: value
    if (this%in_cells) then
      code = this%reject('cells must contain integers')
      return
    end if
    if (this%key /= spacing_key) then
      code = this%reject('cells must be an array and spacing must be a number')
      return
    end if
    if (value <= 0) then
      code = this%reject('spacing must be positive')
      return
    end if
    this%config%spacing = value
    code = FYAJL_CONTINUE_PARSING
  end function double_value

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
