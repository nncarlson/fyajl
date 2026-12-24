set(LIB_MOD_DIR ${CMAKE_CURRENT_BINARY_DIR}/mod_files/fyajl_parser_type/)

add_library(fyajl fyajl_parser_type.F90)
add_library(fYAJL::fyajl ALIAS fyajl)

set_target_properties(fyajl PROPERTIES
    Fortran_MODULE_DIRECTORY ${LIB_MOD_DIR}
    VERSION ${PROJECT_VERSION}
    SOVERSION ${PROJECT_VERSION_MAJOR}
)

target_include_directories(fyajl PUBLIC
    $<BUILD_INTERFACE:${LIB_MOD_DIR}>
    $<INSTALL_INTERFACE:lib>
)

if(NOT PROJECT_IS_TOP_LEVEL)
  option(FYAJL_ENABLE_INSTALL "Install fYAJL with the parent project" OFF)
  if(NOT FYAJL_ENABLE_INSTALL)
    return()
  endif()
endif()

# Allow installed static archives to be linked into shared libraries.
if(NOT BUILD_SHARED_LIBS AND NOT DEFINED CMAKE_POSITION_INDEPENDENT_CODE)
  set_property(TARGET fyajl PROPERTY POSITION_INDEPENDENT_CODE ON)
endif()

install(TARGETS fyajl
        EXPORT  fYAJLTargets
        LIBRARY DESTINATION lib
        ARCHIVE DESTINATION lib
        RUNTIME DESTINATION bin
)
install(DIRECTORY "${LIB_MOD_DIR}" DESTINATION lib)

install(FILES "${PROJECT_SOURCE_DIR}/LICENSE" DESTINATION share/licenses/fYAJL)

set(FYAJL_CMAKE_INSTALL_DIR lib/cmake/fYAJL)
install(EXPORT fYAJLTargets
        NAMESPACE fYAJL::
        DESTINATION "${FYAJL_CMAKE_INSTALL_DIR}"
)

include(CMakePackageConfigHelpers)
configure_package_config_file(
    "${PROJECT_SOURCE_DIR}/cmake/fYAJLConfig.cmake.in"
    "${CMAKE_CURRENT_BINARY_DIR}/fYAJLConfig.cmake"
    INSTALL_DESTINATION "${FYAJL_CMAKE_INSTALL_DIR}"
)
write_basic_package_version_file(
    "${CMAKE_CURRENT_BINARY_DIR}/fYAJLConfigVersion.cmake"
    COMPATIBILITY SameMajorVersion
)
install(FILES
        "${CMAKE_CURRENT_BINARY_DIR}/fYAJLConfig.cmake"
        "${CMAKE_CURRENT_BINARY_DIR}/fYAJLConfigVersion.cmake"
        DESTINATION "${FYAJL_CMAKE_INSTALL_DIR}"
)
