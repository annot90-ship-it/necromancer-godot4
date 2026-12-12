cmake_minimum_required(VERSION 3.20)
project(NecromancerIrrlicht LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

set(IRRLICHT_ROOT "" CACHE PATH "Root directory of the Irrlicht SDK")

find_path(IRRLICHT_INCLUDE_DIR
    NAMES irrlicht.h
    HINTS "${IRRLICHT_ROOT}/include" "${IRRLICHT_ROOT}"
    REQUIRED
)

if(CMAKE_SIZEOF_VOID_P EQUAL 8)
    set(_irr_lib_hints
        "${IRRLICHT_ROOT}/lib/Win64-visualStudio"
        "${IRRLICHT_ROOT}/lib/Win64-VisualStudio"
        "${IRRLICHT_ROOT}/lib/Win64-visualstudio"
        "${IRRLICHT_ROOT}/lib/Win64-gcc"
        "${IRRLICHT_ROOT}/lib"
    )
else()
    set(_irr_lib_hints
        "${IRRLICHT_ROOT}/lib/Win32-visualstudio"
        "${IRRLICHT_ROOT}/lib/Win32-VisualStudio"
        "${IRRLICHT_ROOT}/lib/Win32-gcc"
        "${IRRLICHT_ROOT}/lib"
    )
endif()

find_library(IRRLICHT_LIBRARY
    NAMES Irrlicht irrlicht
    HINTS ${_irr_lib_hints}
    NO_DEFAULT_PATH
)
if(NOT IRRLICHT_LIBRARY)
    find_library(IRRLICHT_LIBRARY
        NAMES Irrlicht irrlicht
        HINTS ${_irr_lib_hints}
        REQUIRED
    )
endif()

add_library(ufbx STATIC
    third_party/ufbx.c
)

target_include_directories(ufbx PUBLIC
    "${CMAKE_CURRENT_SOURCE_DIR}/third_party"
)

if(MSVC)
    set_property(TARGET ufbx PROPERTY
        MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>"
    )
    target_compile_definitions(ufbx PRIVATE _CRT_SECURE_NO_WARNINGS)
    target_compile_options(ufbx PRIVATE /W0 /TC)
else()
    target_compile_options(ufbx PRIVATE -w)
endif()

add_executable(Necromancer WIN32
    src/main.cpp
    src/WorldData.cpp
    src/LootSystem.cpp
    src/AudioSystem.cpp
    src/ModelLoader.cpp
    src/GameWorld.cpp
    src/GameHUD.cpp
)

target_include_directories(Necromancer PRIVATE
    "${IRRLICHT_INCLUDE_DIR}"
    "${CMAKE_CURRENT_SOURCE_DIR}/src"
    "${CMAKE_CURRENT_SOURCE_DIR}/third_party"
)

target_link_libraries(Necromancer PRIVATE
    ufbx
    "${IRRLICHT_LIBRARY}"
)

if(WIN32)
    target_link_libraries(Necromancer PRIVATE d3d9 dinput8 dxguid winmm comdlg32)
endif()

if(MSVC)
    set_property(TARGET Necromancer PROPERTY
        MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>"
    )
    target_compile_definitions(Necromancer PRIVATE
        _CRT_SECURE_NO_WARNINGS
        NOMINMAX
    )
    target_compile_options(Necromancer PRIVATE /W4 /utf-8)
else()
    target_compile_options(Necromancer PRIVATE -Wall -Wextra -Wpedantic)
endif()

set_target_properties(Necromancer PROPERTIES
    OUTPUT_NAME "Necromancer"
)
