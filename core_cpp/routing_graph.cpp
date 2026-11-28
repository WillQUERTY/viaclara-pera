#include "routing_graph.h"
#include <algorithm>
#include <functional>
#include <limits>
#include <queue>
#include <stdexcept>
#include <utility>

namespace pera {
Graph::Graph(std::vector<std::string> nodes, std::vector<Edge> edges, const std::vector<Turn>& turns,
             const std::vector<std::vector<std::string>>& paths)
    : nodes_(std::move(nodes)), edges_(std::move(edges)), prefixes_(1) {
    if (nodes_.size()>1000000 || edges_.size()>2000000 || paths.size()>100000)
        throw std::invalid_argument("Graph exceeds pilot capacity");
    std::sort(nodes_.begin(),nodes_.end());
    std::sort(edges_.begin(),edges_.end(),[](const Edge& a,const Edge& b) { return a.id<b.id; });
    outgoing_.resize(nodes_.size());
    for (std::size_t i=0;i<nodes_.size();++i)
        if (nodes_[i].empty() || !node_index_.emplace(nodes_[i],i).second)
            throw std::invalid_argument("Empty or duplicate node ID");
    std::unordered_map<std::string,std::size_t> edge_index;
    for (std::size_t i=0;i<edges_.size();++i) {
        const auto& e=edges_[i];
        if (e.id.empty() || !edge_index.emplace(e.id,i).second || !node_index_.contains(e.from) ||
            !node_index_.contains(e.to) || e.distance_m<=0 || e.distance_m>5000000)
            throw std::invalid_argument("Invalid edge ID, endpoint or distance");
        outgoing_[node_index_.at(e.from)].push_back(i);
    }
    auto insert_path = [&](const std::vector<std::string>& path) {
        if (path.size()<2 || path.size()>1024) throw std::invalid_argument("Invalid forbidden path length");
        std::size_t state=0,previous=edges_.size();
        for (const auto& id : path) {
            if (!edge_index.contains(id)) throw std::invalid_argument("Path references unknown edge");
            auto edge=edge_index.at(id);
            if (previous!=edges_.size() && edges_[previous].to!=edges_[edge].from)
                throw std::invalid_argument("Forbidden path is disconnected");
            auto found=prefixes_[state].next.find(edge);
            if (found==prefixes_[state].next.end()) {
                auto next=prefixes_.size();
                prefixes_[state].next.emplace(edge,next);
                prefixes_.emplace_back();
                state=next;
                if (prefixes_.size()>1000000) throw std::invalid_argument("Restriction automaton exceeds capacity");
            } else state=found->second;
            previous=edge;
        }
        prefixes_[state].forbidden=true;
    };
    for (const auto& t : turns) {
        if (!edge_index.contains(t.from_edge) || !edge_index.contains(t.to_edge))
            throw std::invalid_argument("Turn references unknown edge");
        if (edges_[edge_index.at(t.from_edge)].to!=t.via_node || edges_[edge_index.at(t.to_edge)].from!=t.via_node)
            throw std::invalid_argument("Turn endpoints do not meet at via node");
        insert_path({t.from_edge,t.to_edge});
    }
    for (const auto& path : paths) insert_path(path);
    std::queue<std::size_t> q;
    for (const auto& [edge,state] : prefixes_[0].next) q.push(state);
    while (!q.empty()) {
        auto state=q.front();q.pop();
        for (const auto& [edge,next] : prefixes_[state].next) {
            auto failure=prefixes_[state].failure;
            while (failure && !prefixes_[failure].next.contains(edge)) failure=prefixes_[failure].failure;
            auto found=prefixes_[failure].next.find(edge);
            prefixes_[next].failure=found==prefixes_[failure].next.end()?0:found->second;
            prefixes_[next].forbidden=prefixes_[next].forbidden || prefixes_[prefixes_[next].failure].forbidden;
            q.push(next);
        }
    }
}

Route Graph::shortest_distance(const std::string& origin,const std::string& destination,std::size_t budget) const {
    if (!node_index_.contains(origin) || !node_index_.contains(destination))
        throw std::invalid_argument("Unknown origin or destination");
    if (budget==0 || budget>2000000) throw std::invalid_argument("Invalid search budget");
    Route result;
    if (origin==destination) {result.found=true;result.nodes={origin};return result;}
    struct Label {
        std::size_t node,prefix,parent,edge;
        std::int64_t cost;
    };
    const auto infinity=std::numeric_limits<std::int64_t>::max();
    const auto sentinel=edges_.size();
    std::vector<Label> labels{{node_index_.at(origin),0,0,sentinel,0}};
    std::unordered_map<std::uint64_t,std::size_t> indexes;
    auto key=[&](std::size_t node,std::size_t prefix) {
        return static_cast<std::uint64_t>(node)*prefixes_.size()+prefix;
    };
    indexes.emplace(key(node_index_.at(origin),0),0);
    using Entry=std::pair<std::int64_t,std::size_t>;
    std::priority_queue<Entry,std::vector<Entry>,std::greater<Entry>> queue;
    queue.emplace(0,0);
    while (!queue.empty()) {
        auto [cost,index]=queue.top();queue.pop();
        const auto label=labels[index];
        if (cost!=label.cost) continue;
        if (++result.settled_states>budget) throw std::runtime_error("Search budget exceeded");
        if (nodes_[label.node]==destination) {
            result.found=true;result.distance_m=cost;
            for (auto s=index;labels[s].edge!=sentinel;s=labels[s].parent) result.edges.push_back(edges_[labels[s].edge].id);
            std::reverse(result.edges.begin(),result.edges.end());
            std::vector<std::string> reverse_nodes;
            for (auto s=index;labels[s].edge!=sentinel;s=labels[s].parent) reverse_nodes.push_back(nodes_[labels[s].node]);
            result.nodes={origin};
            result.nodes.insert(result.nodes.end(),reverse_nodes.rbegin(),reverse_nodes.rend());
            return result;
        }
        for (auto edge : outgoing_[label.node]) {
            auto prefix=label.prefix;
            while (prefix && !prefixes_[prefix].next.contains(edge)) prefix=prefixes_[prefix].failure;
            auto match=prefixes_[prefix].next.find(edge);
            prefix=match==prefixes_[prefix].next.end()?0:match->second;
            if (prefixes_[prefix].forbidden) continue;
            if (cost>infinity-edges_[edge].distance_m) throw std::overflow_error("Distance accumulation overflow");
            auto candidate=cost+edges_[edge].distance_m;
            auto node=node_index_.at(edges_[edge].to);
            auto [position,inserted]=indexes.emplace(key(node,prefix),labels.size());
            if (inserted) {
                if (labels.size()>=2000000) throw std::runtime_error("Search state capacity exceeded");
                labels.push_back({node,prefix,index,edge,candidate});
                queue.emplace(candidate,position->second);
            } else if (candidate<labels[position->second].cost) {
                auto& next=labels[position->second];
                next.cost=candidate;next.parent=index;next.edge=edge;
                queue.emplace(candidate,position->second);
            }
        }
    }
    return result;
}
}
