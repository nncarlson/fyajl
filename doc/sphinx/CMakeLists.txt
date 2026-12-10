add_custom_target(fyajl-doc ALL
    COMMAND "${SPHINX_EXECUTABLE}" -b html
        "${CMAKE_CURRENT_SOURCE_DIR}"
        "${CMAKE_CURRENT_BINARY_DIR}/html"
    VERBATIM
)
