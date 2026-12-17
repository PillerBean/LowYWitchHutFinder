cmake_minimum_required(VERSION 3.21)
project(witchfinder_i18n_probe LANGUAGES CXX)

# Standalone QA probe (not part of the product build): loads the external .qm
# catalogs through the application's own src/ui/i18n.cpp loader and checks every
# key against the translations parsed from the .ts sources by test_i18n.ps1.
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

find_package(Qt6 6.7 REQUIRED COMPONENTS Core)

set(REPO_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/../..")
add_executable(i18n_probe
  main.cpp
  "${REPO_ROOT}/src/ui/i18n.cpp"
)
target_include_directories(i18n_probe PRIVATE "${REPO_ROOT}/src")
target_link_libraries(i18n_probe PRIVATE Qt6::Core)
if(MSVC)
  target_compile_options(i18n_probe PRIVATE /utf-8 /W3)
endif()
set_target_properties(i18n_probe PROPERTIES
  RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/bin"
)
