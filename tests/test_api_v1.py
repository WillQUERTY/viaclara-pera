import tempfile
import unittest
from pathlib import Path

from fastapi.testclient import TestClient

from backend.app.main import create_app


class FastApiV1Tests(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        app = create_app(db_path=Path(self._tmp.name) / "api_test.sqlite3", auto_load_default=True)
        self.client = TestClient(app)

    def test_health_cities_compare_and_statistics(self):
        h = self.client.get("/api/v1/health")
        self.assertEqual(h.status_code, 200)
        h_json = h.json()
        self.assertEqual(h_json["status"], "ok")
        self.assertTrue(h_json["synchronized"])
        self.assertEqual(h_json["active_capitals"], 32)
        self.assertEqual(h_json["road_connected_capitals"], 27)

        cities = self.client.get("/api/v1/cities?only_capitals=true").json()
        self.assertEqual(len(cities["items"]), 32)

        # Compare Cartagena -> Barranquilla with Dijkstra trace
        cmp_resp = self.client.post(
            "/api/v1/routes/compare",
            json={
                "origin": "cartagena",
                "destination": "barranquilla",
                "efficiency_m_per_l": 12500,
                "price_cent_per_l": 400000,
                "vehicle_category": "I",
                "include_trace": True,
            },
        )
        self.assertEqual(cmp_resp.status_code, 200)
        data = cmp_resp.json()
        by_c = {r["criterion"]: r for r in data["results"]}
        self.assertEqual(by_c["distance"]["distance_m"], 111942)
        self.assertEqual(by_c["distance"]["toll_cost_cent"], 2590000)
        self.assertEqual(by_c["total_cost"]["total_cost_cent"], 6172144)
        self.assertGreater(len(by_c["distance"]["trace"]), 0)

        # Descriptive statistics endpoint for Flutter dashboard
        st = self.client.get("/api/v1/statistics?category=I")
        self.assertEqual(st.status_code, 200)
        st_json = st.json()
        self.assertEqual(st_json["network_summary"]["active_capitals"], 32)
        self.assertGreater(len(st_json["distance_stats"]["histogram"]), 0)
        self.assertGreater(len(st_json["toll_stats"]["histogram"]), 0)
        self.assertGreaterEqual(st_json["query_stats"]["total_queries"], 1)

    def test_crud_conflict_protection_and_empty_session(self):
        rev = self.client.get("/api/v1/health").json()["revision_number"]

        # R18: Cannot delete referenced node
        del_ref = self.client.delete(f"/api/v1/nodes/bogota?expected_revision={rev}")
        self.assertEqual(del_ref.status_code, 409)

        # Create, edit, and delete a new isolated node
        created = self.client.post(
            "/api/v1/nodes",
            json={
                "id": "puerto_nino",
                "name": "Puerto Niño",
                "department": "Boyacá",
                "divipola_code": "15572",
                "kind": "junction",
                "lon": -74.55,
                "lat": 5.98,
                "is_capital": False,
                "active": True,
                "expected_revision": rev,
            },
        )
        self.assertEqual(created.status_code, 201)
        rev2 = created.json()["revision_number"]
        self.assertEqual(rev2, rev + 1)

        # Stale revision -> 409 Conflict
        stale = self.client.patch(
            "/api/v1/nodes/puerto_nino",
            json={"name": "Stale", "expected_revision": rev},
        )
        self.assertEqual(stale.status_code, 409)

        # Valid edit + delete
        edited = self.client.patch(
            "/api/v1/nodes/puerto_nino",
            json={"name": "Puerto Niño (Editado)", "expected_revision": rev2},
        )
        self.assertEqual(edited.status_code, 200)
        rev3 = edited.json()["revision_number"]

        deleted = self.client.delete(f"/api/v1/nodes/puerto_nino?expected_revision={rev3}")
        self.assertEqual(deleted.status_code, 200)
        rev4 = deleted.json()["revision_number"]

        # Reset to empty requires confirm_reset=true
        no_confirm = self.client.post(
            "/api/v1/sessions/initialize",
            json={"mode": "empty", "expected_revision": rev4, "confirm_reset": False},
        )
        self.assertEqual(no_confirm.status_code, 409)

        reset_ok = self.client.post(
            "/api/v1/sessions/initialize",
            json={"mode": "empty", "expected_revision": rev4, "confirm_reset": True},
        )
        self.assertEqual(reset_ok.status_code, 200)
        self.assertEqual(reset_ok.json()["session_mode"], "empty")
        self.assertEqual(reset_ok.json()["active_nodes"], 0)

    def test_import_preview_and_idempotent_commit(self):
        exported = self.client.get("/api/v1/datasets/export").json()
        prev = self.client.post("/api/v1/imports/preview", json={"payload": exported})
        self.assertEqual(prev.status_code, 200)
        cand = prev.json()
        self.assertTrue(cand["valid"])
        rev = cand["base_revision"]

        c1 = self.client.post(
            f"/api/v1/imports/{cand['candidate_id']}/commit",
            json={"expected_revision": rev, "idempotency_key": "k-1"},
        )
        self.assertEqual(c1.status_code, 200)
        self.assertFalse(c1.json()["idempotent_replay"])

        c2 = self.client.post(
            f"/api/v1/imports/{cand['candidate_id']}/commit",
            json={"expected_revision": rev, "idempotency_key": "k-1"},
        )
        self.assertEqual(c2.status_code, 200)
        self.assertTrue(c2.json()["idempotent_replay"])

    def test_pilot_cordialidad_forensic_endpoint(self):
        r = self.client.get("/api/v1/pilot/cordialidad/ida?m_per_l=12500&cent_per_l=400000")
        self.assertEqual(r.status_code, 200)
        data = r.json()
        self.assertEqual(data["distance_m"], 111942)
        self.assertEqual(data["toll_total_cent"], 2590000)
        self.assertEqual(data["metrics"]["total_cent"], 6172144)

    def test_municipal_network_routing_and_mode_switch(self):
        h = self.client.get("/api/v1/health").json()
        self.assertGreater(h["active_nodes"], 200)
        self.assertGreater(h["active_municipalities"], 180)

        # Direct municipal route in Cesar: Valledupar -> Agustín Codazzi (Peaje San Diego $7,400)
        r = self.client.post(
            "/api/v1/routes/compare",
            json={
                "origin": "valledupar",
                "destination": "agustin_codazzi",
                "efficiency_m_per_l": 12500,
                "price_cent_per_l": 400000,
                "vehicle_category": "I",
                "include_trace": True,
            },
        )
        self.assertEqual(r.status_code, 200)
        by_c = {item["criterion"]: item for item in r.json()["results"]}
        self.assertEqual(by_c["total_cost"]["status"], "ok")
        self.assertEqual(by_c["total_cost"]["toll_cost_cent"], 740000)
        self.assertIn("san_diego_cesar", by_c["total_cost"]["node_ids"])

        # Switch cleanly to 32-capitals Parcial 3 baseline and back to municipal
        sw1 = self.client.post(
            "/api/v1/sessions/initialize",
            json={"mode": "national_default", "expected_revision": h["revision_number"], "confirm_reset": True},
        )
        self.assertEqual(sw1.status_code, 200)
        self.assertEqual(sw1.json()["dataset_id"], "pera_colombia_capitales_v1")
        self.assertEqual(sw1.json()["active_nodes"], 44)

        sw2 = self.client.post(
            "/api/v1/sessions/initialize",
            json={"mode": "national_municipal", "expected_revision": sw1.json()["revision_number"], "confirm_reset": True},
        )
        self.assertEqual(sw2.status_code, 200)
        self.assertEqual(sw2.json()["dataset_id"], "pera_colombia_municipios_v2")
        self.assertGreater(sw2.json()["active_nodes"], 200)


if __name__ == "__main__":
    unittest.main()
