// ============================================================================
// UNIVERSIDAD POPULAR DEL CESAR · INGENIERÍA DE SISTEMAS · ESTRUCTURA DE DATOS
// PARCIAL 3 (2026-2) · PERA — Programa Estadístico de Rutas de Automóviles
// Integrantes: Donaldo Noriega, William Peñaranda, Edinson Olivero
// Archivo fuente autocontenido C++20 (sin dependencias externas).
// Compilar:
//   g++ -std=c++20 -O2 Parcial_3_DN-WP-EO.cpp -o pera_cli
//   (o en Windows MSVC: cl /std:c++20 /EHsc /utf-8 /O2 Parcial_3_DN-WP-EO.cpp)
// Ejecutar interactivo (elegir cargar JSON o iniciar vacío):
//   ./pera_cli
// Ejecutar resumen y ruta directo:
//   ./pera_cli --load pera_colombia_capitales_v1.json --summary
//   ./pera_cli --load pera_colombia_capitales_v1.json --route valledupar barranquilla --eff 12.5 --price 4000
// ============================================================================



// ==================== ARITMÉTICA EXACTA DE COMBUSTIBLE (INT64) (core_cpp/fuel_cost.h) ====================
#include <cstdint>
#include <stdexcept>

inline std::int64_t fuel_cost_cent(std::int64_t distance_m,
                           std::int64_t efficiency_m_per_l,
                           std::int64_t price_cent_per_l) {
    if (distance_m < 0 || distance_m > 5'000'000 ||
        efficiency_m_per_l < 100 || efficiency_m_per_l > 1'000'000 ||
        price_cent_per_l < 1 || price_cent_per_l > 10'000'000) {
        throw std::invalid_argument("Numeric contract bounds exceeded");
    }
    // Bounds prove numerator <= 5e13, well within signed int64.
    const auto numerator = distance_m * price_cent_per_l;
    const auto quotient = numerator / efficiency_m_per_l;
    const auto remainder = numerator % efficiency_m_per_l;
    return quotient + (2 * remainder >= efficiency_m_per_l ? 1 : 0);
}


// ==================== COLA DE PRIORIDAD MANUAL (MIN-HEAP BINARIO) (core_cpp/min_heap.h) ====================
#include <cstddef>
#include <functional>
#include <stdexcept>
#include <utility>
#include <vector>

namespace pera {

// Manual binary min-heap implementation (no std::priority_queue dependency).
template <typename T, typename Compare = std::less<T>>
class MinHeap {
public:
    explicit MinHeap(Compare comp = Compare{}) : comp_(std::move(comp)) {}

    [[nodiscard]] bool empty() const noexcept { return data_.empty(); }
    [[nodiscard]] std::size_t size() const noexcept { return data_.size(); }

    void reserve(std::size_t capacity) { data_.reserve(capacity); }
    void clear() noexcept { data_.clear(); }

    [[nodiscard]] const T& top() const {
        if (data_.empty()) throw std::out_of_range("MinHeap is empty");
        return data_.front();
    }

    void push(const T& value) {
        data_.push_back(value);
        sift_up(data_.size() - 1);
    }

    void push(T&& value) {
        data_.push_back(std::move(value));
        sift_up(data_.size() - 1);
    }

    template <typename... Args>
    void emplace(Args&&... args) {
        data_.emplace_back(std::forward<Args>(args)...);
        sift_up(data_.size() - 1);
    }

    void pop() {
        if (data_.empty()) throw std::out_of_range("MinHeap is empty");
        if (data_.size() > 1) {
            data_.front() = std::move(data_.back());
            data_.pop_back();
            sift_down(0);
        } else {
            data_.pop_back();
        }
    }

private:
    std::vector<T> data_;
    Compare comp_;

    void sift_up(std::size_t idx) {
        while (idx > 0) {
            const std::size_t parent = (idx - 1) / 2;
            if (comp_(data_[idx], data_[parent])) {
                std::swap(data_[idx], data_[parent]);
                idx = parent;
            } else {
                break;
            }
        }
    }

    void sift_down(std::size_t idx) {
        const std::size_t n = data_.size();
        while (true) {
            const std::size_t left = 2 * idx + 1;
            const std::size_t right = left + 1;
            std::size_t smallest = idx;
            if (left < n && comp_(data_[left], data_[smallest])) smallest = left;
            if (right < n && comp_(data_[right], data_[smallest])) smallest = right;
            if (smallest == idx) break;
            std::swap(data_[idx], data_[smallest]);
            idx = smallest;
        }
    }
};

}  // namespace pera


// ==================== ESTRUCTURA DE GRAFO DIRIGIDO Y CONTRATOS (core_cpp/network_engine.h) ====================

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


// ==================== IMPLEMENTACIÓN DIJKSTRA MULTI-CRITERIO Y RESUMEN (core_cpp/network_engine.cpp) ====================

#include <algorithm>
#include <cmath>
#include <limits>
#include <queue>
#include <set>
#include <stdexcept>
#include <unordered_set>
#include <utility>

