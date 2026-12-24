add_executable(fyajl_native_parser native-parser.f90)
target_link_libraries(fyajl_native_parser PRIVATE fYAJL::fyajl)
add_test(NAME fyajl.native_parser COMMAND fyajl_native_parser)
