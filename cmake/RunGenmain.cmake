foreach(var GENMAIN INPUT OUTPUT DEPFILE LIBRARY_PATH)
    if(NOT DEFINED ${var})
        message(FATAL_ERROR "RunGenmain.cmake: ${var} is required")
    endif()
endforeach()

execute_process(
    COMMAND "${CMAKE_COMMAND}" -E env
        "LD_LIBRARY_PATH=${LIBRARY_PATH}"
        "${GENMAIN}" "${INPUT}" "${OUTPUT}" "${DEPFILE}"
    OUTPUT_FILE "${OUTPUT}"
    COMMAND_ERROR_IS_FATAL ANY
)