namespace pera {

std::string to_string(Criterion c) {
    switch (c) {
        case Criterion::Distance: return "distance";
        case Criterion::Time: return "time";
        case Criterion::Fuel: return "fuel";
        case Criterion::Tolls: return "tolls";
        case Criterion::TotalCost: return "total_cost";
    }
    throw std::invalid_argument("Unknown criterion");
}

Criterion criterion_from_string(const std::string& s) {
    if (s == "distance") return Criterion::Distance;
    if (s == "time") return Criterion::Time;
    if (s == "fuel") return Criterion::Fuel;
    if (s == "tolls") return Criterion::Tolls;
    if (s == "total_cost") return Criterion::TotalCost;
    throw std::invalid_argument("Unsupported criterion: " + s);
}

std::string to_string(TollCoverage tc) {
    switch (tc) {
        case TollCoverage::Unknown: return "unknown";
        case TollCoverage::Partial: return "partial";
        case TollCoverage::Verified: return "verified";
    }
    throw std::invalid_argument("Unknown toll coverage");
}

TollCoverage toll_coverage_from_string(const std::string& s) {
    if (s == "unknown") return TollCoverage::Unknown;
    if (s == "partial") return TollCoverage::Partial;
    if (s == "verified") return TollCoverage::Verified;
    throw std::invalid_argument("Unsupported toll coverage: " + s);
}

std::string to_string(RouteStatus rs) {
    switch (rs) {
        case RouteStatus::Ok: return "ok";
        case RouteStatus::Partial: return "partial";
        case RouteStatus::NoRoute: return "no_route";
        case RouteStatus::InsufficientData: return "insufficient_data";
        case RouteStatus::UnsupportedCostRule: return "unsupported_cost_rule";
    }
    throw std::invalid_argument("Unknown route status");
}

void NetworkGraph::validate_profile(const VehicleProfile& profile) {
    if (profile.efficiency_m_per_l < 100 || profile.efficiency_m_per_l > 1'000'000) {
        throw std::invalid_argument("Vehicle efficiency_m_per_l out of bounds [100, 1000000]");
    }
    if (profile.price_cent_per_l < 1 || profile.price_cent_per_l > 10'000'000) {
        throw std::invalid_argument("Fuel price_cent_per_l out of bounds [1, 10000000]");
    }
    if (profile.vehicle_category.empty()) {
        throw std::invalid_argument("Vehicle category must not be empty");
    }
}

NetworkGraph::NetworkGraph(std::vector<NetworkNode> nodes,
                           std::vector<NetworkEdge> edges,
                           const std::vector<std::vector<std::string>>& forbidden_paths)
    : nodes_(std::move(nodes)), edges_(std::move(edges)), prefixes_(1) {
    if (nodes_.size() > 1'000'000 || edges_.size() > 2'000'000 || forbidden_paths.size() > 100'000) {
        throw std::invalid_argument("Network exceeds capacity bounds");
    }

    std::sort(nodes_.begin(), nodes_.end(), [](const NetworkNode& a, const NetworkNode& b) {
        return a.id < b.id;
    });
    std::sort(edges_.begin(), edges_.end(), [](const NetworkEdge& a, const NetworkEdge& b) {
        return a.id < b.id;
    });

    outgoing_.resize(nodes_.size());
    incoming_.resize(nodes_.size());

    for (std::size_t i = 0; i < nodes_.size(); ++i) {
        const auto& n = nodes_[i];
        if (n.id.empty() || !node_index_.emplace(n.id, i).second) {
            throw std::invalid_argument("Empty or duplicate node ID");
        }
        if (!std::isfinite(n.lon) || !std::isfinite(n.lat) ||
            n.lon < -180.0 || n.lon > 180.0 || n.lat < -90.0 || n.lat > 90.0) {
            throw std::invalid_argument("Invalid node coordinates for " + n.id);
        }
    }

    std::unordered_map<std::string, std::size_t> edge_index;
    std::unordered_set<std::string> seen_passages;
    for (std::size_t i = 0; i < edges_.size(); ++i) {
        const auto& e = edges_[i];
        if (e.id.empty() || !edge_index.emplace(e.id, i).second) {
            throw std::invalid_argument("Empty or duplicate edge ID");
        }
        if (!node_index_.contains(e.from) || !node_index_.contains(e.to)) {
            throw std::invalid_argument("Edge references unknown node: " + e.id);
        }
        if (e.distance_m <= 0 || e.distance_m > 5'000'000) {
            throw std::invalid_argument("Invalid edge distance_m for " + e.id);
        }
        if (e.duration_s.has_value() && (*e.duration_s <= 0 || *e.duration_s > 50'000'000)) {
            throw std::invalid_argument("Invalid edge duration_s for " + e.id);
        }
        for (const auto& toll : e.tolls) {
            if (toll.passage_id.empty() || !seen_passages.emplace(toll.passage_id).second) {
                throw std::invalid_argument("Empty or duplicate toll passage_id: " + toll.passage_id);
            }
            if (toll.station_id.empty()) {
                throw std::invalid_argument("Empty toll station_id on edge " + e.id);
            }
            for (const auto& [cat, amount] : toll.tariffs_cop_cent) {
                if (cat.empty() || amount < 0 || amount > 100'000'000) {
                    throw std::invalid_argument("Invalid toll tariff on passage " + toll.passage_id);
                }
            }
        }
        const auto u = node_index_.at(e.from);
        const auto v = node_index_.at(e.to);
        outgoing_[u].push_back({i, v});
        incoming_[v].push_back({i, u});
    }

    // Build Aho-Corasick prefix automaton for forbidden edge sequences.
    for (const auto& path : forbidden_paths) {
        if (path.size() < 2 || path.size() > 1024) {
            throw std::invalid_argument("Invalid forbidden path length");
        }
        std::size_t state = 0;
        std::size_t previous = edges_.size();
        for (const auto& id : path) {
            auto found_edge = edge_index.find(id);
            if (found_edge == edge_index.end()) {
                throw std::invalid_argument("Forbidden path references unknown edge: " + id);
            }
            const auto edge_idx = found_edge->second;
            if (previous != edges_.size() && edges_[previous].to != edges_[edge_idx].from) {
                throw std::invalid_argument("Forbidden path is disconnected");
            }
            auto it = prefixes_[state].next.find(edge_idx);
            if (it == prefixes_[state].next.end()) {
                const auto next_state = prefixes_.size();
                prefixes_[state].next.emplace(edge_idx, next_state);
                prefixes_.emplace_back();
                state = next_state;
                if (prefixes_.size() > 1'000'000) {
                    throw std::invalid_argument("Restriction automaton exceeds capacity");
                }
            } else {
                state = it->second;
            }
            previous = edge_idx;
        }
        prefixes_[state].forbidden = true;
    }

    std::queue<std::size_t> q;
    for (const auto& [edge_idx, state] : prefixes_[0].next) {
        q.push(state);
    }
    while (!q.empty()) {
        const auto state = q.front();
        q.pop();
        for (const auto& [edge_idx, next_state] : prefixes_[state].next) {
            auto failure = prefixes_[state].failure;
            while (failure && !prefixes_[failure].next.contains(edge_idx)) {
                failure = prefixes_[failure].failure;
            }
            auto found = prefixes_[failure].next.find(edge_idx);
            prefixes_[next_state].failure = (found == prefixes_[failure].next.end()) ? 0 : found->second;
            prefixes_[next_state].forbidden =
                prefixes_[next_state].forbidden || prefixes_[prefixes_[next_state].failure].forbidden;
            q.push(next_state);
        }
    }
}

std::optional<std::int64_t> NetworkGraph::edge_toll_cost(const NetworkEdge& e,
                                                         const std::string& category) const {
    if (e.toll_coverage != TollCoverage::Verified) {
        return std::nullopt;
    }
    std::int64_t total = 0;
    const auto max_i64 = std::numeric_limits<std::int64_t>::max();
    for (const auto& toll : e.tolls) {
        // R03 / T23: A deactivated toll passage invalidates verified cost coverage unless removed via review.
        if (!toll.active) {
            return std::nullopt;
        }
        auto it = toll.tariffs_cop_cent.find(category);
        if (it == toll.tariffs_cop_cent.end()) {
            return std::nullopt;
        }
        if (total > max_i64 - it->second) {
            throw std::overflow_error("Toll cost accumulation overflow");
        }
        total += it->second;
    }
    return total;
}

RouteResult NetworkGraph::query(const std::string& origin,
                                const std::string& destination,
                                Criterion criterion,
                                const VehicleProfile& profile,
                                bool capture_trace,
                                std::size_t max_trace_events,
                                std::size_t max_settled_states) const {
    validate_profile(profile);
    if (max_settled_states == 0 || max_settled_states > 2'000'000) {
        throw std::invalid_argument("Invalid search budget");
    }

    auto origin_it = node_index_.find(origin);
    auto dest_it = node_index_.find(destination);
    if (origin_it == node_index_.end() || dest_it == node_index_.end()) {
        throw std::invalid_argument("Unknown origin or destination node");
    }
    const auto origin_idx = origin_it->second;
    const auto dest_idx = dest_it->second;
    if (!nodes_[origin_idx].active || !nodes_[dest_idx].active) {
        throw std::invalid_argument("Origin or destination node is inactive");
    }

    RouteResult result;
    result.criterion = criterion;

    // T06: Origin == destination returns empty path with four zero totals.
    if (origin_idx == dest_idx) {
        result.status = RouteStatus::Ok;
        result.message = "Origen y destino coinciden";
        result.node_ids = {origin};
        result.distance_m = 0;
        result.duration_s = 0;
        result.fuel_liters = 0.0;
        result.fuel_cost_cent = 0;
        result.toll_cost_cent = 0;
        result.total_cost_cent = 0;
        return result;
    }

    // Forward reachability over active subgraph.
    std::vector<bool> from_origin(nodes_.size(), false);
    {
        std::queue<std::size_t> q;
        from_origin[origin_idx] = true;
        q.push(origin_idx);
        while (!q.empty()) {
            const auto u = q.front();
            q.pop();
            for (const auto& adj : outgoing_[u]) {
                const auto& e = edges_[adj.edge_index];
                if (!e.active || !nodes_[adj.to_node_index].active) continue;
                if (!from_origin[adj.to_node_index]) {
                    from_origin[adj.to_node_index] = true;
                    q.push(adj.to_node_index);
                }
            }
        }
    }

    if (!from_origin[dest_idx]) {
        result.status = RouteStatus::NoRoute;
        result.message = "Sin ruta terrestre disponible en la red activa";
        return result;
    }

    // Backward reachability over active subgraph to determine relevant edges.
    std::vector<bool> to_dest(nodes_.size(), false);
    {
        std::queue<std::size_t> q;
        to_dest[dest_idx] = true;
        q.push(dest_idx);
        while (!q.empty()) {
            const auto v = q.front();
            q.pop();
            for (const auto& adj : incoming_[v]) {
                const auto& e = edges_[adj.edge_index];
                if (!e.active || !nodes_[adj.to_node_index].active) continue;
                if (!to_dest[adj.to_node_index]) {
                    to_dest[adj.to_node_index] = true;
                    q.push(adj.to_node_index);
                }
            }
        }
    }

    // Check criterion admissibility on every relevant edge (T07, T25, R04, R22).
    if (criterion == Criterion::Time || criterion == Criterion::Tolls || criterion == Criterion::TotalCost) {
        std::vector<std::string> unsupported_edges;
        std::vector<std::string> missing_edges;
        for (std::size_t i = 0; i < edges_.size(); ++i) {
            const auto& e = edges_[i];
            if (!e.active) continue;
            const auto u = node_index_.at(e.from);
            const auto v = node_index_.at(e.to);
            if (!nodes_[u].active || !nodes_[v].active) continue;
            if (!from_origin[u] || !to_dest[v]) continue;

            if (criterion == Criterion::Time && !e.duration_s.has_value()) {
                missing_edges.push_back(e.id);
            }
            if (criterion == Criterion::Tolls || criterion == Criterion::TotalCost) {
                if (e.unsupported_cost_rule) {
                    unsupported_edges.push_back(e.id);
                } else if (!edge_toll_cost(e, profile.vehicle_category).has_value()) {
                    missing_edges.push_back(e.id);
                }
            }
        }
        if (!unsupported_edges.empty()) {
            result.status = RouteStatus::UnsupportedCostRule;
            result.message = "Existen reglas tarifarias no aditivas (dependientes de historial/ventana) en alternativas relevantes";
            for (const auto& id : unsupported_edges) {
                result.warnings.push_back("Regla no soportada en tramo: " + id);
            }
            return result;
        }
        if (!missing_edges.empty()) {
            result.status = RouteStatus::InsufficientData;
            result.message = (criterion == Criterion::Time)
                ? "Faltan tiempos estimados en uno o más tramos relevantes"
                : "Faltan tarifas o cobertura verificada de peajes en uno o más tramos relevantes";
            for (const auto& id : missing_edges) {
                result.warnings.push_back("Dato faltante en tramo: " + id);
            }
            return result;
        }
    }

    // Dijkstra over (node, prefix_state) using manual MinHeap.
    struct Label {
        std::size_t node;
        std::size_t prefix;
        std::size_t parent;
        std::size_t edge;
        std::int64_t cost;
    };
    struct QueueEntry {
        std::int64_t cost;
        std::size_t label_index;
        bool operator<(const QueueEntry& other) const noexcept {
            if (cost != other.cost) return cost < other.cost;
            return label_index < other.label_index;
        }
    };

    const auto infinity = std::numeric_limits<std::int64_t>::max();
    const auto sentinel = edges_.size();
    std::vector<Label> labels{{origin_idx, 0, 0, sentinel, 0}};
    std::unordered_map<std::uint64_t, std::size_t> state_to_label;
    const auto prefix_count = static_cast<std::uint64_t>(prefixes_.size());
    auto state_key = [&](std::size_t node_i, std::size_t pref_i) -> std::uint64_t {
        return static_cast<std::uint64_t>(node_i) * prefix_count + static_cast<std::uint64_t>(pref_i);
    };
    state_to_label.emplace(state_key(origin_idx, 0), 0);

    MinHeap<QueueEntry> heap;
    heap.emplace(QueueEntry{0, 0});

    std::size_t trace_step = 0;
    auto push_trace = [&](const std::string& kind, const std::string& nid,
                          const std::string& eid, std::int64_t weight) {
        if (!capture_trace) return;
        if (result.trace.size() >= max_trace_events) {
            result.trace_truncated = true;
            return;
        }
        result.trace.push_back({++trace_step, kind, nid, eid, weight});
    };

    auto edge_weight = [&](const NetworkEdge& e) -> std::int64_t {
        switch (criterion) {
            case Criterion::Distance:
                return e.distance_m;
            case Criterion::Time:
                return *e.duration_s;
            case Criterion::Fuel:
                return fuel_cost_cent(e.distance_m, profile.efficiency_m_per_l, profile.price_cent_per_l);
            case Criterion::Tolls:
                return *edge_toll_cost(e, profile.vehicle_category);
            case Criterion::TotalCost: {
                const auto f = fuel_cost_cent(e.distance_m, profile.efficiency_m_per_l, profile.price_cent_per_l);
                const auto t = *edge_toll_cost(e, profile.vehicle_category);
                if (f > infinity - t) throw std::overflow_error("Edge total cost overflow");
                return f + t;
            }
        }
        throw std::invalid_argument("Unknown criterion");
    };

    std::optional<std::size_t> goal_label;

    while (!heap.empty()) {
        const auto current = heap.top();
        heap.pop();
        const auto label = labels[current.label_index];
        if (current.cost != label.cost) continue;

        if (++result.settled_states > max_settled_states) {
            throw std::runtime_error("Search budget exceeded");
        }

        const std::string arrived_edge = (label.edge == sentinel) ? "" : edges_[label.edge].id;
        if (label.node == dest_idx) {
            push_trace("goal", nodes_[label.node].id, arrived_edge, label.cost);
            goal_label = current.label_index;
            break;
        }

        push_trace("pop", nodes_[label.node].id, arrived_edge, label.cost);

        for (const auto& adj : outgoing_[label.node]) {
            const auto& e = edges_[adj.edge_index];
            if (!e.active || !nodes_[adj.to_node_index].active) continue;
            if (!to_dest[adj.to_node_index]) continue;

            auto next_prefix = label.prefix;
            while (next_prefix && !prefixes_[next_prefix].next.contains(adj.edge_index)) {
                next_prefix = prefixes_[next_prefix].failure;
            }
            auto match = prefixes_[next_prefix].next.find(adj.edge_index);
            next_prefix = (match == prefixes_[next_prefix].next.end()) ? 0 : match->second;
            if (prefixes_[next_prefix].forbidden) {
                push_trace("skip_forbidden", nodes_[adj.to_node_index].id, e.id, label.cost);
                continue;
            }

            const auto w = edge_weight(e);
            if (label.cost > infinity - w) {
                throw std::overflow_error("Weight accumulation overflow");
            }
            const auto candidate = label.cost + w;
            const auto sk = state_key(adj.to_node_index, next_prefix);
            auto [pos, inserted] = state_to_label.emplace(sk, labels.size());
            if (inserted) {
                if (labels.size() >= 2'000'000) {
                    throw std::runtime_error("Search state capacity exceeded");
                }
                labels.push_back({adj.to_node_index, next_prefix, current.label_index, adj.edge_index, candidate});
                heap.emplace(QueueEntry{candidate, pos->second});
                push_trace("relax", nodes_[adj.to_node_index].id, e.id, candidate);
            } else if (candidate < labels[pos->second].cost) {
                auto& existing = labels[pos->second];
                existing.cost = candidate;
                existing.parent = current.label_index;
                existing.edge = adj.edge_index;
                heap.emplace(QueueEntry{candidate, pos->second});
                push_trace("relax", nodes_[adj.to_node_index].id, e.id, candidate);
            }
        }
    }

    if (!goal_label.has_value()) {
        result.status = RouteStatus::NoRoute;
        result.message = "No existe recorrido permitido respetando restricciones de giro";
        return result;
    }

    // Reconstruct edge_ids and node_ids from goal back to origin.
    std::vector<std::size_t> chosen_edge_indices;
    std::vector<std::string> reversed_nodes;
    for (auto s = *goal_label; labels[s].edge != sentinel; s = labels[s].parent) {
        chosen_edge_indices.push_back(labels[s].edge);
        reversed_nodes.push_back(nodes_[labels[s].node].id);
    }
    std::reverse(chosen_edge_indices.begin(), chosen_edge_indices.end());
    result.node_ids = {origin};
    result.node_ids.insert(result.node_ids.end(), reversed_nodes.rbegin(), reversed_nodes.rend());

    // Compute ALL indicators over the exact same chosen_edge_indices (R05, R19, T01, T11).
    std::int64_t total_dist = 0;
    std::int64_t total_dur = 0;
    bool all_durations_known = true;
    std::int64_t total_fuel_cent = 0;
    std::int64_t total_tolls_cent = 0;
    bool all_tolls_known = true;
    bool has_unsupported = false;

    for (const auto e_idx : chosen_edge_indices) {
        const auto& e = edges_[e_idx];
        result.edge_ids.push_back(e.id);

        if (total_dist > infinity - e.distance_m) throw std::overflow_error("Distance overflow");
        total_dist += e.distance_m;

        const auto f_edge = fuel_cost_cent(e.distance_m, profile.efficiency_m_per_l, profile.price_cent_per_l);
        if (total_fuel_cent > infinity - f_edge) throw std::overflow_error("Fuel cost overflow");
        total_fuel_cent += f_edge;

        if (e.duration_s.has_value()) {
            if (total_dur > infinity - *e.duration_s) throw std::overflow_error("Duration overflow");
            total_dur += *e.duration_s;
        } else {
            all_durations_known = false;
            result.warnings.push_back("Tiempo desconocido en tramo: " + e.id);
        }

        if (e.unsupported_cost_rule) {
            has_unsupported = true;
            all_tolls_known = false;
            result.warnings.push_back(
                e.unsupported_rule_note.empty()
                    ? ("Regla tarifaria especial no aditiva en tramo: " + e.id)
                    : e.unsupported_rule_note);
        } else {
            const auto t_edge = edge_toll_cost(e, profile.vehicle_category);
            if (t_edge.has_value()) {
                if (total_tolls_cent > infinity - *t_edge) throw std::overflow_error("Toll overflow");
                total_tolls_cent += *t_edge;
                for (const auto& toll : e.tolls) {
                    const auto amount = toll.tariffs_cop_cent.at(profile.vehicle_category);
                    result.charged_tolls.push_back({toll.passage_id, toll.station_id, toll.name, e.id, amount});
                }
            } else {
                all_tolls_known = false;
                result.warnings.push_back("Tarifa o cobertura de peajes incompleta en tramo: " + e.id);
            }
        }
    }

    result.distance_m = total_dist;
    result.fuel_liters = static_cast<double>(total_dist) / static_cast<double>(profile.efficiency_m_per_l);
    result.fuel_cost_cent = total_fuel_cent;

    if (all_durations_known) {
        result.duration_s = total_dur;
    }
    if (all_tolls_known && !has_unsupported) {
        result.toll_cost_cent = total_tolls_cent;
        if (total_fuel_cent > infinity - total_tolls_cent) throw std::overflow_error("Total cost overflow");
        result.total_cost_cent = total_fuel_cent + total_tolls_cent;
    } else {
        // Never return partial charged_tolls as if they were the full toll total.
        result.toll_cost_cent = std::nullopt;
        result.total_cost_cent = std::nullopt;
    }

    if (all_durations_known && all_tolls_known && !has_unsupported) {
        result.status = RouteStatus::Ok;
        result.message = "Recorrido calculado con cobertura completa";
    } else {
        result.status = RouteStatus::Partial;
        result.message = "Recorrido calculado; algunos indicadores no están completos en todos los tramos";
    }

    return result;
}

std::vector<RouteResult> NetworkGraph::compare_all(const std::string& origin,
                                                   const std::string& destination,
                                                   const VehicleProfile& profile,
                                                   const std::vector<Criterion>& criteria,
                                                   bool capture_trace,
                                                   std::size_t max_trace_events,
                                                   std::size_t max_settled_states) const {
    std::vector<RouteResult> out;
    out.reserve(criteria.size());
    for (const auto c : criteria) {
        out.push_back(query(origin, destination, c, profile, capture_trace, max_trace_events, max_settled_states));
    }
    return out;
}

NetworkSummary NetworkGraph::summary(const std::string& category) const {
    NetworkSummary s;
    s.total_nodes = nodes_.size();
    s.total_edges = edges_.size();

    std::vector<std::int64_t> distances;
    std::vector<std::int64_t> toll_amounts;
    std::set<std::string> unique_stations;

    for (std::size_t i = 0; i < nodes_.size(); ++i) {
        const auto& n = nodes_[i];
        if (n.active) ++s.active_nodes;
        if (n.is_capital) {
            ++s.total_capitals;
            if (n.active) {
                ++s.active_capitals;
                bool has_active_edge = false;
                for (const auto& adj : outgoing_[i]) {
                    if (edges_[adj.edge_index].active && nodes_[adj.to_node_index].active) {
                        has_active_edge = true;
                        break;
                    }
                }
                if (!has_active_edge) {
                    for (const auto& adj : incoming_[i]) {
                        if (edges_[adj.edge_index].active && nodes_[adj.to_node_index].active) {
                            has_active_edge = true;
                            break;
                        }
                    }
                }
                if (has_active_edge) ++s.road_connected_capitals;
            }
        }
    }

    for (const auto& e : edges_) {
        const auto u = node_index_.at(e.from);
        const auto v = node_index_.at(e.to);
        if (!e.active || !nodes_[u].active || !nodes_[v].active) continue;
        ++s.active_edges;
        distances.push_back(e.distance_m);

        if (e.duration_s.has_value()) {
            ++s.timed_edges;
        } else {
            ++s.excluded_null_durations;
        }

        if (e.toll_coverage == TollCoverage::Verified) {
            ++s.verified_toll_edges;
        }

        for (const auto& toll : e.tolls) {
            if (!toll.active) continue;
            ++s.total_toll_passages;
            unique_stations.insert(toll.station_id);
            auto it = toll.tariffs_cop_cent.find(category);
            if (it != toll.tariffs_cop_cent.end()) {
                toll_amounts.push_back(it->second);
            } else {
                ++s.excluded_null_tolls;
            }
        }
    }
    s.unique_toll_stations = unique_stations.size();

    // Weakly connected components among active nodes.
    std::vector<bool> visited(nodes_.size(), false);
    for (std::size_t i = 0; i < nodes_.size(); ++i) {
        if (!nodes_[i].active || visited[i]) continue;
        ++s.weakly_connected_components;
        std::queue<std::size_t> q;
        visited[i] = true;
        q.push(i);
        while (!q.empty()) {
            const auto u = q.front();
            q.pop();
            for (const auto& adj : outgoing_[u]) {
                if (!edges_[adj.edge_index].active || !nodes_[adj.to_node_index].active) continue;
                if (!visited[adj.to_node_index]) {
                    visited[adj.to_node_index] = true;
                    q.push(adj.to_node_index);
                }
            }
            for (const auto& adj : incoming_[u]) {
                if (!edges_[adj.edge_index].active || !nodes_[adj.to_node_index].active) continue;
                if (!visited[adj.to_node_index]) {
                    visited[adj.to_node_index] = true;
                    q.push(adj.to_node_index);
                }
            }
        }
    }

    auto compute_stats = [](std::vector<std::int64_t>& vals,
                            std::optional<std::int64_t>& out_min,
                            std::optional<std::int64_t>& out_max,
                            std::optional<double>& out_mean,
                            std::optional<double>& out_median) {
        if (vals.empty()) return;
        std::sort(vals.begin(), vals.end());
        out_min = vals.front();
        out_max = vals.back();
        double sum = 0.0;
        for (const auto x : vals) sum += static_cast<double>(x);
        out_mean = sum / static_cast<double>(vals.size());
        const auto mid = vals.size() / 2;
        if (vals.size() % 2 == 1) {
            out_median = static_cast<double>(vals[mid]);
        } else {
            out_median = (static_cast<double>(vals[mid - 1]) + static_cast<double>(vals[mid])) / 2.0;
        }
    };

    compute_stats(distances, s.min_edge_distance_m, s.max_edge_distance_m,
                  s.mean_edge_distance_m, s.median_edge_distance_m);
    compute_stats(toll_amounts, s.min_toll_cent, s.max_toll_cent,
                  s.mean_toll_cent, s.median_toll_cent);

    return s;
}

}  // namespace pera


