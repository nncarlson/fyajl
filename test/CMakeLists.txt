add_executable(native-parser native-parser.f90)
target_link_libraries(native-parser yajl_fort)
add_test(NAME native-parser COMMAND native-parser)
