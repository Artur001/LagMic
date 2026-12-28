cmake_minimum_required(VERSION 3.16)
project(rosim CXX)

# Path to a checkout of https://github.com/luau-lang/luau
set(LUAU_DIR "" CACHE PATH "Path to the Luau source checkout")
if(NOT LUAU_DIR)
	message(FATAL_ERROR "Pass -DLUAU_DIR=/path/to/luau")
endif()

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
if(NOT CMAKE_BUILD_TYPE)
	set(CMAKE_BUILD_TYPE Release)
endif()

set(LUAU_BUILD_CLI OFF CACHE BOOL "" FORCE)
set(LUAU_BUILD_TESTS OFF CACHE BOOL "" FORCE)
add_subdirectory(${LUAU_DIR} luau-build EXCLUDE_FROM_ALL)

add_executable(rosim main.cpp datatypes.cpp)
target_link_libraries(rosim PRIVATE Luau.VM Luau.Compiler Luau.CodeGen)
