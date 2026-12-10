cmake_minimum_required(VERSION 3.20.2)
project(fyajl_consumer LANGUAGES Fortran)

find_package(fYAJL CONFIG REQUIRED)

add_executable(consumer consumer.f90)
target_link_libraries(consumer PRIVATE fYAJL::fyajl)
