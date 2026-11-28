import json
import subprocess
import tempfile
import unittest
from pathlib import Path

from storage.consolidate import ROOT
from storage.workspace import (
    DEFAULT_NATIONAL_DATASET,
    ReferentialIntegrityError,
    RevisionConflictError,
    ValidationError,
    WorkspaceService,
)

CLI_EXE = ROOT / ".local/routing_build/Release/pera_cli.exe"


class WorkspacePersistenceTests(unittest.TestCase):
    def _make_service(self, tmpdir: str, auto_load_default: bool = True) -> WorkspaceService:
        return WorkspaceService(
            db_path=Path(tmpdir) / "workspace_test.sqlite3",
            default_dataset_path=DEFAULT_NATIONAL_DATASET,
            auto_load_default=auto_load_default,
        )

    def test_empty_session_does_not_autoload_data_t18(self):
        with tempfile.TemporaryDirectory() as tmp:
            svc = self._make_service(tmp, auto_load_default=False)
            h = svc.health()
            self.assertEqual(h["session_mode"], "empty")
            self.assertEqual(h["active_nodes"], 0)
            self.assertEqual(h["active_edges"], 0)
            self.assertTrue(h["synchronized"])
            with self.assertRaises(ValidationError):
                svc.compare_routes(
                    origin="bogota",
                    destination="medellin",
                    efficiency_m_per_l=12500,
                    price_cent_per_l=400000,
                )

    def test_national_32_capitals_routing_crud_and_cli_parity(self):
        self.assertTrue(DEFAULT_NATIONAL_DATASET.exists(), "Run scripts.build_national_dataset first")
        with tempfile.TemporaryDirectory() as tmp:
            svc = self._make_service(tmp, auto_load_default=True)
            h = svc.health()
            self.assertEqual(h["status"], "ok")
            self.assertTrue(h["synchronized"])
            self.assertEqual(h["active_capitals"], 32)
            self.assertEqual(h["road_connected_capitals"], 27)

            # 1. Cartagena -> Barranquilla audited tolls & multi-criteria comparison
            cmp_caribe = svc.compare_routes(
                origin="cartagena",
                destination="barranquilla",
                efficiency_m_per_l=12500,
                price_cent_per_l=400000,
                vehicle_category="I",
                include_trace=True,
            )
            by_c = {r["criterion"]: r for r in cmp_caribe["results"]}
            self.assertEqual(by_c["distance"]["status"], "ok")
            self.assertEqual(by_c["distance"]["distance_m"], 111942)
            self.assertEqual(by_c["distance"]["toll_cost_cent"], 2590000)
            self.assertEqual(by_c["total_cost"]["total_cost_cent"], 6172144)
            self.assertGreater(len(by_c["distance"]["trace"]), 0)

            # 2. Bogota -> Medellin real multi-hop highway routing
            cmp_bm = svc.compare_routes(
                origin="bogota",
                destination="medellin",
                efficiency_m_per_l=12500,
                price_cent_per_l=400000,
            )
            by_bm = {r["criterion"]: r for r in cmp_bm["results"]}
            self.assertEqual(by_bm["distance"]["status"], "ok")
            self.assertGreater(by_bm["distance"]["distance_m"], 300000)
            self.assertGreater(len(by_bm["distance"]["coordinates"]), 5)

            # 3. Bogota -> Leticia & San Andres -> honest no_route (T04 / R01)
            for isolated in ("leticia", "san_andres", "inirida", "mitu", "puerto_carreno"):
                res = svc.compare_routes(
                    origin="bogota",
                    destination=isolated,
                    efficiency_m_per_l=12500,
                    price_cent_per_l=400000,
                    criteria=["distance"],
                    log_query=False,
                )
                self.assertEqual(res["results"][0]["status"], "no_route")

            # 4. R18: Cannot delete a referenced node silently
            with self.assertRaises(ReferentialIntegrityError):
                svc.delete_node("bogota", expected_revision=h["revision_number"])

            # 5. T20: Stale expected_revision produces RevisionConflictError (409)
            with self.assertRaises(RevisionConflictError):
                svc.update_node("bogota", {"name": "Bogotá Editada"}, expected_revision=999)

            # 6. T08: Deactivate La Cordialidad edge -> route switches to Via al Mar!
            rev = svc.health()["revision_number"]
            svc.update_edge("ctg_baq_cordialidad_fwd", {"active": False}, expected_revision=rev)
            cmp_after = svc.compare_routes(
                origin="cartagena",
                destination="barranquilla",
                efficiency_m_per_l=12500,
                price_cent_per_l=400000,
                criteria=["distance", "total_cost"],
            )
            self.assertEqual(cmp_after["results"][0]["edge_ids"], ["ctg_baq_via_al_mar_fwd"])
            self.assertEqual(cmp_after["results"][0]["toll_cost_cent"], 4290000)

            # 7. T14 & T15: Export -> preview -> idempotent commit + CLI parity
            exported = svc.export_canonical()
            preview = svc.preview_import(exported)
            self.assertTrue(preview["valid"])
            cur_rev = svc.health()["revision_number"]
            c1 = svc.commit_import(preview["candidate_id"], expected_revision=cur_rev, idempotency_key="op-1")
            self.assertFalse(c1["idempotent_replay"])
            c2 = svc.commit_import(preview["candidate_id"], expected_revision=cur_rev, idempotency_key="op-1")
            self.assertTrue(c2["idempotent_replay"])
            self.assertEqual(c1["revision_number"], c2["revision_number"])

            # Verify exported JSON loads cleanly in standalone C++ CLI and matches API
            exp_file = Path(tmp) / "exported.json"
            exp_file.write_text(json.dumps(exported, ensure_ascii=False), encoding="utf-8")
            proc = subprocess.run(
                [str(CLI_EXE), "--load", str(exp_file), "--route", "cartagena", "barranquilla", "--eff", "12.5", "--price", "4000", "--json"],
                capture_output=True, text=True, check=True, encoding="utf-8",
            )
            cli_by_c = {item["criterion"]: item for item in json.loads(proc.stdout)}
            self.assertEqual(cli_by_c["distance"]["edge_ids"], ["ctg_baq_via_al_mar_fwd"])
            self.assertEqual(cli_by_c["distance"]["toll_cost_cent"], 4290000)

            # 8. Statistics calculated in Python
            stats = svc.statistics("I")
            self.assertEqual(stats["network_summary"]["active_capitals"], 32)
            self.assertGreater(len(stats["distance_stats"]["histogram"]), 0)
            self.assertGreater(len(stats["toll_stats"]["histogram"]), 0)
            self.assertGreater(len(stats["bars_tolls_by_department"]["items"]), 0)
            self.assertGreaterEqual(stats["query_stats"]["total_queries"], 3)


if __name__ == "__main__":
    unittest.main()
