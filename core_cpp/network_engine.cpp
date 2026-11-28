#include "network_engine.h"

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
