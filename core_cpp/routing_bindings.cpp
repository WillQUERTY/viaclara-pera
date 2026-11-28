#include "routing_graph.h"
#include <limits>
#include <stdexcept>
#include <pybind11/pybind11.h>
#include <pybind11/stl.h>

namespace py = pybind11;
PYBIND11_MODULE(pera_routing, m) {
    m.attr("contract_version") = "pera-distance-experiment/1";
    m.attr("source_sha256") = PERA_CORE_SHA256;
    m.def("reviewed_tolls", [](const std::vector<std::string>& route,
                              const std::unordered_map<std::string,std::int64_t>& tariffs) {
        std::vector<std::string> charged;
        std::int64_t total = 0;
        for (const auto& edge : route) {
            const auto price = tariffs.find(edge);
            if (price == tariffs.end()) continue;
            if (price->second < 0 || price->second > std::numeric_limits<std::int64_t>::max() - total)
                throw std::invalid_argument("Invalid toll amount");
            total += price->second;
            charged.push_back(edge);
        }
        return std::make_pair(charged,total);
    });
    py::class_<pera::Edge>(m,"Edge")
        .def(py::init<std::string,std::string,std::string,std::int64_t>());
    py::class_<pera::Turn>(m,"Turn")
        .def(py::init<std::string,std::string,std::string>());
    py::class_<pera::Route>(m,"Route")
        .def_readonly("found",&pera::Route::found)
        .def_readonly("distance_m",&pera::Route::distance_m)
        .def_readonly("settled_states",&pera::Route::settled_states)
        .def_readonly("node_ids",&pera::Route::nodes)
        .def_readonly("edge_ids",&pera::Route::edges);
    py::class_<pera::Graph>(m,"Graph")
        .def(py::init<std::vector<std::string>,std::vector<pera::Edge>,const std::vector<pera::Turn>&,
                     const std::vector<std::vector<std::string>>&>(),
             py::arg("nodes"),py::arg("edges"),py::arg("forbidden_turns"),
             py::arg("forbidden_paths")=std::vector<std::vector<std::string>>{})
        .def("shortest_distance",&pera::Graph::shortest_distance,
             py::arg("origin"),py::arg("destination"),py::arg("max_settled_states")=2000000,
             py::call_guard<py::gil_scoped_release>());
}
