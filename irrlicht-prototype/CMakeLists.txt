cmake_minimum_required(VERSION 3.20)
project(NecromancerIrrlichtPrototype LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

set(IRRLICHT_ROOT "" CACHE PATH "Root directory of the Irrlicht SDK")
find_path(IRRLICHT_INCLUDE_DIR
    NAMES irrlicht.h
    HINTS "${IRRLICHT_ROOT}/include" "${IRRLICHT_ROOT}"
    REQUIRED
)
find_library(IRRLICHT_LIBRARY
    NAMES Irrlicht irrlicht
    HINTS
        "${IRRLICHT_ROOT}/lib/Win32-VisualStudio"
        "${IRRLICHT_ROOT}/lib/Win64-VisualStudio"
        "${IRRLICHT_ROOT}/lib"
        "${IRRLICHT_ROOT}/lib/Win32-gcc"
        "${IRRLICHT_ROOT}/lib/Win64-gcc"
    REQUIRED
)

add_executable(NecromancerPrototype WIN32 src/main.cpp)
target_include_directories(NecromancerPrototype PRIVATE "${IRRLICHT_INCLUDE_DIR}")
target_link_libraries(NecromancerPrototype PRIVATE "${IRRLICHT_LIBRARY}")

if(WIN32)
    target_link_libraries(NecromancerPrototype PRIVATE d3d9 dinput8 dxguid winmm)
endif()

if(MSVC)
    target_compile_options(NecromancerPrototype PRIVATE /W4 /permissive-)
else()
    target_compile_options(NecromancerPrototype PRIVATE -Wall -Wextra -Wpedantic)
endif()

set_target_properties(NecromancerPrototype PROPERTIES
    OUTPUT_NAME "NecromancerPrototype"
)
