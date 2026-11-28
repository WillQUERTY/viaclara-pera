import importlib
import random
import sys
import unittest

from preparation.osm_network import access, blocked_node, build_network, compile_restrictions, direction
from storage.consolidate import ROOT


class RoadPreparationTests(unittest.TestCase):
    def test_explicit_oneway_and_vehicle_priority(self):
        self.assertEqual(direction({"oneway": "-1"}), (-1,))
        self.assertEqual(direction({"oneway": "yes", "oneway:motorcar": "no"}), (1, -1))
        self.assertEqual(direction({"oneway:bicycle": "yes"}), (1, -1))

    def test_roundabout_and_circular_have_different_defaults(self):
        self.assertEqual(direction({"junction": "roundabout"}), (1,))
        self.assertEqual(direction({"junction": "roundabout", "oneway": "no"}), (1, -1))
        with self.assertRaises(ValueError):
            direction({"junction": "circular"})

    def test_unknown_or_reversible_direction_rejected(self):
        for value in ["reversible", "alternating", "unknown"]:
            with self.assertRaises(ValueError):
                direction({"oneway": value})

    def test_access_is_vehicle_specific(self):
        self.assertTrue(access({"access": "no", "motorcar": "yes"}))
        self.assertFalse(access({"access": "yes", "motorcar": "private"}))
        self.assertFalse(access({"access": "destination"}))

    def test_barriers_and_conditionals_are_not_free_passes(self):
        self.assertFalse(blocked_node({"barrier": "toll_booth"}))
        self.assertTrue(blocked_node({"barrier": "gate"}))
        self.assertFalse(blocked_node({"barrier": "gate", "access": "permissive"}))
        self.assertTrue(blocked_node({"barrier": "toll_booth", "motorcar": "no"}))
        self.assertTrue(blocked_node({"access:conditional": "no @ (18:00-20:00)"}))

    def test_coordinate_coincidence_never_creates_a_connection(self):
        nodes = [{"type": "node", "id": i, "version": 1, "lon": lon, "lat": 10.0}
                 for i, lon in [(1,-75.0),(2,-74.99),(3,-74.99),(4,-74.98)]]
        ways = [{"type": "way", "id": 10, "version": 1, "nodes": [1,2], "tags": {"highway":"primary"}},
                {"type": "way", "id": 20, "version": 1, "nodes": [3,4], "tags": {"highway":"primary"}}]
        graph = build_network({"elements": nodes+ways}, anchors={})
        self.assertEqual({(e["from"],e["to"]) for e in graph["edges"]},
                         {("1","2"),("2","1"),("3","4"),("4","3")})

    def test_restricted_way_is_excluded_without_gap_bridging(self):
        nodes = [{"type":"node","id":i,"version":1,"lon":-75+i*0.01,"lat":10.0} for i in [1,2]]
        way = {"type":"way","id":10,"version":1,"nodes":[1,2],
               "tags":{"highway":"primary","oneway:conditional":"yes @ (Mo-Fr)"}}
        graph = build_network({"elements":nodes+[way]}, anchors={})
        self.assertEqual(graph["edges"], [])
        self.assertEqual(graph["excluded"][0]["reason"], "unsupported_conditional_or_directional_access")

    def test_via_way_compiles_a_three_edge_history(self):
        edges = [{"id":"a","from":"1","to":"2","way_id":"10"},
                 {"id":"b","from":"2","to":"3","way_id":"20"},
                 {"id":"c","from":"3","to":"4","way_id":"30"}]
        r={"id":1,"tags":{"type":"restriction","restriction":"no_u_turn"},"members":[
            {"type":"way","ref":10,"role":"from"},{"type":"way","ref":20,"role":"via"},
            {"type":"way","ref":30,"role":"to"}]}
        patterns, _ = compile_restrictions({"edges":edges,"relations":[r]})
        self.assertEqual(patterns, [{"relation_id":"1","edge_ids":["a","b","c"]}])

    def test_unimplemented_via_way_rule_is_rejected(self):
        r={"id":1,"tags":{"type":"restriction","restriction":"only_right_turn"},"members":[
            {"type":"way","ref":10,"role":"from"},{"type":"way","ref":20,"role":"via"},
            {"type":"way","ref":30,"role":"to"}]}
        with self.assertRaisesRegex(ValueError, "Unsupported via-way"):
            compile_restrictions({"edges":[],"relations":[r]})

    def test_only_turn_blocks_other_departures(self):
        edges = [{"id":"a","from":"1","to":"2","way_id":"10"},
                 {"id":"b","from":"2","to":"3","way_id":"20"},
                 {"id":"c","from":"2","to":"4","way_id":"30"}]
        r={"id":1,"tags":{"type":"restriction","restriction":"only_right_turn"},"members":[
            {"type":"way","ref":10,"role":"from"},{"type":"node","ref":2,"role":"via"},
            {"type":"way","ref":20,"role":"to"}]}
        patterns, _ = compile_restrictions({"edges":edges,"relations":[r]})
        self.assertEqual(patterns, [{"relation_id":"1","edge_ids":["a","c"]}])


