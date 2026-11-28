#include "json_io.h"
#include "min_heap.h"
#include "network_engine.h"
#include "routing_graph.h"

#include <cmath>
#include <functional>
#include <iostream>
#include <stdexcept>
#include <string>
#include <vector>

using namespace pera;

void require(bool v, const std::string& msg = "Test assertion failed") {
    if (!v) throw std::runtime_error(msg);
}

void rejects(const std::function<void()>& f, const std::string& msg = "Expected exception") {
    bool rejected = false;
    try { f(); } catch (const std::exception&) { rejected = true; }
    require(rejected, msg);
}

NetworkNode make_node(const std::string& id, double lon = -74.0, double lat = 4.6, bool cap = true, bool active = true) {
    NetworkNode n;
    n.id = id;
    n.name = id;
    n.lon = lon;
    n.lat = lat;
    n.is_capital = cap;
    n.active = active;
    return n;
}

TollCharge make_toll(const std::string& pid, const std::string& sid, const std::string& name, std::int64_t cat1, bool active = true) {
    TollCharge t;
    t.passage_id = pid;
    t.station_id = sid;
    t.name = name;
    t.tariffs_cop_cent["I"] = cat1;
    t.active = active;
    return t;
}

void test_pilot_graph() {
    Graph g({"A","B","C","D","X"},
            {{"ab","A","B",10},{"ab2","A","B",20},{"bc","B","C",10},
             {"bd","B","D",12},{"dc","D","C",12}}, {});
    auto r = g.shortest_distance("A","C"); require(r.found && r.distance_m==20 && r.edges[0]=="ab");
    require(!g.shortest_distance("C","A").found);
    require(!g.shortest_distance("A","X").found);
    require(g.shortest_distance("A","A").distance_m==0);
    Graph turns({"A","B","C","D"},{{"ab","A","B",10},{"bc","B","C",10},
                {"bd","B","D",12},{"dc","D","C",12}},{{"ab","bc","B"}});
    require(turns.shortest_distance("A","C").distance_m==34);
    Graph state({"S","A","B","T"},{{"sb","S","B",1},{"sa","S","A",2},
                {"ab","A","B",2},{"bt","B","T",1}},{{"sb","bt","B"}});
    require(state.shortest_distance("S","T").distance_m==5);
    rejects([&] {g.shortest_distance("missing","A");});
    rejects([&] {g.shortest_distance("A","C",1);});
    rejects([] {Graph bad({"A","A"},{},{});});
    rejects([] {Graph bad({"A"},{{"e","A","missing",1}},{});});
    rejects([] {Graph bad({"A"},{{"e","A","A",-1}},{});});
    rejects([] {Graph bad({"A"},{{"e","A","A",0}},{});});
    rejects([] {Graph bad({"A","B"},{{"e","A","B",1}},{{"e","e","A"}});});
    Graph via({"S","A","B","T"},{{"sa","S","A",1},{"ab","A","B",1},
              {"bt","B","T",1},{"st","S","T",10}}, {}, {{"sa","ab","bt"}});
    require(via.shortest_distance("S","T").distance_m==10);
    require(via.shortest_distance("A","T").distance_m==2);
    Graph suffix({"S","A","B","T"},{{"sa","S","A",1},{"ab","A","B",1},
                 {"bt","B","T",1}}, {}, {{"sa","ab","bt"},{"ab","bt"}});
    require(!suffix.shortest_distance("A","T").found);
}

void test_min_heap() {
    MinHeap<int> h;
    require(h.empty() && h.size() == 0);
    for (int x : {42, 7, 19, 1, 88, 7, 3, 15, 0, -5}) h.push(x);
    require(h.size() == 10);
    std::vector<int> sorted;
    while (!h.empty()) {
        sorted.push_back(h.top());
        h.pop();
    }
    const std::vector<int> expected{-5, 0, 1, 3, 7, 7, 15, 19, 42, 88};
    require(sorted == expected, "MinHeap did not extract in ascending order");
    rejects([&] { (void)h.top(); });
    rejects([&] { h.pop(); });
}

