#include "network_engine.h"
#include "routing_graph.h"
#include <limits>
#include <stdexcept>
#include <pybind11/pybind11.h>
#include <pybind11/stl.h>

namespace py = pybind11;
PYBIND11_MODULE(pera_routing, m) {
    m.attr("contract_version") = "pera-engine/2";
    m.attr("source_sha256") = PERA_CORE_SHA256;

    // --- Pilot OSM distance-only API (preserved verbatim for 62 existing tests & pilot_api) ---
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

    // --- Full Multi-Criteria PERA Engine API ---
    py::enum_<pera::Criterion>(m, "Criterion")
        .value("distance", pera::Criterion::Distance)
        .value("time", pera::Criterion::Time)
        .value("fuel", pera::Criterion::Fuel)
        .value("tolls", pera::Criterion::Tolls)
        .value("total_cost", pera::Criterion::TotalCost);

    py::enum_<pera::TollCoverage>(m, "TollCoverage")
        .value("unknown", pera::TollCoverage::Unknown)
        .value("partial", pera::TollCoverage::Partial)
        .value("verified", pera::TollCoverage::Verified);

    py::enum_<pera::RouteStatus>(m, "RouteStatus")
        .value("ok", pera::RouteStatus::Ok)
        .value("partial", pera::RouteStatus::Partial)
        .value("no_route", pera::RouteStatus::NoRoute)
        .value("insufficient_data", pera::RouteStatus::InsufficientData)
        .value("unsupported_cost_rule", pera::RouteStatus::UnsupportedCostRule);

    py::class_<pera::TollCharge>(m, "TollCharge")
        .def(py::init<>())
        .def_readwrite("passage_id", &pera::TollCharge::passage_id)
        .def_readwrite("station_id", &pera::TollCharge::station_id)
        .def_readwrite("name", &pera::TollCharge::name)
        .def_readwrite("tariffs_cop_cent", &pera::TollCharge::tariffs_cop_cent)
        .def_readwrite("source", &pera::TollCharge::source)
        .def_readwrite("active", &pera::TollCharge::active);

    py::class_<pera::NetworkNode>(m, "NetworkNode")
        .def(py::init<>())
        .def_readwrite("id", &pera::NetworkNode::id)
        .def_readwrite("name", &pera::NetworkNode::name)
        .def_readwrite("department", &pera::NetworkNode::department)
        .def_readwrite("divipola_code", &pera::NetworkNode::divipola_code)
        .def_readwrite("kind", &pera::NetworkNode::kind)
        .def_readwrite("lon", &pera::NetworkNode::lon)
        .def_readwrite("lat", &pera::NetworkNode::lat)
        .def_readwrite("is_capital", &pera::NetworkNode::is_capital)
        .def_readwrite("active", &pera::NetworkNode::active);

    py::class_<pera::NetworkEdge>(m, "NetworkEdge")
        .def(py::init<>())
        .def_readwrite("id", &pera::NetworkEdge::id)
        .def_readwrite("from_node", &pera::NetworkEdge::from)
        .def_readwrite("to_node", &pera::NetworkEdge::to)
        .def_readwrite("name", &pera::NetworkEdge::name)
        .def_readwrite("corridor_code", &pera::NetworkEdge::corridor_code)
        .def_readwrite("source", &pera::NetworkEdge::source)
        .def_readwrite("distance_m", &pera::NetworkEdge::distance_m)
        .def_readwrite("duration_s", &pera::NetworkEdge::duration_s)
        .def_readwrite("tolls", &pera::NetworkEdge::tolls)
        .def_readwrite("toll_coverage", &pera::NetworkEdge::toll_coverage)
        .def_readwrite("unsupported_cost_rule", &pera::NetworkEdge::unsupported_cost_rule)
        .def_readwrite("unsupported_rule_note", &pera::NetworkEdge::unsupported_rule_note)
        .def_readwrite("active", &pera::NetworkEdge::active);

    py::class_<pera::VehicleProfile>(m, "VehicleProfile")
        .def(py::init<>())
        .def(py::init<std::int64_t, std::int64_t, std::string>(),
             py::arg("efficiency_m_per_l") = 12500,
             py::arg("price_cent_per_l") = 400000,
             py::arg("vehicle_category") = "I")
        .def_readwrite("efficiency_m_per_l", &pera::VehicleProfile::efficiency_m_per_l)
        .def_readwrite("price_cent_per_l", &pera::VehicleProfile::price_cent_per_l)
        .def_readwrite("vehicle_category", &pera::VehicleProfile::vehicle_category);

    py::class_<pera::TraceEvent>(m, "TraceEvent")
        .def_readonly("step", &pera::TraceEvent::step)
        .def_readonly("kind", &pera::TraceEvent::kind)
        .def_readonly("node_id", &pera::TraceEvent::node_id)
        .def_readonly("edge_id", &pera::TraceEvent::edge_id)
        .def_readonly("accumulated_weight", &pera::TraceEvent::accumulated_weight);

    py::class_<pera::ChargedToll>(m, "ChargedToll")
        .def_readonly("passage_id", &pera::ChargedToll::passage_id)
        .def_readonly("station_id", &pera::ChargedToll::station_id)
        .def_readonly("name", &pera::ChargedToll::name)
        .def_readonly("edge_id", &pera::ChargedToll::edge_id)
        .def_readonly("amount_cop_cent", &pera::ChargedToll::amount_cop_cent);

    py::class_<pera::RouteResult>(m, "RouteResult")
        .def_readonly("criterion", &pera::RouteResult::criterion)
        .def_readonly("status", &pera::RouteResult::status)
        .def_readonly("message", &pera::RouteResult::message)
        .def_readonly("node_ids", &pera::RouteResult::node_ids)
        .def_readonly("edge_ids", &pera::RouteResult::edge_ids)
        .def_readonly("charged_tolls", &pera::RouteResult::charged_tolls)
        .def_readonly("distance_m", &pera::RouteResult::distance_m)
        .def_readonly("duration_s", &pera::RouteResult::duration_s)
        .def_readonly("fuel_liters", &pera::RouteResult::fuel_liters)
        .def_readonly("fuel_cost_cent", &pera::RouteResult::fuel_cost_cent)
        .def_readonly("toll_cost_cent", &pera::RouteResult::toll_cost_cent)
        .def_readonly("total_cost_cent", &pera::RouteResult::total_cost_cent)
        .def_readonly("settled_states", &pera::RouteResult::settled_states)
        .def_readonly("trace", &pera::RouteResult::trace)
        .def_readonly("trace_truncated", &pera::RouteResult::trace_truncated)
        .def_readonly("warnings", &pera::RouteResult::warnings);

    py::class_<pera::NetworkSummary>(m, "NetworkSummary")
        .def_readonly("total_nodes", &pera::NetworkSummary::total_nodes)
        .def_readonly("active_nodes", &pera::NetworkSummary::active_nodes)
        .def_readonly("total_capitals", &pera::NetworkSummary::total_capitals)
        .def_readonly("active_capitals", &pera::NetworkSummary::active_capitals)
        .def_readonly("road_connected_capitals", &pera::NetworkSummary::road_connected_capitals)
        .def_readonly("total_edges", &pera::NetworkSummary::total_edges)
        .def_readonly("active_edges", &pera::NetworkSummary::active_edges)
        .def_readonly("verified_toll_edges", &pera::NetworkSummary::verified_toll_edges)
        .def_readonly("timed_edges", &pera::NetworkSummary::timed_edges)
        .def_readonly("total_toll_passages", &pera::NetworkSummary::total_toll_passages)
        .def_readonly("unique_toll_stations", &pera::NetworkSummary::unique_toll_stations)
        .def_readonly("weakly_connected_components", &pera::NetworkSummary::weakly_connected_components)
        .def_readonly("min_edge_distance_m", &pera::NetworkSummary::min_edge_distance_m)
        .def_readonly("max_edge_distance_m", &pera::NetworkSummary::max_edge_distance_m)
        .def_readonly("mean_edge_distance_m", &pera::NetworkSummary::mean_edge_distance_m)
        .def_readonly("median_edge_distance_m", &pera::NetworkSummary::median_edge_distance_m)
        .def_readonly("min_toll_cent", &pera::NetworkSummary::min_toll_cent)
        .def_readonly("max_toll_cent", &pera::NetworkSummary::max_toll_cent)
        .def_readonly("mean_toll_cent", &pera::NetworkSummary::mean_toll_cent)
        .def_readonly("median_toll_cent", &pera::NetworkSummary::median_toll_cent)
        .def_readonly("excluded_null_tolls", &pera::NetworkSummary::excluded_null_tolls)
        .def_readonly("excluded_null_durations", &pera::NetworkSummary::excluded_null_durations);

    py::class_<pera::NetworkGraph>(m, "NetworkGraph")
        .def(py::init<std::vector<pera::NetworkNode>, std::vector<pera::NetworkEdge>,
                      const std::vector<std::vector<std::string>>&>(),
             py::arg("nodes"), py::arg("edges"),
             py::arg("forbidden_paths") = std::vector<std::vector<std::string>>{})
        .def("query", &pera::NetworkGraph::query,
             py::arg("origin"), py::arg("destination"), py::arg("criterion"),
             py::arg("profile"), py::arg("capture_trace") = false,
             py::arg("max_trace_events") = 2000, py::arg("max_settled_states") = 2000000,
             py::call_guard<py::gil_scoped_release>())
        .def("compare_all", &pera::NetworkGraph::compare_all,
             py::arg("origin"), py::arg("destination"), py::arg("profile"),
             py::arg("criteria") = std::vector<pera::Criterion>{
                 pera::Criterion::Distance, pera::Criterion::Time, pera::Criterion::Fuel,
                 pera::Criterion::Tolls, pera::Criterion::TotalCost},
             py::arg("capture_trace") = false, py::arg("max_trace_events") = 2000,
             py::arg("max_settled_states") = 2000000,
             py::call_guard<py::gil_scoped_release>())
        .def("summary", &pera::NetworkGraph::summary, py::arg("category") = "I",
             py::call_guard<py::gil_scoped_release>());
}