// ==================== SERIALIZADOR Y PARSER JSON CANÓNICO (SIN DEPENDENCIAS) (core_cpp/json_io.h) ====================

#include <cctype>
#include <cmath>
#include <cstdint>
#include <fstream>
#include <iomanip>
#include <map>
#include <sstream>
#include <stdexcept>
#include <string>
#include <variant>
#include <vector>

namespace pera::json {

struct Value;
using Array = std::vector<Value>;
using Object = std::map<std::string, Value>;

struct Value {
    using Storage = std::variant<std::nullptr_t, bool, std::int64_t, double, std::string, Array, Object>;
    Storage data = nullptr;

    Value() = default;
    Value(std::nullptr_t) : data(nullptr) {}
    Value(bool b) : data(b) {}
    Value(std::int64_t i) : data(i) {}
    Value(int i) : data(static_cast<std::int64_t>(i)) {}
    Value(double d) : data(d) {}
    Value(std::string s) : data(std::move(s)) {}
    Value(const char* s) : data(std::string(s)) {}
    Value(Array a) : data(std::move(a)) {}
    Value(Object o) : data(std::move(o)) {}

    [[nodiscard]] bool is_null() const { return std::holds_alternative<std::nullptr_t>(data); }
    [[nodiscard]] bool is_bool() const { return std::holds_alternative<bool>(data); }
    [[nodiscard]] bool is_int() const { return std::holds_alternative<std::int64_t>(data); }
    [[nodiscard]] bool is_double() const { return std::holds_alternative<double>(data); }
    [[nodiscard]] bool is_number() const { return is_int() || is_double(); }
    [[nodiscard]] bool is_string() const { return std::holds_alternative<std::string>(data); }
    [[nodiscard]] bool is_array() const { return std::holds_alternative<Array>(data); }
    [[nodiscard]] bool is_object() const { return std::holds_alternative<Object>(data); }

