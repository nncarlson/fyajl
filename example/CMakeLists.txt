add_library(config-example-support STATIC config_example.f90)
target_link_libraries(config-example-support PUBLIC fYAJL::fyajl)

foreach(program IN ITEMS run-config grid-config probe-config)
  add_executable(${program} ${program}.f90)
  target_link_libraries(${program} PRIVATE config-example-support)

  add_custom_target(${program}-sample
    COMMAND "${CMAKE_COMMAND}" -E copy_if_different
      "${CMAKE_CURRENT_SOURCE_DIR}/${program}.json"
      "$<TARGET_FILE_DIR:${program}>/${program}.json"
    VERBATIM)
  add_dependencies(${program} ${program}-sample)
endforeach()
