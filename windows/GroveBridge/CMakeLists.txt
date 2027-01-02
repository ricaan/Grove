cmake_minimum_required(VERSION 3.20)
project(GroveBridge LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(LibtorrentRasterbar REQUIRED)

add_library(GroveBridge SHARED
    TorrentBridge.cpp
)

target_include_directories(GroveBridge
    PUBLIC
        ${CMAKE_CURRENT_SOURCE_DIR}/include
)

target_compile_definitions(GroveBridge
    PRIVATE
        GROVE_BRIDGE_EXPORTS
        TORRENT_ABI_VERSION=2
)

target_link_libraries(GroveBridge
    PRIVATE
        LibtorrentRasterbar::torrent-rasterbar
)

if(MSVC)
    target_compile_options(GroveBridge PRIVATE /EHsc /W3 /wd4996)
endif()