    [[nodiscard]] bool as_bool() const { return std::get<bool>(data); }
    [[nodiscard]] std::int64_t as_int() const {
        if (is_int()) return std::get<std::int64_t>(data);
        if (is_double()) {
            const double d = std::get<double>(data);
            if (std::floor(d) == d) return static_cast<std::int64_t>(d);
        }
        throw std::runtime_error("JSON value is not an integer");
    }
    [[nodiscard]] double as_double() const {
        if (is_double()) return std::get<double>(data);
        if (is_int()) return static_cast<double>(std::get<std::int64_t>(data));
        throw std::runtime_error("JSON value is not a number");
    }
    [[nodiscard]] const std::string& as_string() const { return std::get<std::string>(data); }
    [[nodiscard]] const Array& as_array() const { return std::get<Array>(data); }
    [[nodiscard]] const Object& as_object() const { return std::get<Object>(data); }
    [[nodiscard]] Array& as_array() { return std::get<Array>(data); }
    [[nodiscard]] Object& as_object() { return std::get<Object>(data); }
};

class Parser {
public:
    explicit Parser(const std::string& src) : src_(src) {}

    Value parse() {
        skip_ws();
        Value v = parse_value();
        skip_ws();
        if (pos_ != src_.size()) throw std::runtime_error("Trailing characters in JSON");
        return v;
    }

private:
    const std::string& src_;
    std::size_t pos_ = 0;

    void skip_ws() {
        while (pos_ < src_.size() && std::isspace(static_cast<unsigned char>(src_[pos_]))) ++pos_;
    }

    char peek() const {
        if (pos_ >= src_.size()) throw std::runtime_error("Unexpected end of JSON");
        return src_[pos_];
    }

    char get() {
        if (pos_ >= src_.size()) throw std::runtime_error("Unexpected end of JSON");
        return src_[pos_++];
    }

    Value parse_value() {
        skip_ws();
        const char c = peek();
        if (c == '{') return parse_object();
        if (c == '[') return parse_array();
        if (c == '"') return Value(parse_string());
        if (c == 't') return parse_literal("true", Value(true));
        if (c == 'f') return parse_literal("false", Value(false));
        if (c == 'n') return parse_literal("null", Value(nullptr));
        if (c == '-' || std::isdigit(static_cast<unsigned char>(c))) return parse_number();
        throw std::runtime_error(std::string("Unexpected JSON token: ") + c);
    }

