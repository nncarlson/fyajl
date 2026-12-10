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
  use fyajl_parser_type, only: FYAJL_INTEGER_KIND, FYAJL_REAL_KIND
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

  subroutine start_map(this, message)
    class(run_config_callbacks) :: this
    character(:), allocatable, intent(out) :: message
    if (this%in_object) then
      message = 'run config fields must be scalar values'
      return
    end if
    this%in_object = .true.
  end subroutine start_map

  subroutine end_map(this, message)
    class(run_config_callbacks) :: this
    character(:), allocatable, intent(out) :: message
    if (.not.all(this%seen)) then
      message = 'run config requires max_steps, tolerance, and verbose'
      return
    end if
    this%in_object = .false.
  end subroutine end_map

  subroutine map_key(this, value, message)
    class(run_config_callbacks) :: this
    character(*), intent(in) :: value
    character(:), allocatable, intent(out) :: message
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
      message = 'unknown run config field'
      return
    end if
    if (this%seen(this%key)) then
      message = 'duplicate run config field'
      return
    end if
    this%seen(this%key) = .true.
  end subroutine map_key

  subroutine integer_value(this, value, message)
    class(run_config_callbacks) :: this
    integer(FYAJL_INTEGER_KIND), intent(in) :: value
    character(:), allocatable, intent(out) :: message
    select case (this%key)
    case (steps_key)
      if (value <= 0) then
        message = 'max_steps must be positive'
        return
      end if
      this%config%max_steps = value
    case (tolerance_key)
      call this%double_value(real(value, FYAJL_REAL_KIND), message)
    case default
      message = 'an integer is only valid for max_steps or tolerance'
    end select
  end subroutine integer_value

  subroutine double_value(this, value, message)
    class(run_config_callbacks) :: this
    real(FYAJL_REAL_KIND), intent(in) :: value
    character(:), allocatable, intent(out) :: message
    if (this%key /= tolerance_key) then
      message = 'a real number is only valid for tolerance'
      return
    end if
    if (value <= 0) then
      message = 'tolerance must be positive'
      return
    end if
    this%config%tolerance = value
  end subroutine double_value

  subroutine logical_value(this, value, message)
    class(run_config_callbacks) :: this
    logical, intent(in) :: value
    character(:), allocatable, intent(out) :: message
    if (this%key /= verbose_key) then
      message = 'a logical value is only valid for verbose'
      return
    end if
    this%config%verbose = value
  end subroutine logical_value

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
