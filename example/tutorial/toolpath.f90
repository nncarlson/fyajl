module toolpath_type
  use, intrinsic :: iso_fortran_env, only: int64, real64
  use fyajl_parser_type, only: fyajl_callbacks
  implicit none
  private
  public :: path_segment, path_builder

  integer, parameter :: expect_document=1, expect_command=2, expect_name=3, &
      expect_vector=4, expect_dx=5, expect_dy=6, expect_vector_end=7, &
      expect_speed=8, expect_move_end=9, expect_duration=10, &
      expect_dwell_end=11, expect_setting=12, expect_laser_end=13, finished=14

  type :: path_segment
    real(real64) :: t0, t1, p0(2), p1(2)
    logical :: laser_on
  end type

  type, extends(fyajl_callbacks) :: path_builder
    type(path_segment), allocatable :: segments(:)
    integer :: count = 0
    integer :: state = expect_document
    real(real64) :: time = 0, position(2) = 0
    logical :: laser_on = .false.
    real(real64) :: displacement(2), speed, duration
    logical :: pending_setting
  contains
    procedure :: start_array, end_array, string_value
    procedure :: integer_value, real_value, logical_value
    procedure :: start_object => reject_value
    procedure :: end_object => reject_value
    procedure :: null_value => reject_value
    procedure :: member_name => reject_member
    procedure, private :: append_segment
  end type
contains
  subroutine start_array(this, message)
    class(path_builder), intent(inout) :: this
    character(:), allocatable, intent(out) :: message
    select case (this%state)
    case (expect_document)
      this%state = expect_command
    case (expect_command)
      this%state = expect_name
    case (expect_vector)
      this%state = expect_dx
    case default
      message = 'Array not expected here'
    end select
  end subroutine

  subroutine string_value(this, value, message)
    class(path_builder), intent(inout) :: this
    character(*), intent(in) :: value
    character(:), allocatable, intent(out) :: message
    if (this%state /= expect_name) then
      message = 'Expected a command argument or array boundary, not a string'
      return
    end if
    ! Fortran comparisons pad strings; reject trailing spaces explicitly.
    if (len(value) /= len_trim(value)) then
      message = 'Command names must not have trailing spaces'
      return
    end if
    select case (value)
    case ('moverel')
      this%state = expect_vector
    case ('dwell')
      this%state = expect_duration
    case ('laser')
      this%state = expect_setting
    case default
      message = 'Unknown toolpath command: ' // value
    end select
  end subroutine

  subroutine integer_value(this, value, message)
    class(path_builder), intent(inout) :: this
    integer(int64), intent(in) :: value
    character(:), allocatable, intent(out) :: message
    call this%real_value(real(value, real64), message)
  end subroutine

  subroutine real_value(this, value, message)
    class(path_builder), intent(inout) :: this
    real(real64), intent(in) :: value
    character(:), allocatable, intent(out) :: message
    select case (this%state)
    case (expect_dx)
      this%displacement(1) = value
      this%state = expect_dy
    case (expect_dy)
      this%displacement(2) = value
      this%state = expect_vector_end
    case (expect_speed)
      if (value <= 0) then
        message = 'Move speed must be positive'
      else
        this%speed = value
        this%state = expect_move_end
      end if
    case (expect_duration)
      if (value <= 0) then
        message = 'Dwell duration must be positive'
      else
        this%duration = value
        this%state = expect_dwell_end
      end if
    case default
      message = 'Number not expected here'
    end select
  end subroutine

  subroutine logical_value(this, value, message)
    class(path_builder), intent(inout) :: this
    logical, intent(in) :: value
    character(:), allocatable, intent(out) :: message
    if (this%state == expect_setting) then
      this%pending_setting = value
      this%state = expect_laser_end
    else
      message = 'Boolean not expected here'
    end if
  end subroutine

  subroutine end_array(this, message)
    class(path_builder), intent(inout) :: this
    character(:), allocatable, intent(out) :: message
    real(real64) :: endpoint(2), dt
    select case (this%state)
    case (expect_command)
      this%state = finished
    case (expect_vector_end)
      if (all(this%displacement == 0)) then
        message = 'Move displacement must be nonzero'
      else
        this%state = expect_speed
      end if
    case (expect_move_end)
      endpoint = this%position + this%displacement
      dt = norm2(this%displacement) / this%speed
      call this%append_segment(endpoint, dt)
      this%state = expect_command
    case (expect_dwell_end)
      endpoint = this%position
      dt = this%duration
      call this%append_segment(endpoint, dt)
      this%state = expect_command
    case (expect_laser_end)
      this%laser_on = this%pending_setting
      this%state = expect_command
    case default
      message = 'Array ended before its required arguments were complete'
    end select
  end subroutine

  subroutine reject_value(this, message)
    class(path_builder), intent(inout) :: this
    character(:), allocatable, intent(out) :: message
    message = 'Objects and null values are not part of the toolpath language'
  end subroutine

  subroutine reject_member(this, value, message)
    class(path_builder), intent(inout) :: this
    character(*), intent(in) :: value
    character(:), allocatable, intent(out) :: message
    message = 'Object members are not part of the toolpath language'
  end subroutine

  subroutine append_segment(this, endpoint, dt)
    class(path_builder), intent(inout) :: this
    real(real64), intent(in) :: endpoint(2), dt
    type(path_segment), allocatable :: expanded(:)
    type(path_segment) :: segment
    ! Capture arguments before updating the path's current state.
    segment = path_segment(this%time, this%time + dt, &
        this%position, endpoint, this%laser_on)
    if (.not. allocated(this%segments)) allocate(this%segments(16))
    if (this%count == size(this%segments)) then
      allocate(expanded(2 * size(this%segments)))
      expanded(:this%count) = this%segments(:this%count)
      call move_alloc(expanded, this%segments)
    end if
    this%count = this%count + 1
    this%segments(this%count) = segment
    this%time = segment%t1
    this%position = segment%p1
  end subroutine
end module

program read_toolpath
  use, intrinsic :: iso_fortran_env, only: error_unit
  use fyajl_parser_type, only: fyajl_parser, FYAJL_STATUS_OK
  use toolpath_type
  implicit none
  type(path_builder), target :: builder
  type(fyajl_parser) :: parser
  type(path_segment) :: segment
  character(:), allocatable :: filename
  character(512) :: iomsg
  integer :: unit, stat, i, length

  if (command_argument_count() /= 1) then
    write(error_unit, '(a)') 'Usage: read-toolpath toolpath.json'
    stop 1
  end if
  call get_command_argument(1, length=length)
  allocate(character(length) :: filename)
  call get_command_argument(1, filename)
  open(newunit=unit, file=filename, status='old', action='read', &
      access='stream', form='unformatted', iostat=stat, iomsg=iomsg)
  if (stat /= 0) then
    write(error_unit, '(a)') trim(iomsg)
    stop 1
  end if
  call parser%init(builder)
  call parser%parse_unit(unit, stat)
  close(unit)
  if (stat /= FYAJL_STATUS_OK) then
    write(error_unit, '(a)') parser%get_error()
    stop 1
  end if
  write(*, '(a)') ' seg      t0      t1      x0      y0      x1      y1 laser'
  do i = 1, builder%count
    segment = builder%segments(i)
    write(*, '(i4,6f8.3,1x,l1)') i, segment%t0, segment%t1, &
        segment%p0, segment%p1, segment%laser_on
  end do
end program
