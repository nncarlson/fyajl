cmake_minimum_required(VERSION 3.21)
project(fyajl_parent LANGUAGES Fortran)

enable_testing()
set(CMAKE_Fortran_MODULE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/parent-mod")
add_subdirectory(../.. fyajl)

if(TARGET run-config OR TARGET fyajl-doc)
  message(FATAL_ERROR "Embedding fYAJL added standalone targets")
endif()
if(NOT FYAJL_BUILD_TESTING AND TARGET fyajl_native_parser)
  message(FATAL_ERROR "Embedding fYAJL enabled tests by default")
endif()

add_executable(consumer ../packaging/consumer.f90)
target_link_libraries(consumer PRIVATE fYAJL::fyajl)
add_test(NAME consumer COMMAND consumer)
