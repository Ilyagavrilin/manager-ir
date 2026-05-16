cmake_minimum_required(VERSION 3.20)
project(ManagerMLIR CXX C)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

# Export compile commands for clangd / clang-tidy
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

# ── Find LLVM + MLIR ────────────────────────────────────────────────────────
find_package(MLIR REQUIRED CONFIG)
find_package(LLVM REQUIRED CONFIG)

message(STATUS "Found MLIR ${MLIR_PACKAGE_VERSION} at ${MLIR_DIR}")
message(STATUS "Found LLVM ${LLVM_PACKAGE_VERSION} at ${LLVM_DIR}")

list(APPEND CMAKE_MODULE_PATH "${MLIR_CMAKE_DIR}")
list(APPEND CMAKE_MODULE_PATH "${LLVM_CMAKE_DIR}")

include(TableGen)
include(AddLLVM)
include(AddMLIR)
include(HandleLLVMOptions)

# When MLIR is pre-installed (e.g. via Nix), MLIRConfig.cmake sets
# MLIR_TABLEGEN_EXE to the bare name "mlir-tblgen" which CMake cannot resolve
# as a build target. Override it with the absolute path if provided.
if(MLIR_TABLEGEN_EXE STREQUAL "mlir-tblgen")
  find_program(MLIR_TABLEGEN_EXE_FOUND mlir-tblgen REQUIRED)
  set(MLIR_TABLEGEN_EXE "${MLIR_TABLEGEN_EXE_FOUND}" CACHE STRING "" FORCE)
  set(MLIR_TABLEGEN_TARGET "${MLIR_TABLEGEN_EXE_FOUND}" CACHE STRING "" FORCE)
  message(STATUS "mlir-tblgen resolved to: ${MLIR_TABLEGEN_EXE}")
endif()

include_directories(${LLVM_INCLUDE_DIRS})
include_directories(${MLIR_INCLUDE_DIRS})
include_directories(${PROJECT_SOURCE_DIR}/include)
include_directories(${PROJECT_BINARY_DIR}/include)  # for generated TableGen headers

link_directories(${LLVM_BUILD_LIBRARY_DIR})
add_definitions(${LLVM_DEFINITIONS})

# ── Compiler flags ───────────────────────────────────────────────────────────
add_compile_options(
  -Wall
  -Wextra
  -Wpedantic
  -Wno-unused-parameter  # MLIR macros generate these
)

# ── Subdirectories ───────────────────────────────────────────────────────────
add_subdirectory(include)
add_subdirectory(lib)
add_subdirectory(tools)
add_subdirectory(test)