void test_network_engine_rules() {
    // T01 & T02: Three distinct optimal routes (shortest, fastest, cheapest) including parallel edges.
    std::vector<NetworkNode> nodes = {
        make_node("A"), make_node("B"), make_node("C"), make_node("ISLAND")
    };
    NetworkEdge e_short;  // 100 km, slow (7200s), expensive toll ($50.000)
    e_short.id = "e_short"; e_short.from = "A"; e_short.to = "C";
    e_short.distance_m = 100000; e_short.duration_s = 7200;
    e_short.toll_coverage = TollCoverage::Verified;
    e_short.tolls.push_back(make_toll("p_short", "s1", "Peaje Alto", 5000000));

    NetworkEdge e_fast;  // 120 km, fast (3600s), medium toll ($30.000)
    e_fast.id = "e_fast"; e_fast.from = "A"; e_fast.to = "C";
    e_fast.distance_m = 120000; e_fast.duration_s = 3600;
    e_fast.toll_coverage = TollCoverage::Verified;
    e_fast.tolls.push_back(make_toll("p_fast", "s2", "Peaje Autopista", 3000000));

    NetworkEdge e_cheap_1;  // 70 km + 70 km = 140 km, slow (6000s), zero tolls
    e_cheap_1.id = "e_c1"; e_cheap_1.from = "A"; e_cheap_1.to = "B";
    e_cheap_1.distance_m = 70000; e_cheap_1.duration_s = 3000;
    e_cheap_1.toll_coverage = TollCoverage::Verified;

    NetworkEdge e_cheap_2;
    e_cheap_2.id = "e_c2"; e_cheap_2.from = "B"; e_cheap_2.to = "C";
    e_cheap_2.distance_m = 70000; e_cheap_2.duration_s = 3000;
    e_cheap_2.toll_coverage = TollCoverage::Verified;

    NetworkGraph net(nodes, {e_short, e_fast, e_cheap_1, e_cheap_2});
    VehicleProfile prof{10000, 400000, "I"};  // 10 km/L, $4000/L -> $400/km

    auto r_dist = net.query("A", "C", Criterion::Distance, prof, true);
    require(r_dist.status == RouteStatus::Ok && r_dist.edge_ids == std::vector<std::string>{"e_short"}, "T01 distance");
    require(r_dist.distance_m == 100000 && *r_dist.duration_s == 7200 && *r_dist.toll_cost_cent == 5000000, "R05 indicators");
    require(*r_dist.fuel_cost_cent == 4000000 && *r_dist.total_cost_cent == 9000000, "R19 total");
    require(!r_dist.trace.empty() && r_dist.trace.back().kind == "goal", "Trace generated");

    auto r_time = net.query("A", "C", Criterion::Time, prof);
    require(r_time.status == RouteStatus::Ok && r_time.edge_ids == std::vector<std::string>{"e_fast"}, "T01 time");
    require(*r_time.duration_s == 3600 && *r_time.toll_cost_cent == 3000000, "T02 parallel edge");

    auto r_cost = net.query("A", "C", Criterion::TotalCost, prof);
    require(r_cost.status == RouteStatus::Ok && r_cost.edge_ids == std::vector<std::string>{"e_c1", "e_c2"}, "T01 total cost");
    require(*r_cost.toll_cost_cent == 0 && *r_cost.fuel_cost_cent == 5600000 && *r_cost.total_cost_cent == 5600000, "T01 cost values");

    auto r_tolls = net.query("A", "C", Criterion::Tolls, prof);
    require(r_tolls.status == RouteStatus::Ok && *r_tolls.toll_cost_cent == 0, "Tolls projection");

    // T03: Directed (C -> A does not exist)
    require(net.query("C", "A", Criterion::Distance, prof).status == RouteStatus::NoRoute, "T03 directed");

    // T04: Disconnected island node
    require(net.query("A", "ISLAND", Criterion::Distance, prof).status == RouteStatus::NoRoute, "T04 disconnected");

    // T05: Invalid profile rejected
    rejects([&] { (void)net.query("A", "C", Criterion::Distance, VehicleProfile{0, 400000, "I"}); }, "T05 eff=0");
    rejects([&] { (void)net.query("A", "C", Criterion::Distance, VehicleProfile{10000, 0, "I"}); }, "T05 price=0");

    // T06: Origin == destination -> empty route, 4 zeros
    auto r_same = net.query("A", "A", Criterion::TotalCost, prof);
    require(r_same.status == RouteStatus::Ok && r_same.edge_ids.empty() && r_same.distance_m == 0 &&
            *r_same.duration_s == 0 && *r_same.fuel_cost_cent == 0 && *r_same.toll_cost_cent == 0 &&
            *r_same.total_cost_cent == 0, "T06 origin == dest");

    // T07 & T23: Missing toll coverage or deactivated toll blocks TotalCost with InsufficientData, Distance returns Partial
    NetworkEdge e_unknown = e_fast;
    e_unknown.id = "e_unk";
    e_unknown.tolls[0].passage_id = "p_unk";
    e_unknown.tolls[0].active = false;  // T23: deactivated toll invalidates verified cost
    NetworkGraph net_t23({make_node("A"), make_node("C")}, {e_unknown});
    require(net_t23.query("A", "C", Criterion::TotalCost, prof).status == RouteStatus::InsufficientData, "T07/T23 insufficient");
    auto r_part = net_t23.query("A", "C", Criterion::Distance, prof);
    require(r_part.status == RouteStatus::Partial && !r_part.toll_cost_cent.has_value() && !r_part.total_cost_cent.has_value(), "T07 partial");

    // T08: Deactivating best edge switches route
    auto e_short_off = e_short; e_short_off.active = false;
    NetworkGraph net_t08(nodes, {e_short_off, e_fast, e_cheap_1, e_cheap_2});
    require(net_t08.query("A", "C", Criterion::Distance, prof).edge_ids == std::vector<std::string>{"e_fast"}, "T08 deactivate edge");

    // T11: Per-edge half-up rounding consistency
    NetworkEdge e_r1, e_r2;
    e_r1.id = "r1"; e_r1.from = "A"; e_r1.to = "B"; e_r1.distance_m = 1; e_r1.duration_s = 1; e_r1.toll_coverage = TollCoverage::Verified;
    e_r2.id = "r2"; e_r2.from = "B"; e_r2.to = "C"; e_r2.distance_m = 1; e_r2.duration_s = 1; e_r2.toll_coverage = TollCoverage::Verified;
    NetworkGraph net_t11({make_node("A"), make_node("B"), make_node("C")}, {e_r1, e_r2});
    auto r_round = net_t11.query("A", "C", Criterion::Fuel, VehicleProfile{200, 100, "I"});
    // Each edge: 1 * 100 / 200 = 0.5 -> rounds half-up to 1 cent -> sum = 2 cents (not 1 cent from total dist=2!)
    require(*r_round.fuel_cost_cent == 2, "T11 per-edge half-up rounding");

    // T21: Trace truncation cap
    auto r_trunc = net.query("A", "C", Criterion::Distance, prof, true, 1);
    require(r_trunc.trace.size() == 1 && r_trunc.trace_truncated, "T21 trace truncation");

    // T25: Unsupported non-additive cost rule
    NetworkEdge e_rule = e_fast;
    e_rule.unsupported_cost_rule = true;
    e_rule.unsupported_rule_note = "Beneficio Ruta Costera dependiente de pago previo";
    NetworkGraph net_t25(nodes, {e_short, e_rule});
    require(net_t25.query("A", "C", Criterion::TotalCost, prof).status == RouteStatus::UnsupportedCostRule, "T25 unsupported rule");

    // Summary descriptive stats check
    auto sum = net.summary("I");
    require(sum.total_nodes == 4 && sum.active_nodes == 4 && sum.road_connected_capitals == 3, "Summary capitals");
    require(sum.active_edges == 4 && sum.unique_toll_stations == 2 && sum.weakly_connected_components == 2, "Summary components");

    // JSON round-trip check
    json::CanonicalDataset ds;
    ds.dataset_id = "test_ds";
    ds.nodes = nodes;
    ds.edges = {e_short, e_fast, e_cheap_1, e_cheap_2};
    const std::string dumped = json::dumps(json::dataset_to_json(ds));
    const auto parsed = json::dataset_from_json(json::parse(dumped));
    require(parsed.nodes.size() == 4 && parsed.edges.size() == 4 && parsed.edges[0].tolls.size() == 1, "JSON round-trip");
}

int main() {
    test_pilot_graph();
    test_min_heap();
    test_network_engine_rules();
    std::cout << "All native routing, MinHeap, NetworkGraph (T01-T25) and JSON tests passed\n";
    return 0;
}
