cmake_minimum_required(VERSION 3.14)
project(runner LANGUAGES CXX)

# Define the application target. To change its name, change BINARY_NAME in the
# top-level CMakeLists.txt, not the value here, or `flutter run` will no longer
# work.
#
# Any new source files that you add to the application should be added here.
add_executable(${BINARY_NAME} WIN32
  "flutter_window.cpp"
  "windows_automation_bridge.cpp"
  "windows_voice_bridge.cpp"
  "main.cpp"
  "utils.cpp"
  "win32_window.cpp"
  "${FLUTTER_MANAGED_DIR}/generated_plugin_registrant.cc"
  "Runner.rc"
  "runner.exe.manifest"
)

# Apply the standard set of build settings. This can be removed for applications
# that need different build settings.
apply_standard_settings(${BINARY_NAME})

# Add preprocessor definitions for the build version.
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION=\"${FLUTTER_VERSION}\"")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_MAJOR=${FLUTTER_VERSION_MAJOR}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_MINOR=${FLUTTER_VERSION_MINOR}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_PATCH=${FLUTTER_VERSION_PATCH}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_BUILD=${FLUTTER_VERSION_BUILD}")

# Disable Windows macros that collide with C++ standard library functions.
target_compile_definitions(${BINARY_NAME} PRIVATE "NOMINMAX")

# Add dependency libraries and include directories. Add any application-specific
# dependencies here.
target_link_libraries(${BINARY_NAME} PRIVATE flutter flutter_wrapper_app)
set(VOSK_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/../../../../third_party/vosk-win64/vosk-win64-0.3.45")
if(NOT EXISTS "${VOSK_ROOT}/vosk_api.h" OR NOT EXISTS "${VOSK_ROOT}/libvosk.dll")
  message(FATAL_ERROR "The vendored Vosk Windows x64 runtime is incomplete.")
endif()
target_include_directories(${BINARY_NAME} PRIVATE
  "${CMAKE_SOURCE_DIR}"
  "${VOSK_ROOT}"
)
target_link_libraries(${BINARY_NAME} PRIVATE
  "dwmapi.lib" "UIAutomationCore.lib" "ole32.lib" "oleaut32.lib"
  "winmm.lib" "ws2_32.lib" "userenv.lib" "ntdll.lib" "kernel32.lib"
  "synchronization.lib"
)

add_custom_command(TARGET ${BINARY_NAME} POST_BUILD
  COMMAND ${CMAKE_COMMAND} -E copy_if_different "${VOSK_ROOT}/libvosk.dll" "$<TARGET_FILE_DIR:${BINARY_NAME}>/libvosk.dll"
  COMMAND ${CMAKE_COMMAND} -E copy_if_different "${VOSK_ROOT}/libstdc++-6.dll" "$<TARGET_FILE_DIR:${BINARY_NAME}>/libstdc++-6.dll"
  COMMAND ${CMAKE_COMMAND} -E copy_if_different "${VOSK_ROOT}/libgcc_s_seh-1.dll" "$<TARGET_FILE_DIR:${BINARY_NAME}>/libgcc_s_seh-1.dll"
  COMMAND ${CMAKE_COMMAND} -E copy_if_different "${VOSK_ROOT}/libwinpthread-1.dll" "$<TARGET_FILE_DIR:${BINARY_NAME}>/libwinpthread-1.dll"
)

set(VOSK_MODEL_ARCHIVE "${CMAKE_CURRENT_SOURCE_DIR}/../../android/app/src/main/assets/vosk-model-small-fa-0.42.zip")
set(VOSK_MODEL_EXTRACT_DIR "${CMAKE_CURRENT_BINARY_DIR}/ario-vosk-model")
if(EXISTS "${VOSK_MODEL_ARCHIVE}")
  file(MAKE_DIRECTORY "${VOSK_MODEL_EXTRACT_DIR}")
  execute_process(
    COMMAND ${CMAKE_COMMAND} -E tar xf "${VOSK_MODEL_ARCHIVE}"
    WORKING_DIRECTORY "${VOSK_MODEL_EXTRACT_DIR}"
    RESULT_VARIABLE VOSK_MODEL_EXTRACT_RESULT
  )
  if(NOT VOSK_MODEL_EXTRACT_RESULT EQUAL 0)
    message(FATAL_ERROR "Could not extract the Persian Vosk model archive.")
  endif()
  set(VOSK_MODEL_SOURCE_DIR "${VOSK_MODEL_EXTRACT_DIR}/vosk-model-small-fa-0.42")
  if(NOT EXISTS "${VOSK_MODEL_SOURCE_DIR}/am/final.mdl")
    message(FATAL_ERROR "The Persian Vosk model archive has an unexpected layout.")
  endif()
  add_custom_command(TARGET ${BINARY_NAME} POST_BUILD
    COMMAND ${CMAKE_COMMAND} -E make_directory "$<TARGET_FILE_DIR:${BINARY_NAME}>/models"
    COMMAND ${CMAKE_COMMAND} -E copy_directory "${VOSK_MODEL_SOURCE_DIR}" "$<TARGET_FILE_DIR:${BINARY_NAME}>/models/vosk-model-small-fa-0.42"
  )
else()
  message(WARNING "Persian Vosk model archive not found. Windows voice will not initialize until the model is supplied and the app is rebuilt.")
endif()

# Run the Flutter tool portions of the build. This must not be removed.
add_dependencies(${BINARY_NAME} flutter_assemble)