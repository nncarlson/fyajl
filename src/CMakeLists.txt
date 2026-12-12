set(LIB_MOD_DIR ${CMAKE_CURRENT_BINARY_DIR}/mod_files/fyajl_parser_type/)

add_library(yajl_fort fyajl_parser_type.F90)
add_library(fYAJL::fyajl ALIAS yajl_fort)

set_target_properties(yajl_fort PROPERTIES
    EXPORT_NAME fyajl
    OUTPUT_NAME fyajl
    Fortran_MODULE_DIRECTORY ${LIB_MOD_DIR}
    VERSION ${PROJECT_VERSION}
    SOVERSION ${PROJECT_VERSION_MAJOR}
)

target_include_directories(yajl_fort PUBLIC
    $<BUILD_INTERFACE:${LIB_MOD_DIR}>
    $<INSTALL_INTERFACE:lib>
)

install(TARGETS yajl_fort
        EXPORT  fYAJLTargets
        LIBRARY DESTINATION lib
        ARCHIVE DESTINATION lib
        RUNTIME DESTINATION bin
)
install(DIRECTORY "${LIB_MOD_DIR}" DESTINATION lib)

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
