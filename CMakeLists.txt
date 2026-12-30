cmake_minimum_required(VERSION 3.21)

set(FYAJL_VERSION_FILE "${CMAKE_CURRENT_SOURCE_DIR}/VERSION")
file(STRINGS "${FYAJL_VERSION_FILE}" FYAJL_PACKAGE_VERSION LIMIT_COUNT 1)
project(fYAJL VERSION "${FYAJL_PACKAGE_VERSION}" LANGUAGES Fortran)
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${FYAJL_VERSION_FILE}")

if(PROJECT_IS_TOP_LEVEL)
  option(BUILD_HTML "Build HTML documentation (requires Sphinx)" OFF)
  option(BUILD_SHARED_LIBS "Build shared object library" ON)

  if(NOT CMAKE_CONFIGURATION_TYPES AND NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE Release CACHE STRING "Choose the type of build" FORCE)
  endif()

  if(CMAKE_Fortran_COMPILER_ID STREQUAL NAG)
    set(CMAKE_Fortran_FLAGS_DEBUG "-u -O0 -gline -C -nan")
    set(CMAKE_Fortran_FLAGS_RELEASE "-u -O3")
    set(CMAKE_Fortran_FLAGS_RELWITHDEBINFO "${CMAKE_Fortran_FLAGS_RELEASE} -g")
  endif()

  set(CMAKE_INSTALL_RPATH "${CMAKE_INSTALL_PREFIX}/lib")
  set(CMAKE_INSTALL_RPATH_USE_LINK_PATH TRUE)
endif()

# LFortran needs separate compilation to export INTENT(OUT) reset helpers
# from shared libraries.
add_compile_options(
  "$<$<COMPILE_LANG_AND_ID:Fortran,LFortran>:--std=f23;--no-implicit-typing;--no-implicit-arg-casting>"
  "$<$<COMPILE_LANG_AND_ID:Fortran,LFortran>:--separate-compilation>"
)
add_link_options("$<$<LINK_LANG_AND_ID:Fortran,LFortran>:--separate-compilation>")

add_subdirectory(src)

if(NOT PROJECT_IS_TOP_LEVEL)
  option(FYAJL_BUILD_TESTING "Build fYAJL tests" OFF)
endif()

if(PROJECT_IS_TOP_LEVEL OR FYAJL_BUILD_TESTING)
  enable_testing()
  add_subdirectory(test)
endif()

if(PROJECT_IS_TOP_LEVEL)
  add_subdirectory(example)
  if(BUILD_HTML)
    find_program(SPHINX_EXECUTABLE NAMES sphinx-build REQUIRED)
    add_subdirectory(doc/sphinx)
  endif()
endif()
