add_executable(fyajl_native_parser native-parser.F90)
target_link_libraries(fyajl_native_parser PRIVATE fYAJL::fyajl)

# Compiler Bug Workarounds
if(CMAKE_Fortran_COMPILER_ID STREQUAL LFortran)
  target_compile_definitions(fyajl_native_parser PRIVATE LFORTRAN_ISSUE22341)
endif()

add_test(NAME fyajl.native_parser COMMAND fyajl_native_parser)
