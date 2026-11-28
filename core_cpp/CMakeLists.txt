cmake_minimum_required(VERSION 3.20)
project(PeraRoutingPilot LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
if(MSVC)
    add_compile_options(/utf-8)
endif()
set(PYBIND11_FINDPYTHON ON)
find_package(Python COMPONENTS Interpreter Development.Module REQUIRED)
find_package(pybind11 CONFIG REQUIRED)

pybind11_add_module(pera_routing routing_bindings.cpp routing_graph.cpp network_engine.cpp)
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS routing_graph.cpp)
file(SHA256 "${CMAKE_CURRENT_SOURCE_DIR}/routing_graph.cpp" PERA_CORE_SHA256)
target_compile_definitions(pera_routing PRIVATE PERA_CORE_SHA256="${PERA_CORE_SHA256}")
target_compile_definitions(pera_routing PRIVATE PERA_EXPERIMENTAL_ROUTING=1)

add_executable(pera_core_tests routing_core_tests.cpp routing_graph.cpp network_engine.cpp)
enable_testing()
add_test(NAME routing_core COMMAND pera_core_tests)

add_executable(pera_cli pera_cli.cpp network_engine.cpp)

pybind11_add_module(pera_trip trip_metrics.cpp)
