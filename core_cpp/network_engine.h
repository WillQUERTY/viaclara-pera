#pragma once
#include "fuel_cost.h"
#include "min_heap.h"

#include <cstddef>
#include <cstdint>
#include <optional>
#include <string>
#include <unordered_map>
#include <vector>

namespace pera {

enum class Criterion {
    Distance,
    Time,
    Fuel,
    Tolls,
    TotalCost
};

enum class TollCoverage {
    Unknown,
    Partial,
    Verified
};

enum class RouteStatus {
    Ok,
    Partial,
    NoRoute,
    InsufficientData,
    UnsupportedCostRule
};

std::string to_string(Criterion c);
Criterion criterion_from_string(const std::string& s);
std::string to_string(TollCoverage tc);
TollCoverage toll_coverage_from_string(const std::string& s);
std::string to_string(RouteStatus rs);

struct TollCharge {
    std::string passage_id;
    std::string station_id;
    std::string name;
    std::unordered_map<std::string, std::int64_t> tariffs_cop_cent;
    std::string source;
    bool active = true;
};

struct NetworkNode {
    std::string id;
    std::string name;
    std::string department;
    std::string divipola_code;
    std::string kind = "city";  // "city" | "junction" | "toll_control" | "other"
    double lon = 0.0;
    double lat = 0.0;
    bool is_capital = false;
    bool active = true;
};

struct NetworkEdge {
    std::string id;
    std::string from;
    std::string to;
    std::string name;
    std::string corridor_code;
    std::string source;
    std::int64_t distance_m = 0;
    std::optional<std::int64_t> duration_s;
    std::vector<TollCharge> tolls;
    TollCoverage toll_coverage = TollCoverage::Unknown;
    bool unsupported_cost_rule = false;
    std::string unsupported_rule_note;
    bool active = true;
};

struct VehicleProfile {
    std::int64_t efficiency_m_per_l = 12500;   // 12.5 km/L
    std::int64_t price_cent_per_l = 400000;    // 4000.00 COP/L
    std::string vehicle_category = "I";
};

struct TraceEvent {
    std::size_t step = 0;
    std::string kind;  // "pop" | "relax" | "skip_forbidden" | "goal"
    std::string node_id;
    std::string edge_id;
    std::int64_t accumulated_weight = 0;
};

struct ChargedToll {
    std::string passage_id;
    std::string station_id;
    std::string name;
    std::string edge_id;
    std::int64_t amount_cop_cent = 0;
};

struct RouteResult {
    Criterion criterion = Criterion::Distance;
    RouteStatus status = RouteStatus::NoRoute;
    std::string message;
    std::vector<std::string> node_ids;
    std::vector<std::string> edge_ids;
    std::vector<ChargedToll> charged_tolls;
    std::int64_t distance_m = 0;
    std::optional<std::int64_t> duration_s;
    std::optional<double> fuel_liters;
    std::optional<std::int64_t> fuel_cost_cent;
    std::optional<std::int64_t> toll_cost_cent;
    std::optional<std::int64_t> total_cost_cent;
    std::size_t settled_states = 0;
    std::vector<TraceEvent> trace;
    bool trace_truncated = false;
    std::vector<std::string> warnings;
};

struct NetworkSummary {
    std::size_t total_nodes = 0;
    std::size_t active_nodes = 0;
    std::size_t total_capitals = 0;
    std::size_t active_capitals = 0;
    std::size_t road_connected_capitals = 0;
    std::size_t total_edges = 0;
    std::size_t active_edges = 0;
    std::size_t verified_toll_edges = 0;
    std::size_t timed_edges = 0;
    std::size_t total_toll_passages = 0;
    std::size_t unique_toll_stations = 0;
    std::size_t weakly_connected_components = 0;
    std::optional<std::int64_t> min_edge_distance_m;
    std::optional<std::int64_t> max_edge_distance_m;
    std::optional<double> mean_edge_distance_m;
    std::optional<double> median_edge_distance_m;
    std::optional<std::int64_t> min_toll_cent;
    std::optional<std::int64_t> max_toll_cent;
    std::optional<double> mean_toll_cent;
    std::optional<double> median_toll_cent;
    std::size_t excluded_null_tolls = 0;
    std::size_t excluded_null_durations = 0;
};

// Explicit adjacency list representation for directed multigraphs.
struct AdjacencyNode {
    std::size_t edge_index;
    std::size_t to_node_index;
};

class NetworkGraph {
public:
    NetworkGraph(std::vector<NetworkNode> nodes,
                 std::vector<NetworkEdge> edges,
                 const std::vector<std::vector<std::string>>& forbidden_paths = {});

    [[nodiscard]] RouteResult query(const std::string& origin,
                                    const std::string& destination,
                                    Criterion criterion,
                                    const VehicleProfile& profile,
                                    bool capture_trace = false,
                                    std::size_t max_trace_events = 2000,
                                    std::size_t max_settled_states = 2000000) const;

    [[nodiscard]] std::vector<RouteResult> compare_all(
        const std::string& origin,
        const std::string& destination,
        const VehicleProfile& profile,
        const std::vector<Criterion>& criteria = {
            Criterion::Distance,
            Criterion::Time,
            Criterion::Fuel,
            Criterion::Tolls,
            Criterion::TotalCost
        },
        bool capture_trace = false,
        std::size_t max_trace_events = 2000,
        std::size_t max_settled_states = 2000000) const;

    [[nodiscard]] NetworkSummary summary(const std::string& category = "I") const;

    [[nodiscard]] const std::vector<NetworkNode>& nodes() const noexcept { return nodes_; }
    [[nodiscard]] const std::vector<NetworkEdge>& edges() const noexcept { return edges_; }
    [[nodiscard]] const std::vector<std::vector<AdjacencyNode>>& adjacency() const noexcept { return outgoing_; }

private:
    std::vector<NetworkNode> nodes_;
    std::vector<NetworkEdge> edges_;
    std::unordered_map<std::string, std::size_t> node_index_;
    std::vector<std::vector<AdjacencyNode>> outgoing_;
    std::vector<std::vector<AdjacencyNode>> incoming_;

    struct Prefix {
        std::unordered_map<std::size_t, std::size_t> next;
        std::size_t failure = 0;
        bool forbidden = false;
    };
    std::vector<Prefix> prefixes_;

    [[nodiscard]] std::optional<std::int64_t> edge_toll_cost(const NetworkEdge& e,
                                                             const std::string& category) const;
    static void validate_profile(const VehicleProfile& profile);
};

}  // namespace pera
