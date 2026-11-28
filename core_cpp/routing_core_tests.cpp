#include "routing_graph.h"
#include <iostream>
#include <stdexcept>
#include <functional>
using namespace pera;
void require(bool v) { if (!v) throw std::runtime_error("Test assertion failed"); }
void rejects(const std::function<void()>& f) {
    bool rejected=false; try {f();} catch(const std::exception&) {rejected=true;} require(rejected);
}
int main() {
    Graph g({"A","B","C","D","X"},
            {{"ab","A","B",10},{"ab2","A","B",20},{"bc","B","C",10},
             {"bd","B","D",12},{"dc","D","C",12}}, {});
    auto r=g.shortest_distance("A","C"); require(r.found && r.distance_m==20 && r.edges[0]=="ab");
    require(!g.shortest_distance("C","A").found);
    require(!g.shortest_distance("A","X").found);
    require(g.shortest_distance("A","A").distance_m==0);
    Graph turns({"A","B","C","D"},{{"ab","A","B",10},{"bc","B","C",10},
                {"bd","B","D",12},{"dc","D","C",12}},{{"ab","bc","B"}});
    require(turns.shortest_distance("A","C").distance_m==34);
    // Incoming edge is part of the state: another arrival at B must remain searchable.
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
    std::cout << "Native routing cases passed\n";
}