    Value parse_literal(const char* lit, Value val) {
        for (const char* p = lit; *p; ++p) {
            if (get() != *p) throw std::runtime_error(std::string("Expected literal ") + lit);
        }
        return val;
    }

    static void append_utf8(std::string& out, std::uint32_t cp) {
        if (cp <= 0x7F) {
            out.push_back(static_cast<char>(cp));
        } else if (cp <= 0x7FF) {
            out.push_back(static_cast<char>(0xC0 | (cp >> 6)));
            out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
        } else if (cp <= 0xFFFF) {
            out.push_back(static_cast<char>(0xE0 | (cp >> 12)));
            out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
            out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
        } else {
            out.push_back(static_cast<char>(0xF0 | (cp >> 18)));
            out.push_back(static_cast<char>(0x80 | ((cp >> 12) & 0x3F)));
            out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
            out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
        }
    }

    std::uint32_t parse_hex4() {
        std::uint32_t code = 0;
        for (int i = 0; i < 4; ++i) {
            const char h = get();
            code <<= 4;
            if (h >= '0' && h <= '9') code |= static_cast<std::uint32_t>(h - '0');
            else if (h >= 'a' && h <= 'f') code |= static_cast<std::uint32_t>(10 + h - 'a');
            else if (h >= 'A' && h <= 'F') code |= static_cast<std::uint32_t>(10 + h - 'A');
            else throw std::runtime_error("Invalid hex escape in JSON string");
        }
        return code;
    }

    std::string parse_string() {
        if (get() != '"') throw std::runtime_error("Expected '\"'");
        std::string out;
        while (true) {
            const char c = get();
            if (c == '"') break;
            if (c == '\\') {
                const char esc = get();
                switch (esc) {
                    case '"': out.push_back('"'); break;
                    case '\\': out.push_back('\\'); break;
                    case '/': out.push_back('/'); break;
                    case 'b': out.push_back('\b'); break;
                    case 'f': out.push_back('\f'); break;
                    case 'n': out.push_back('\n'); break;
                    case 'r': out.push_back('\r'); break;
                    case 't': out.push_back('\t'); break;
                    case 'u': {
                        std::uint32_t cp = parse_hex4();
                        if (cp >= 0xD800 && cp <= 0xDBFF) {
                            if (get() != '\\' || get() != 'u') throw std::runtime_error("Invalid UTF-16 surrogate");
                            const std::uint32_t low = parse_hex4();
                            if (low < 0xDC00 || low > 0xDFFF) throw std::runtime_error("Invalid UTF-16 low surrogate");
                            cp = 0x10000 + (((cp - 0xD800) << 10) | (low - 0xDC00));
                        }
                        append_utf8(out, cp);
                        break;
                    }
                    default: throw std::runtime_error("Invalid escape sequence in JSON string");
                }
            } else {
                out.push_back(c);
            }
        }
        return out;
    }

    Value parse_number() {
        const std::size_t start = pos_;
        bool is_float = false;
        if (peek() == '-') ++pos_;
        while (pos_ < src_.size() && std::isdigit(static_cast<unsigned char>(src_[pos_]))) ++pos_;
        if (pos_ < src_.size() && src_[pos_] == '.') {
            is_float = true;
            ++pos_;
            while (pos_ < src_.size() && std::isdigit(static_cast<unsigned char>(src_[pos_]))) ++pos_;
        }
        if (pos_ < src_.size() && (src_[pos_] == 'e' || src_[pos_] == 'E')) {
            is_float = true;
            ++pos_;
            if (pos_ < src_.size() && (src_[pos_] == '+' || src_[pos_] == '-')) ++pos_;
            while (pos_ < src_.size() && std::isdigit(static_cast<unsigned char>(src_[pos_]))) ++pos_;
        }
        const std::string token = src_.substr(start, pos_ - start);
        if (is_float) return Value(std::stod(token));
        return Value(static_cast<std::int64_t>(std::stoll(token)));
    }

    Value parse_array() {
        if (get() != '[') throw std::runtime_error("Expected '['");
        Array arr;
        skip_ws();
        if (peek() == ']') {
            ++pos_;
            return Value(std::move(arr));
        }
        while (true) {
            arr.push_back(parse_value());
            skip_ws();
            const char c = get();
            if (c == ']') break;
            if (c != ',') throw std::runtime_error("Expected ',' or ']' in array");
        }
        return Value(std::move(arr));
    }

