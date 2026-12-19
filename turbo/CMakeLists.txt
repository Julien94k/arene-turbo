cmake_minimum_required(VERSION 3.24)
project(Turbo LANGUAGES CXX)
# Les messages d'erreur compilés citent les fichiers sans le chemin du poste.
add_compile_options("-ffile-prefix-map=${CMAKE_BINARY_DIR}/=" "-ffile-prefix-map=${CMAKE_CURRENT_SOURCE_DIR}/=")
include(FetchContent)
find_package(Git REQUIRED)
set(ROCKETGPU_NATIVE_ARCH OFF CACHE BOOL "")
set(ROCKETGPU_CPU_ISPC OFF CACHE BOOL "")
set(GODOTCPP_API_VERSION "4.7" CACHE STRING "")
set(GODOTCPP_TARGET "template_release" CACHE STRING "")
set(GODOTCPP_BUILD_PROFILE "${CMAKE_CURRENT_SOURCE_DIR}/profil.json" CACHE FILEPATH "")
FetchContent_Declare(gpu
    GIT_REPOSITORY https://github.com/thecosmicskye/RocketGPU.git
    GIT_TAG 506bb8ab02909beedaab4cf6e510e1b59254e197
    GIT_CONFIG core.autocrlf=false
    UPDATE_DISCONNECTED TRUE
    PATCH_COMMAND "${GIT_EXECUTABLE}" apply --ignore-space-change "${CMAKE_CURRENT_SOURCE_DIR}/plans.patch")
FetchContent_Declare(cpp
    GIT_REPOSITORY https://github.com/godotengine/godot-cpp.git
    GIT_TAG 7d69bf214ce5f4bd2a75ce9047f606bdd536e679
    UPDATE_DISCONNECTED TRUE)
FetchContent_MakeAvailable(gpu cpp)
add_library(turbo SHARED pilote.cpp)
target_compile_features(turbo PRIVATE cxx_std_17)
target_link_libraries(turbo PRIVATE rocketgpu godot::cpp)
set_target_properties(turbo PROPERTIES PREFIX "")
install(TARGETS turbo LIBRARY DESTINATION bin RUNTIME DESTINATION bin)
