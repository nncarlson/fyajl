program consumer
  use fyajl_parser_type, only: fyajl_get_version, fyajl_parser
  implicit none

  type(fyajl_parser) :: parser

  if (parser%bytes_consumed() /= 0) error stop 'A new parser should have consumed zero bytes.'
  print '(a)', 'fYAJL ' // fyajl_get_version()
end program consumer