    Value parse_object() {
        if (get() != '{') throw std::runtime_error("Expected '{'");
        Object obj;
        skip_ws();
        if (peek() == '}') {
            ++pos_;
            return Value(std::move(obj));
        }
        while (true) {
            skip_ws();
            std::string key = parse_string();
            skip_ws();
            if (get() != ':') throw std::runtime_error("Expected ':' in object");
            obj.emplace(std::move(key), parse_value());
            skip_ws();
            const char c = get();
            if (c == '}') break;
            if (c != ',') throw std::runtime_error("Expected ',' or '}' in object");
        }
        return Value(std::move(obj));
    }
};

inline Value parse(const std::string& src) { return Parser(src).parse(); }

inline void write_escaped_string(std::ostream& os, const std::string& s) {
    os << '"';
    for (unsigned char c : s) {
        switch (c) {
            case '"': os << "\\\""; break;
            case '\\': os << "\\\\"; break;
            case '\b': os << "\\b"; break;
            case '\f': os << "\\f"; break;
            case '\n': os << "\\n"; break;
            case '\r': os << "\\r"; break;
            case '\t': os << "\\t"; break;
            default:
                if (c < 0x20) {
                    os << "\\u" << std::hex << std::setw(4) << std::setfill('0') << static_cast<int>(c) << std::dec;
                } else {
                    os << static_cast<char>(c);
                }
        }
    }
    os << '"';
}

inline void dump_to(std::ostream& os, const Value& v, int indent = 2, int depth = 0) {
    if (v.is_null()) {
        os << "null";
    } else if (v.is_bool()) {
        os << (v.as_bool() ? "true" : "false");
    } else if (v.is_int()) {
        os << v.as_int();
    } else if (v.is_double()) {
        std::ostringstream oss;
        oss << std::setprecision(12) << v.as_double();
        os << oss.str();
    } else if (v.is_string()) {
        write_escaped_string(os, v.as_string());
    } else if (v.is_array()) {
        const auto& arr = v.as_array();
        if (arr.empty()) {
            os << "[]";
            return;
        }
        os << '[';
        for (std::size_t i = 0; i < arr.size(); ++i) {
            if (i > 0) os << ',';
            if (indent > 0) os << '\n' << std::string(static_cast<std::size_t>((depth + 1) * indent), ' ');
            dump_to(os, arr[i], indent, depth + 1);
        }
        if (indent > 0) os << '\n' << std::string(static_cast<std::size_t>(depth * indent), ' ');
        os << ']';
    } else if (v.is_object()) {
        const auto& obj = v.as_object();
        if (obj.empty()) {
            os << "{}";
            return;
        }
        os << '{';
        std::size_t i = 0;
        for (const auto& [k, val] : obj) {
            if (i++ > 0) os << ',';
            if (indent > 0) os << '\n' << std::string(static_cast<std::size_t>((depth + 1) * indent), ' ');
            write_escaped_string(os, k);
            os << (indent > 0 ? ": " : ":");
            dump_to(os, val, indent, depth + 1);
        }
        if (indent > 0) os << '\n' << std::string(static_cast<std::size_t>(depth * indent), ' ');
        os << '}';
    }
}

inline std::string dumps(const Value& v, int indent = 2) {
    std::ostringstream oss;
    dump_to(oss, v, indent, 0);
    return oss.str();
}

// Canonical PERA dataset serialization/deserialization (schema_version: "1.0").
struct CanonicalDataset {
    std::string schema_version = "1.0";
    std::string dataset_id = "pera_manual_session";
    std::string revision_id = "rev-1";
    std::string created_at = "2026-11-27T00:00:00-05:00";
    std::vector<NetworkNode> nodes;
    std::vector<NetworkEdge> edges;
    std::vector<std::vector<std::string>> forbidden_paths;
};

inline std::string get_str(const Object& obj, const std::string& key, const std::string& def = "") {
    auto it = obj.find(key);
    if (it == obj.end() || it->second.is_null()) return def;
    return it->second.as_string();
}

inline bool get_bool(const Object& obj, const std::string& key, bool def = false) {
    auto it = obj.find(key);
    if (it == obj.end() || it->second.is_null()) return def;
    return it->second.as_bool();
}

inline CanonicalDataset dataset_from_json(const Value& root) {
    if (!root.is_object()) throw std::runtime_error("Canonical dataset root must be an object");
    const auto& obj = root.as_object();
    CanonicalDataset ds;
    ds.schema_version = get_str(obj, "schema_version", "1.0");
    if (ds.schema_version != "1.0") {
        throw std::runtime_error("Unsupported schema_version: " + ds.schema_version);
    }
    ds.dataset_id = get_str(obj, "dataset_id", ds.dataset_id);
    ds.revision_id = get_str(obj, "revision_id", ds.revision_id);
    ds.created_at = get_str(obj, "created_at", ds.created_at);

    if (auto it = obj.find("nodes"); it != obj.end() && it->second.is_array()) {
        for (const auto& item : it->second.as_array()) {
            const auto& o = item.as_object();
            NetworkNode n;
            n.id = get_str(o, "id");
            n.name = get_str(o, "name", n.id);
            n.department = get_str(o, "department");
            n.divipola_code = get_str(o, "divipola_code");
            n.kind = get_str(o, "kind", "city");
            if (auto lo = o.find("lon"); lo != o.end() && lo->second.is_number()) n.lon = lo->second.as_double();
            if (auto la = o.find("lat"); la != o.end() && la->second.is_number()) n.lat = la->second.as_double();
            n.is_capital = get_bool(o, "is_capital", false);
            n.active = get_bool(o, "active", true);
            ds.nodes.push_back(std::move(n));
        }
    }

    if (auto it = obj.find("edges"); it != obj.end() && it->second.is_array()) {
        for (const auto& item : it->second.as_array()) {
            const auto& o = item.as_object();
            NetworkEdge e;
            e.id = get_str(o, "id");
            e.from = get_str(o, "from");
            e.to = get_str(o, "to");
            e.name = get_str(o, "name");
            e.corridor_code = get_str(o, "corridor_code");
            e.source = get_str(o, "source");
            e.distance_m = o.at("distance_m").as_int();
            if (auto d = o.find("duration_s"); d != o.end() && !d->second.is_null()) {
                e.duration_s = d->second.as_int();
            }
            e.toll_coverage = toll_coverage_from_string(get_str(o, "toll_coverage", "unknown"));
            e.unsupported_cost_rule = get_bool(o, "unsupported_cost_rule", false);
            e.unsupported_rule_note = get_str(o, "unsupported_rule_note");
            e.active = get_bool(o, "active", true);
            if (auto ts = o.find("tolls"); ts != o.end() && ts->second.is_array()) {
                for (const auto& titem : ts->second.as_array()) {
                    const auto& to = titem.as_object();
                    TollCharge tc;
                    tc.passage_id = get_str(to, "passage_id");
                    tc.station_id = get_str(to, "station_id");
                    tc.name = get_str(to, "name");
                    tc.source = get_str(to, "source");
                    tc.active = get_bool(to, "active", true);
                    if (auto tf = to.find("tariffs_cop_cent"); tf != to.end() && tf->second.is_object()) {
                        for (const auto& [cat, val] : tf->second.as_object()) {
                            if (!val.is_null()) tc.tariffs_cop_cent[cat] = val.as_int();
                        }
                    }
                    e.tolls.push_back(std::move(tc));
                }
            }
            ds.edges.push_back(std::move(e));
        }
    }

    if (auto it = obj.find("forbidden_paths"); it != obj.end() && it->second.is_array()) {
        for (const auto& p : it->second.as_array()) {
            std::vector<std::string> seq;
            for (const auto& eid : p.as_array()) seq.push_back(eid.as_string());
            ds.forbidden_paths.push_back(std::move(seq));
        }
    }
    return ds;
}

inline Value dataset_to_json(const CanonicalDataset& ds) {
    Object root;
    root["schema_version"] = ds.schema_version;
    root["dataset_id"] = ds.dataset_id;
    root["revision_id"] = ds.revision_id;
    root["created_at"] = ds.created_at;

    Array nodes_arr;
    for (const auto& n : ds.nodes) {
        Object o;
        o["id"] = n.id;
        o["name"] = n.name;
        o["department"] = n.department;
        o["divipola_code"] = n.divipola_code;
        o["kind"] = n.kind;
        o["lon"] = n.lon;
        o["lat"] = n.lat;
        o["is_capital"] = n.is_capital;
        o["active"] = n.active;
        nodes_arr.emplace_back(std::move(o));
    }
    root["nodes"] = std::move(nodes_arr);

    Array edges_arr;
    for (const auto& e : ds.edges) {
        Object o;
        o["id"] = e.id;
        o["from"] = e.from;
        o["to"] = e.to;
        o["name"] = e.name;
        o["corridor_code"] = e.corridor_code;
        o["source"] = e.source;
        o["distance_m"] = e.distance_m;
        o["duration_s"] = e.duration_s.has_value() ? Value(*e.duration_s) : Value(nullptr);
        o["toll_coverage"] = to_string(e.toll_coverage);
        o["unsupported_cost_rule"] = e.unsupported_cost_rule;
        o["unsupported_rule_note"] = e.unsupported_rule_note;
        o["active"] = e.active;
        Array tolls_arr;
        for (const auto& t : e.tolls) {
            Object to;
            to["passage_id"] = t.passage_id;
            to["station_id"] = t.station_id;
            to["name"] = t.name;
            to["source"] = t.source;
            to["active"] = t.active;
            Object tmap;
            for (const auto& [cat, amt] : t.tariffs_cop_cent) {
                tmap[cat] = amt;
            }
            to["tariffs_cop_cent"] = std::move(tmap);
            tolls_arr.emplace_back(std::move(to));
        }
        o["tolls"] = std::move(tolls_arr);
        edges_arr.emplace_back(std::move(o));
    }
    root["edges"] = std::move(edges_arr);

    Array fp_arr;
    for (const auto& p : ds.forbidden_paths) {
        Array seq;
        for (const auto& id : p) seq.emplace_back(id);
        fp_arr.emplace_back(std::move(seq));
    }
    root["forbidden_paths"] = std::move(fp_arr);

    return Value(std::move(root));
}

inline CanonicalDataset load_dataset_file(const std::string& path) {
    std::ifstream ifs(path, std::ios::binary);
    if (!ifs) throw std::runtime_error("Cannot open dataset file: " + path);
    std::ostringstream oss;
    oss << ifs.rdbuf();
    return dataset_from_json(parse(oss.str()));
}

inline void save_dataset_file(const std::string& path, const CanonicalDataset& ds) {
    // Validate structurally via NetworkGraph before persisting (R02 / R09).
    NetworkGraph validator(ds.nodes, ds.edges, ds.forbidden_paths);
    (void)validator;
    std::ofstream ofs(path, std::ios::binary | std::ios::trunc);
    if (!ofs) throw std::runtime_error("Cannot write dataset file: " + path);
    ofs << dumps(dataset_to_json(ds), 2) << "\n";
}

}  // namespace pera::json


// ==================== CONSOLA INTERACTIVA CRUD, PERSISTENCIA Y COMPARACIÓN (core_cpp/pera_cli.cpp) ====================

#include <algorithm>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <sstream>
#include <string>
#include <vector>

using namespace pera;

