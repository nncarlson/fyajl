!!
!! This example defines a derived type for run settings and fills a
!! variable of that type from a JSON object. MAP_KEY selects the field,
!! and the typed value callbacks validate and store it. A misspelled
!! key or a nonpositive max_steps is rejected as soon as it arrives,
!! even when the JSON is syntactically valid.
!!
!! SPDX-License-Identifier: MIT
!!

module run_config_reader

  use config_example, only: example_callbacks
  use yajl_fort, only: FYAJL_INTEGER_KIND, FYAJL_REAL_KIND, FYAJL_CONTINUE_PARSING
  implicit none
  private

  integer, parameter :: steps_key = 1, tolerance_key = 2, verbose_key = 3

  type :: run_config
    integer(FYAJL_INTEGER_KIND) :: max_steps = 0
    real(FYAJL_REAL_KIND) :: tolerance = 0
    logical :: verbose = .false.
  end type

  type, extends(example_callbacks), public :: run_config_callbacks
    type(run_config) :: config
    logical :: in_object = .false.
    logical :: seen(3) = .false.
    integer :: key = 0
  contains
    ! The run configuration grammar uses the following parsing events.
    procedure :: start_map
    procedure :: end_map
    procedure :: map_key
    procedure :: integer_value
    procedure :: double_value
    procedure :: logical_value
  end type

contains

  integer function start_map(this) result(code)
    class(run_config_callbacks) :: this
    if (this%in_object) then
      code = this%reject('run config fields must be scalar values')
      return
    end if
    this%in_object = .true.
    code = FYAJL_CONTINUE_PARSING
  end function start_map

  integer function end_map(this) result(code)
    class(run_config_callbacks) :: this
    if (.not.all(this%seen)) then
      code = this%reject('run config requires max_steps, tolerance, and verbose')
      return
    end if
    this%in_object = .false.
    code = FYAJL_CONTINUE_PARSING
  end function end_map

  integer function map_key(this, value) result(code)
    class(run_config_callbacks) :: this
    character(*), intent(in) :: value
    this%key = 0
    select case (value)
    case ('max_steps')
      this%key = steps_key
    case ('tolerance')
      this%key = tolerance_key
    case ('verbose')
      this%key = verbose_key
    end select
    if (this%key == 0) then
      code = this%reject('unknown run config field "' // value // '"')
      return
    end if
    if (this%seen(this%key)) then
      code = this%reject('duplicate run config field "' // value // '"')
      return
    end if
    this%seen(this%key) = .true.
    code = FYAJL_CONTINUE_PARSING
  end function map_key

  integer function integer_value(this, value) result(code)
    class(run_config_callbacks) :: this
    integer(FYAJL_INTEGER_KIND), intent(in) :: value
    select case (this%key)
    case (steps_key)
      if (value <= 0) then
        code = this%reject('max_steps must be positive')
        return
      end if
      this%config%max_steps = value
      code = FYAJL_CONTINUE_PARSING
    case (tolerance_key)
      code = this%double_value(real(value, FYAJL_REAL_KIND))
    case default
      code = this%reject('an integer is only valid for max_steps or tolerance')
    end select
  end function integer_value

  integer function double_value(this, value) result(code)
    class(run_config_callbacks) :: this
    real(FYAJL_REAL_KIND), intent(in) :: value
    if (this%key /= tolerance_key) then
      code = this%reject('a real number is only valid for tolerance')
      return
    end if
    if (value <= 0) then
      code = this%reject('tolerance must be positive')
      return
    end if
    this%config%tolerance = value
    code = FYAJL_CONTINUE_PARSING
  end function double_value

  integer function logical_value(this, value) result(code)
    class(run_config_callbacks) :: this
    logical, intent(in) :: value
    if (this%key /= verbose_key) then
      code = this%reject('a logical value is only valid for verbose')
      return
    end if
    this%config%verbose = value
    code = FYAJL_CONTINUE_PARSING
  end function logical_value

end module run_config_reader

program run_config_example

  use config_example, only: read_config
  use run_config_reader, only: run_config_callbacks
  implicit none

  type(run_config_callbacks), target :: callbacks

  call read_config('run-config', callbacks)
  write(*,'(a,i0)') 'max_steps = ', callbacks%config%max_steps
  write(*,'(a,es12.5)') 'tolerance = ', callbacks%config%tolerance
  write(*,'(a,l1)') 'verbose = ', callbacks%config%verbose

end program run_config_example
