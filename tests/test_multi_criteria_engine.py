import importlib
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from storage.consolidate import ROOT

BUILD_RELEASE = ROOT / ".local/routing_build/Release"
CLI_EXE = BUILD_RELEASE / "pera_cli.exe"


class MultiCriteriaEngineTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if str(BUILD_RELEASE) not in sys.path:
            sys.path.insert(0, str(BUILD_RELEASE))
        cls.native = importlib.import_module("pera_routing")

    def _sample_dataset(self):
        return {
            "schema_version": "1.0",
            "dataset_id": "synthetic_t01",
            "revision_id": "rev-1",
            "created_at": "2026-11-27T20:00:00-05:00",
            "nodes": [
                {"id": "A", "name": "Ciudad A", "department": "D1", "divipola_code": "08001", "kind": "city", "lon": -74.8, "lat": 10.9, "is_capital": True, "active": True},
                {"id": "B", "name": "Ciudad B", "department": "D2", "divipola_code": "13001", "kind": "city", "lon": -75.5, "lat": 10.4, "is_capital": True, "active": True},
                {"id": "C", "name": "Ciudad C", "department": "D3", "divipola_code": "20001", "kind": "city", "lon": -73.2, "lat": 10.4, "is_capital": True, "active": True},
                {"id": "ISLA", "name": "San Andrés", "department": "88", "divipola_code": "88001", "kind": "city", "lon": -81.7, "lat": 12.5, "is_capital": True, "active": True},
            ],
            "edges": [
                {
                    "id": "e_short", "from": "A", "to": "C", "name": "Directa Corta",
                    "corridor_code": "9001", "source": "test",
                    "distance_m": 100000, "duration_s": 7200, "toll_coverage": "verified",
                    "unsupported_cost_rule": False, "unsupported_rule_note": "", "active": True,
                    "tolls": [{"passage_id": "p1", "station_id": "s1", "name": "Peaje Caro", "source": "test", "active": True, "tariffs_cop_cent": {"I": 5000000}}],
                },
                {
                    "id": "e_fast", "from": "A", "to": "C", "name": "Autopista Rápida",
                    "corridor_code": "9002", "source": "test",
                    "distance_m": 120000, "duration_s": 3600, "toll_coverage": "verified",
                    "unsupported_cost_rule": False, "unsupported_rule_note": "", "active": True,
                    "tolls": [{"passage_id": "p2", "station_id": "s2", "name": "Peaje Medio", "source": "test", "active": True, "tariffs_cop_cent": {"I": 3000000}}],
                },
                {
                    "id": "e_c1", "from": "A", "to": "B", "name": "Tramo Económico 1",
                    "corridor_code": "9003", "source": "test",
                    "distance_m": 70000, "duration_s": 3000, "toll_coverage": "verified",
                    "unsupported_cost_rule": False, "unsupported_rule_note": "", "active": True,
                    "tolls": [],
                },
                {
                    "id": "e_c2", "from": "B", "to": "C", "name": "Tramo Económico 2",
                    "corridor_code": "9004", "source": "test",
                    "distance_m": 70000, "duration_s": 3000, "toll_coverage": "verified",
                    "unsupported_cost_rule": False, "unsupported_rule_note": "", "active": True,
                    "tolls": [],
                },
            ],
            "forbidden_paths": [],
        }

    def _build_native(self, ds):
        n = self.native
        nodes = []
        for nd in ds["nodes"]:
            obj = n.NetworkNode()
            obj.id = nd["id"]
            obj.name = nd["name"]
            obj.department = nd["department"]
            obj.divipola_code = nd["divipola_code"]
            obj.kind = nd["kind"]
            obj.lon = nd["lon"]
            obj.lat = nd["lat"]
            obj.is_capital = nd["is_capital"]
            obj.active = nd["active"]
            nodes.append(obj)

        edges = []
        for ed in ds["edges"]:
            obj = n.NetworkEdge()
            obj.id = ed["id"]
            obj.from_node = ed["from"]
            obj.to_node = ed["to"]
            obj.name = ed["name"]
            obj.corridor_code = ed["corridor_code"]
            obj.source = ed["source"]
            obj.distance_m = ed["distance_m"]
            obj.duration_s = ed["duration_s"]
            obj.toll_coverage = getattr(n.TollCoverage, ed["toll_coverage"])
            obj.unsupported_cost_rule = ed["unsupported_cost_rule"]
            obj.unsupported_rule_note = ed["unsupported_rule_note"]
            obj.active = ed["active"]
            tolls = []
            for t in ed["tolls"]:
                to = n.TollCharge()
                to.passage_id = t["passage_id"]
                to.station_id = t["station_id"]
                to.name = t["name"]
                to.source = t["source"]
                to.active = t["active"]
                to.tariffs_cop_cent = t["tariffs_cop_cent"]
                tolls.append(to)
            obj.tolls = tolls
            edges.append(obj)

        return n.NetworkGraph(nodes, edges, ds["forbidden_paths"])

    def test_pybind_multi_criteria_and_trace(self):
        n = self.native
        net = self._build_native(self._sample_dataset())
        prof = n.VehicleProfile(10000, 400000, "I")
        results = {r.criterion: r for r in net.compare_all("A", "C", prof, capture_trace=True)}

        self.assertEqual(results[n.Criterion.distance].edge_ids, ["e_short"])
        self.assertEqual(results[n.Criterion.time].edge_ids, ["e_fast"])
        self.assertEqual(results[n.Criterion.total_cost].edge_ids, ["e_c1", "e_c2"])
        self.assertEqual(results[n.Criterion.total_cost].total_cost_cent, 5600000)
        self.assertGreater(len(results[n.Criterion.distance].trace), 0)
        self.assertEqual(results[n.Criterion.distance].trace[-1].kind, "goal")

        island = net.query("A", "ISLA", n.Criterion.distance, prof)
        self.assertEqual(island.status, n.RouteStatus.no_route)

        summary = net.summary("I")
        self.assertEqual(summary.total_capitals, 4)
        self.assertEqual(summary.road_connected_capitals, 3)
        self.assertEqual(summary.weakly_connected_components, 2)

    def test_cli_parity_with_pybind_and_empty_mode(self):
        self.assertTrue(CLI_EXE.exists(), f"Missing compiled CLI executable: {CLI_EXE}")
        # T18: Empty mode starts with zero nodes/edges
        empty_proc = subprocess.run(
            [str(CLI_EXE), "--empty", "--summary", "--json"],
            capture_output=True, text=True, check=True, encoding="utf-8",
        )
        empty_summary = json.loads(empty_proc.stdout)
        self.assertEqual(empty_summary["total_nodes"], 0)
        self.assertEqual(empty_summary["total_edges"], 0)

        # T11 & T15: Exact parity between pybind11 and standalone pera_cli.exe on same JSON file
        ds = self._sample_dataset()
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "dataset.json"
            path.write_text(json.dumps(ds, ensure_ascii=False), encoding="utf-8")
            proc = subprocess.run(
                [str(CLI_EXE), "--load", str(path), "--route", "A", "C", "--eff", "10", "--price", "4000", "--json"],
                capture_output=True, text=True, check=True, encoding="utf-8",
            )
            cli_results = {item["criterion"]: item for item in json.loads(proc.stdout)}

        net = self._build_native(ds)
        prof = self.native.VehicleProfile(10000, 400000, "I")
        for r in net.compare_all("A", "C", prof):
            key = r.criterion.name
            self.assertEqual(cli_results[key]["edge_ids"], r.edge_ids)
            self.assertEqual(cli_results[key]["distance_m"], r.distance_m)
            self.assertEqual(cli_results[key]["fuel_cost_cent"], r.fuel_cost_cent)
            self.assertEqual(cli_results[key]["toll_cost_cent"], r.toll_cost_cent)
            self.assertEqual(cli_results[key]["total_cost_cent"], r.total_cost_cent)


if __name__ == "__main__":
    unittest.main()