namespace {

std::string format_cop(std::int64_t cents) {
    const bool neg = cents < 0;
    const std::int64_t abs_c = neg ? -cents : cents;
    const std::int64_t pesos = abs_c / 100;
    const std::int64_t rem = abs_c % 100;
    std::string p = std::to_string(pesos);
    std::string grouped;
    for (std::size_t i = 0; i < p.size(); ++i) {
        if (i > 0 && (p.size() - i) % 3 == 0) grouped.push_back('.');
        grouped.push_back(p[i]);
    }
    std::ostringstream oss;
    oss << (neg ? "-$ " : "$ ") << grouped;
    if (rem != 0) {
        oss << ',' << std::setw(2) << std::setfill('0') << rem;
    }
    return oss.str();
}

std::string format_duration(std::int64_t seconds) {
    const auto mins = (seconds + 30) / 60;
    const auto h = mins / 60;
    const auto m = mins % 60;
    return std::to_string(h) + " h " + std::to_string(m) + " min";
}

std::int64_t parse_scaled_decimal(const std::string& raw, int scale_digits) {
    std::string s;
    for (char c : raw) {
        if (!std::isspace(static_cast<unsigned char>(c))) {
            s.push_back(c == ',' ? '.' : c);
        }
    }
    if (s.empty()) throw std::invalid_argument("Valor numérico vacío");
    const auto dot = s.find('.');
    std::string whole = (dot == std::string::npos) ? s : s.substr(0, dot);
    std::string frac = (dot == std::string::npos) ? "" : s.substr(dot + 1);
    if (frac.find('.') != std::string::npos || whole.empty() || static_cast<int>(frac.size()) > scale_digits) {
        throw std::invalid_argument("Formato decimal inválido: " + raw);
    }
    for (char c : whole) if (!std::isdigit(static_cast<unsigned char>(c))) throw std::invalid_argument("Número inválido");
    for (char c : frac) if (!std::isdigit(static_cast<unsigned char>(c))) throw std::invalid_argument("Número inválido");
    while (static_cast<int>(frac.size()) < scale_digits) frac.push_back('0');
    return std::stoll(whole + frac);
}

void print_summary(const NetworkGraph& g, const std::string& category) {
    const auto s = g.summary(category);
    std::cout << "\n================ PERA · RESUMEN DESCRIPTIVO (C++) ================\n";
    std::cout << "Nodos totales / activos         : " << s.total_nodes << " / " << s.active_nodes << "\n";
    std::cout << "Capitales totales / activas     : " << s.total_capitals << " / " << s.active_capitals
              << " (conectadas por vía: " << s.road_connected_capitals << ")\n";
    std::cout << "Aristas totales / activas       : " << s.total_edges << " / " << s.active_edges << "\n";
    std::cout << "Tramos con tiempo / sin tiempo  : " << s.timed_edges << " / " << s.excluded_null_durations << "\n";
    std::cout << "Tramos con cobertura peaje ok   : " << s.verified_toll_edges << "\n";
    std::cout << "Pasos de peaje / estaciones     : " << s.total_toll_passages << " / " << s.unique_toll_stations << "\n";
    std::cout << "Componentes conexas (activas)   : " << s.weakly_connected_components << "\n";
    if (s.min_edge_distance_m.has_value()) {
        std::cout << std::fixed << std::setprecision(2);
        std::cout << "Distancia por tramo (km)        : min=" << (*s.min_edge_distance_m / 1000.0)
                  << " | media=" << (*s.mean_edge_distance_m / 1000.0)
                  << " | mediana=" << (*s.median_edge_distance_m / 1000.0)
                  << " | max=" << (*s.max_edge_distance_m / 1000.0) << "\n";
    } else {
        std::cout << "Distancia por tramo (km)        : sin tramos activos\n";
    }
    if (s.min_toll_cent.has_value()) {
        std::cout << "Tarifa peaje Cat. " << category << " (COP)      : min=" << format_cop(*s.min_toll_cent)
                  << " | media=" << format_cop(static_cast<std::int64_t>(std::llround(*s.mean_toll_cent)))
                  << " | mediana=" << format_cop(static_cast<std::int64_t>(std::llround(*s.median_toll_cent)))
                  << " | max=" << format_cop(*s.max_toll_cent)
                  << " (excluidos null: " << s.excluded_null_tolls << ")\n";
    } else {
        std::cout << "Tarifa peaje Cat. " << category << " (COP)      : sin tarifas registradas\n";
    }
    std::cout << "==================================================================\n";
}

void print_comparison(const std::vector<RouteResult>& results) {
    std::cout << "\n--- Comparación multi-criterio (motor C++) ---\n";
    for (const auto& r : results) {
        std::cout << "\n[" << to_string(r.criterion) << "] estado=" << to_string(r.status)
                  << " | estados_evaluados=" << r.settled_states << "\n";
        if (!r.message.empty()) std::cout << "  Nota: " << r.message << "\n";
        if (r.status == RouteStatus::Ok || r.status == RouteStatus::Partial) {
            std::cout << std::fixed << std::setprecision(2);
            std::cout << "  Distancia   : " << (r.distance_m / 1000.0) << " km (" << r.distance_m << " m)\n";
            std::cout << "  Tiempo      : " << (r.duration_s ? format_duration(*r.duration_s) : "desconocido") << "\n";
            std::cout << "  Combustible : "
                      << (r.fuel_liters ? (std::to_string(*r.fuel_liters).substr(0, 6) + " L") : "N/A")
                      << " · " << (r.fuel_cost_cent ? format_cop(*r.fuel_cost_cent) : "N/A") << "\n";
            std::cout << "  Peajes      : " << (r.toll_cost_cent ? format_cop(*r.toll_cost_cent) : "desconocido")
                      << " (" << r.charged_tolls.size() << " cobros)\n";
            std::cout << "  Costo total : " << (r.total_cost_cent ? format_cop(*r.total_cost_cent) : "desconocido") << "\n";
            std::cout << "  Nodos       : ";
            for (std::size_t i = 0; i < r.node_ids.size(); ++i) {
                if (i > 0) std::cout << " -> ";
                std::cout << r.node_ids[i];
            }
            std::cout << "\n";
            if (!r.charged_tolls.empty()) {
                std::cout << "  Detalle peajes:\n";
                for (std::size_t i = 0; i < r.charged_tolls.size(); ++i) {
                    const auto& t = r.charged_tolls[i];
                    std::cout << "    " << (i + 1) << ". " << t.name << " (" << t.station_id << ") = "
                              << format_cop(t.amount_cop_cent) << "\n";
                }
            }
        }
        for (const auto& w : r.warnings) {
            std::cout << "  [Aviso] " << w << "\n";
        }
    }
}

json::Value route_to_json(const RouteResult& r) {
    json::Object o;
    o["criterion"] = to_string(r.criterion);
    o["status"] = to_string(r.status);
    o["message"] = r.message;
    o["distance_m"] = r.distance_m;
    o["duration_s"] = r.duration_s ? json::Value(*r.duration_s) : json::Value(nullptr);
    o["fuel_liters"] = r.fuel_liters ? json::Value(*r.fuel_liters) : json::Value(nullptr);
    o["fuel_cost_cent"] = r.fuel_cost_cent ? json::Value(*r.fuel_cost_cent) : json::Value(nullptr);
    o["toll_cost_cent"] = r.toll_cost_cent ? json::Value(*r.toll_cost_cent) : json::Value(nullptr);
    o["total_cost_cent"] = r.total_cost_cent ? json::Value(*r.total_cost_cent) : json::Value(nullptr);
    o["settled_states"] = static_cast<std::int64_t>(r.settled_states);
    json::Array nodes, edges, tolls, warns;
    for (const auto& x : r.node_ids) nodes.emplace_back(x);
    for (const auto& x : r.edge_ids) edges.emplace_back(x);
    for (const auto& t : r.charged_tolls) {
        json::Object to;
        to["passage_id"] = t.passage_id;
        to["station_id"] = t.station_id;
        to["name"] = t.name;
        to["edge_id"] = t.edge_id;
        to["amount_cop_cent"] = t.amount_cop_cent;
        tolls.emplace_back(std::move(to));
    }
    for (const auto& w : r.warnings) warns.emplace_back(w);
    o["node_ids"] = std::move(nodes);
    o["edge_ids"] = std::move(edges);
    o["charged_tolls"] = std::move(tolls);
    o["warnings"] = std::move(warns);
    return json::Value(std::move(o));
}

std::string prompt_line(const std::string& label) {
    std::cout << label;
    std::string line;
    std::getline(std::cin, line);
    return line;
}

void interactive_loop(json::CanonicalDataset& ds) {
    while (true) {
        std::cout << "\n================ PERA · CONSOLA C++ ================\n"
                  << "1. Ver resumen descriptivo de la red\n"
                  << "2. Listar ciudades / nodos\n"
                  << "3. Calcular y comparar rutas (5 criterios)\n"
                  << "4. Agregar ciudad / nodo\n"
                  << "5. Agregar tramo / ruta dirigida (con peaje opcional)\n"
                  << "6. Desactivar / reactivar ciudad o tramo\n"
                  << "7. Editar tarifa de peaje o distancia de tramo\n"
                  << "8. Eliminar ciudad o tramo (protegido)\n"
                  << "9. Guardar red en archivo JSON\n"
                  << "10. Cargar otro archivo JSON / Reiniciar vacío\n"
                  << "0. Salir\n"
                  << "Opción: ";
        std::string choice;
        if (!std::getline(std::cin, choice)) break;
        try {
            if (choice == "0") break;
            if (choice == "1") {
                NetworkGraph g(ds.nodes, ds.edges, ds.forbidden_paths);
                print_summary(g, "I");
            } else if (choice == "2") {
                std::cout << "\nID | Nombre | Depto | Capital | Activo\n";
                for (const auto& n : ds.nodes) {
                    std::cout << n.id << " | " << n.name << " | " << n.department
                              << " | " << (n.is_capital ? "Sí" : "No")
                              << " | " << (n.active ? "Sí" : "No") << "\n";
                }
            } else if (choice == "3") {
                NetworkGraph g(ds.nodes, ds.edges, ds.forbidden_paths);
                const auto o = prompt_line("ID origen: ");
                const auto d = prompt_line("ID destino: ");
                const auto eff_s = prompt_line("Rendimiento (km/L, ej. 12.5): ");
                const auto price_s = prompt_line("Precio combustible (COP/L, ej. 4000): ");
                auto cat = prompt_line("Categoría de peaje (enter para I): ");
                if (cat.empty()) cat = "I";
                VehicleProfile prof{parse_scaled_decimal(eff_s, 3), parse_scaled_decimal(price_s, 2), cat};
                print_comparison(g.compare_all(o, d, prof));
            } else if (choice == "4") {
                NetworkNode n;
                n.id = prompt_line("ID único del nodo (ej. valledupar): ");
                n.name = prompt_line("Nombre: ");
                n.department = prompt_line("Departamento: ");
                n.divipola_code = prompt_line("Código DIVIPOLA (opcional): ");
                n.lon = std::stod(prompt_line("Longitud (ej. -73.2532): "));
                n.lat = std::stod(prompt_line("Latitud (ej. 10.4631): "));
                n.is_capital = (prompt_line("¿Es capital? (s/n): ") == "s");
                n.active = true;
                auto candidate = ds;
                candidate.nodes.push_back(n);
                NetworkGraph validator(candidate.nodes, candidate.edges, candidate.forbidden_paths);
                (void)validator;
                ds = std::move(candidate);
                std::cout << "Nodo agregado correctamente.\n";
            } else if (choice == "5") {
                NetworkEdge e;
                e.id = prompt_line("ID único de arista (ej. val_bar_1): ");
                e.from = prompt_line("ID nodo origen: ");
                e.to = prompt_line("ID nodo destino: ");
                e.name = prompt_line("Nombre del corredor: ");
                e.distance_m = std::stoll(prompt_line("Distancia en metros (>0): "));
                const auto dur_s = prompt_line("Duración en segundos (enter si desconocida): ");
                if (!dur_s.empty()) e.duration_s = std::stoll(dur_s);
                e.source = "manual_cli";
                e.toll_coverage = TollCoverage::Verified;
                if (prompt_line("¿Tiene peaje en este tramo? (s/n): ") == "s") {
                    TollCharge t;
                    t.passage_id = e.id + "_p1";
                    t.station_id = prompt_line("ID estación de peaje: ");
                    t.name = prompt_line("Nombre del peaje: ");
                    t.tariffs_cop_cent["I"] = parse_scaled_decimal(prompt_line("Tarifa Cat I (COP): "), 2);
                    t.source = "manual_cli";
                    e.tolls.push_back(std::move(t));
                }
                auto candidate = ds;
                candidate.edges.push_back(e);
                NetworkGraph validator(candidate.nodes, candidate.edges, candidate.forbidden_paths);
                (void)validator;
                ds = std::move(candidate);
                std::cout << "Tramo agregado correctamente.\n";
            } else if (choice == "6") {
                const auto target = prompt_line("Tipo (n=nodo, e=arista): ");
                const auto id = prompt_line("ID a alternar activo/inactivo: ");
                bool found = false;
                if (target == "n") {
                    for (auto& n : ds.nodes) if (n.id == id) { n.active = !n.active; found = true; std::cout << "Nuevo estado activo=" << n.active << "\n"; }
                } else if (target == "e") {
                    for (auto& e : ds.edges) if (e.id == id) { e.active = !e.active; found = true; std::cout << "Nuevo estado activo=" << e.active << "\n"; }
                }
                if (!found) std::cout << "No encontrado.\n";
            } else if (choice == "7") {
                const auto eid = prompt_line("ID de arista a modificar: ");
                bool found = false;
                for (auto& e : ds.edges) {
                    if (e.id == eid) {
                        found = true;
                        const auto nd = prompt_line("Nueva distancia en metros (enter para conservar " + std::to_string(e.distance_m) + "): ");
                        if (!nd.empty()) e.distance_m = std::stoll(nd);
                        if (!e.tolls.empty()) {
                            const auto nt = prompt_line("Nueva tarifa Cat I del primer peaje en COP (enter para omitir): ");
                            if (!nt.empty()) e.tolls[0].tariffs_cop_cent["I"] = parse_scaled_decimal(nt, 2);
                        }
                        NetworkGraph validator(ds.nodes, ds.edges, ds.forbidden_paths);
                        (void)validator;
                        std::cout << "Arista actualizada.\n";
                    }
                }
                if (!found) std::cout << "Arista no encontrada.\n";
            } else if (choice == "8") {
                const auto target = prompt_line("Tipo a eliminar (n=nodo, e=arista): ");
                const auto id = prompt_line("ID: ");
                if (target == "n") {
                    bool referenced = false;
                    for (const auto& e : ds.edges) if (e.from == id || e.to == id) referenced = true;
                    if (referenced) {
                        std::cout << "Bloqueado (R18): el nodo está referenciado por aristas. Desactívelo o elimine sus aristas primero.\n";
                    } else {
                        std::erase_if(ds.nodes, [&](const NetworkNode& n) { return n.id == id; });
                        std::cout << "Nodo eliminado.\n";
                    }
                } else if (target == "e") {
                    std::erase_if(ds.edges, [&](const NetworkEdge& e) { return e.id == id; });
                    std::cout << "Arista eliminada.\n";
                }
            } else if (choice == "9") {
                const auto path = prompt_line("Ruta de archivo JSON destino: ");
                json::save_dataset_file(path, ds);
                std::cout << "Guardado exitosamente en " << path << "\n";
            } else if (choice == "10") {
                const auto mode = prompt_line("1=Cargar JSON, 2=Iniciar vacío: ");
                if (mode == "1") {
                    ds = json::load_dataset_file(prompt_line("Ruta del archivo JSON: "));
                    std::cout << "Dataset cargado (" << ds.nodes.size() << " nodos, " << ds.edges.size() << " aristas).\n";
                } else if (mode == "2") {
                    ds = json::CanonicalDataset{};
                    std::cout << "Sesión reiniciada vacía (sin datos precargados).\n";
                }
            }
        } catch (const std::exception& ex) {
            std::cout << "[Error] " << ex.what() << "\n";
        }
    }
}

}  // namespace

