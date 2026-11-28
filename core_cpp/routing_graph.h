#pragma once
#include <cstdint>
#include <string>
#include <vector>
#include <unordered_map>

namespace pera {
struct Edge {
    std::string id, from, to;
    std::int64_t distance_m;
};
struct Turn {
    std::string from_edge, to_edge, via_node;
};
struct Route {
    bool found = false;
    std::int64_t distance_m = 0;
    std::size_t settled_states = 0;
    std::vector<std::string> nodes, edges;
};
// Immutable graph. Positive integer metres; forbidden paths retain turn-history state.
class Graph {
public:
    Graph(std::vector<std::string> nodes, std::vector<Edge> edges, const std::vector<Turn>& forbidden,
          const std::vector<std::vector<std::string>>& forbidden_paths = {});
    Route shortest_distance(const std::string& origin, const std::string& destination,
                            std::size_t max_settled_states = 2000000) const;
private:
    std::vector<std::string> nodes_;
    std::vector<Edge> edges_;
    std::unordered_map<std::string, std::size_t> node_index_;
    std::vector<std::vector<std::size_t>> outgoing_;
    struct Prefix {
        std::unordered_map<std::size_t,std::size_t> next;
        std::size_t failure = 0;
        bool forbidden = false;
    };
    std::vector<Prefix> prefixes_;
};
}