def independent_oracle(nodes, edges, forbidden, origin, destination):
    """Bellman-Ford over explicit recent-edge history, independent of native trie/Dijkstra."""
    history_size = max([len(p) for p in forbidden] + [1])-1
    costs = {(origin, ()): 0}
    for _ in range(300):
        changed = False
        for (node, history), cost in list(costs.items()):
            for edge_id, a, b, weight in edges:
                if a != node:
                    continue
                candidate = history+(edge_id,)
                if any(tuple(candidate[-len(p):]) == tuple(p) for p in forbidden):
                    continue
                key = (b, candidate[-history_size:] if history_size else ())
                if key not in costs or cost+weight < costs[key]:
                    costs[key] = cost+weight
                    changed = True
        if not changed:
            break
    else:
        raise AssertionError("Independent finite-state oracle did not converge")
    values = [cost for (node,_),cost in costs.items() if node == destination]
    return min(values) if values else None


class NativeDifferentialTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        sys.path.insert(0, str(ROOT / ".local/routing_build/Release"))
        try:
            cls.native = importlib.import_module("pera_routing")
        except ImportError:
            raise unittest.SkipTest("Compile core_cpp to run native integration tests")

    def test_random_graphs_match_independent_history_oracle(self):
        rng=random.Random(20261127)
        n=self.native
        for trial in range(100):
            nodes=["0","1","2","3","4"]
            edges=[(str(i),str(a),str(b),rng.randrange(1,100)) for i,(a,b) in enumerate(
                (a,b) for a in range(5) for b in range(5) if a!=b and rng.random()<0.35)]
            patterns=[]
            for first in edges:
                second=next((e for e in edges if e[1]==first[2]),None)
                if second and rng.random()<0.2:
                    path=[first[0],second[0]]
                    third=next((e for e in edges if e[1]==second[2]),None)
                    if third and rng.random()<0.5:
                        path.append(third[0])
                    patterns.append(path)
            engine=n.Graph(nodes,[n.Edge(*e) for e in edges],[],patterns)
            for origin,destination in [("0","4"),("4","0"),("0","0")]:
                expected=independent_oracle(nodes,edges,patterns,origin,destination)
                result=engine.shortest_distance(origin,destination)
                self.assertEqual(result.distance_m if result.found else None, expected, (trial,origin,destination))

    def test_zero_budget_and_invalid_snapshot_rejected(self):
        n=self.native
        graph=n.Graph(["a","b"],[n.Edge("e","a","b",1)],[],[])
        with self.assertRaises(ValueError):
            graph.shortest_distance("a","b",0)
        with self.assertRaises(ValueError):
            n.Graph(["a"],[n.Edge("e","a","missing",1)],[],[])