int main(int argc, char** argv) {
    try {
        std::string load_path;
        bool start_empty = false;
        bool run_summary = false;
        bool output_json = false;
        std::string route_origin, route_dest;
        std::string eff_str = "12.5";
        std::string price_str = "4000";
        std::string category = "I";

        for (int i = 1; i < argc; ++i) {
            const std::string arg = argv[i];
            if (arg == "--load" && i + 1 < argc) load_path = argv[++i];
            else if (arg == "--empty") start_empty = true;
            else if (arg == "--summary") run_summary = true;
            else if (arg == "--json") output_json = true;
            else if (arg == "--route" && i + 2 < argc) {
                route_origin = argv[++i];
                route_dest = argv[++i];
            } else if (arg == "--eff" && i + 1 < argc) eff_str = argv[++i];
            else if (arg == "--price" && i + 1 < argc) price_str = argv[++i];
            else if (arg == "--cat" && i + 1 < argc) category = argv[++i];
        }

        json::CanonicalDataset ds;
        if (!load_path.empty()) {
            ds = json::load_dataset_file(load_path);
        } else if (start_empty) {
            ds = json::CanonicalDataset{};
        } else if (!run_summary && route_origin.empty()) {
            std::cout << "PERA · Programa Estadístico de Rutas de Automóviles (Consola C++)\n";
            std::cout << "Seleccione modo de inicio:\n"
                      << "  1. Cargar archivo JSON de red\n"
                      << "  2. Ejecutar sin datos (sesión vacía)\n"
                      << "Opción: ";
            std::string opt;
            std::getline(std::cin, opt);
            if (opt == "1") {
                const auto path = prompt_line("Ruta del archivo JSON: ");
                ds = json::load_dataset_file(path);
                std::cout << "Cargado: " << ds.nodes.size() << " nodos, " << ds.edges.size() << " aristas.\n";
            } else {
                std::cout << "Sesión iniciada vacía.\n";
            }
        }

        if (run_summary || !route_origin.empty()) {
            NetworkGraph g(ds.nodes, ds.edges, ds.forbidden_paths);
            if (run_summary) {
                if (output_json) {
                    const auto s = g.summary(category);
                    json::Object o;
                    o["total_nodes"] = static_cast<std::int64_t>(s.total_nodes);
                    o["active_nodes"] = static_cast<std::int64_t>(s.active_nodes);
                    o["total_capitals"] = static_cast<std::int64_t>(s.total_capitals);
                    o["road_connected_capitals"] = static_cast<std::int64_t>(s.road_connected_capitals);
                    o["total_edges"] = static_cast<std::int64_t>(s.total_edges);
                    o["active_edges"] = static_cast<std::int64_t>(s.active_edges);
                    o["unique_toll_stations"] = static_cast<std::int64_t>(s.unique_toll_stations);
                    o["weakly_connected_components"] = static_cast<std::int64_t>(s.weakly_connected_components);
                    std::cout << json::dumps(json::Value(std::move(o))) << "\n";
                } else {
                    print_summary(g, category);
                }
            }
            if (!route_origin.empty()) {
                VehicleProfile prof{parse_scaled_decimal(eff_str, 3), parse_scaled_decimal(price_str, 2), category};
                const auto cmp = g.compare_all(route_origin, route_dest, prof);
                if (output_json) {
                    json::Array arr;
                    for (const auto& r : cmp) arr.push_back(route_to_json(r));
                    std::cout << json::dumps(json::Value(std::move(arr))) << "\n";
                } else {
                    print_comparison(cmp);
                }
            }
            return 0;
        }

        interactive_loop(ds);
        return 0;
    } catch (const std::exception& ex) {
        std::cerr << "Error fatal en pera_cli: " << ex.what() << "\n";
        return 1;
    }
}
