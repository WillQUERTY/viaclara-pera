import sqlite3
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from storage.consolidate import ROOT, Importer, consolidate
from storage.db import connect, migrate, tariff_references_on


class MigrationTests(unittest.TestCase):
    def test_migrations_idempotent_and_foreign_keys_enabled(self):
        c = connect(":memory:")
        self.addCleanup(c.close)
        migrate(c)
        migrate(c)
        self.assertEqual(c.execute("SELECT count(*) FROM schema_migration").fetchone()[0], 7)
        self.assertEqual(c.execute("PRAGMA foreign_keys").fetchone()[0], 1)
        self.assertEqual(c.execute("PRAGMA integrity_check").fetchone()[0], "ok")

    def test_failed_migration_rolls_back_schema_and_version(self):
        with tempfile.TemporaryDirectory() as folder:
            p = Path(folder)
            (p / "001_invalid.sql").write_text("CREATE TABLE probe(id INTEGER); INSERT INTO absent VALUES(1);")
            c = connect(":memory:")
            self.addCleanup(c.close)
            with self.assertRaises(sqlite3.OperationalError):
                migrate(c, p)
            self.assertEqual(c.execute("SELECT count(*) FROM sqlite_master WHERE name='probe'").fetchone()[0], 0)
            self.assertEqual(c.execute("SELECT count(*) FROM schema_migration").fetchone()[0], 0)

    def test_changed_migration_is_rejected(self):
        with tempfile.TemporaryDirectory() as folder:
            p = Path(folder)
            file = p / "001_initial.sql"
            file.write_text("CREATE TABLE probe(id INTEGER);")
            c = connect(":memory:")
            self.addCleanup(c.close)
            migrate(c, p)
            file.write_text("CREATE TABLE probe(id TEXT);")
            with self.assertRaisesRegex(RuntimeError, "changed"):
                migrate(c, p)

    def test_duplicate_versions_are_rejected(self):
        with tempfile.TemporaryDirectory() as folder:
            p = Path(folder)
            (p / "001_a.sql").write_text("SELECT 1;")
            (p / "001_b.sql").write_text("SELECT 1;")
            c = connect(":memory:")
            self.addCleanup(c.close)
            with self.assertRaisesRegex(RuntimeError, "Duplicate"):
                migrate(c, p)


class ConsolidatedDataTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.seed = connect(":memory:")
        migrate(cls.seed)
        cls.import_result = consolidate(cls.seed)

    @classmethod
    def tearDownClass(cls):
        cls.seed.close()

    def setUp(self):
        self.c = connect(":memory:")
        self.seed.backup(self.c)
        self.addCleanup(self.c.close)
        self.writer = Importer(self.c, ROOT, "test-batch", "2026-11-28T00:00:00+00:00")
        self.review = self.c.execute("SELECT review_id FROM review WHERE verdict='approved' LIMIT 1").fetchone()[0]
        self.record = self.c.execute("SELECT record_id FROM source_record LIMIT 1").fetchone()[0]
        self.document = self.c.execute("SELECT document_id FROM source_document LIMIT 1").fetchone()[0]
        self.ref = dict(self.c.execute("SELECT * FROM tariff_reference LIMIT 1").fetchone())
        self.revision = self.c.execute("SELECT revision_id FROM routing_revision").fetchone()[0]

    def put(self, table, **values):
        self.writer.put(table, **values)

    def test_initial_counts_and_no_false_routing_approval(self):
        counts = self.import_result["counts"]
        self.assertEqual(counts["territorial_unit"], 1122)
        self.assertEqual(counts["station_observation"], 306)
        self.assertEqual(counts["tariff_observation"], 5524)
        self.assertEqual(counts["road_feature_observation"], 73)
        self.assertEqual(counts["fuel_price_reference"], 0)
        self.assertEqual(self.import_result["active_graph_edges"], 0)
        self.assertEqual(self.import_result["published_revisions"], 0)
        self.assertEqual(self.import_result["foreign_key_errors"], [])
        self.assertEqual(self.import_result["integrity_check"], "ok")

    def test_import_is_idempotent(self):
        first = self.c.total_changes
        result = consolidate(self.c)
        self.assertTrue(result["already_imported"])
        self.assertEqual(self.c.total_changes, first)

    def test_socrata_dataset_identity_preserves_license_and_resource(self):
        rows = self.c.execute("SELECT source_id,license_label FROM source_dataset WHERE external_resource_id='gdxc-w37w'").fetchall()
        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0]["license_label"], "CC_40_BY_SA")

    def test_source_integrity_failure_prevents_import(self):
        c = connect(":memory:")
        self.addCleanup(c.close)
        migrate(c)
        with patch("storage.consolidate.sha", return_value="0" * 64):
            with self.assertRaisesRegex(ValueError, "integrity"):
                consolidate(c)
        self.assertEqual(c.execute("SELECT count(*) FROM import_batch").fetchone()[0], 0)

    def test_failure_mid_import_rolls_back_all_domain_rows(self):
        c = connect(":memory:")
        self.addCleanup(c.close)
        migrate(c)
        with patch.object(Importer, "load_fuel", side_effect=ValueError("injected interruption")):
            with self.assertRaisesRegex(ValueError, "interruption"):
                consolidate(c)
        for table in ["import_batch", "source_document", "territorial_unit", "tariff_reference"]:
            self.assertEqual(c.execute(f"SELECT count(*) FROM {table}").fetchone()[0], 0)
        self.assertFalse(c.in_transaction)

    def test_review_day_is_not_an_invented_validity_interval(self):
        self.assertEqual(len(tariff_references_on(self.c, "2026-11-27")), 5)
        self.assertEqual(len(tariff_references_on(self.c, "2026-11-28")), 0)
        with self.assertRaises(ValueError):
            tariff_references_on(self.c, "2026-02-30")

    def test_same_category_code_has_distinct_schemes(self):
        rows = self.c.execute("SELECT category_id,scheme_id FROM tariff_category WHERE code='I'").fetchall()
        self.assertEqual(len(rows), 2)
        self.assertNotEqual(rows[0]["category_id"], rows[1]["category_id"])
        self.assertNotEqual(rows[0]["scheme_id"], rows[1]["scheme_id"])

    def test_missing_external_ids_stay_missing(self):
        self.assertEqual(self.c.execute("SELECT count(*) FROM station_observation WHERE external_key IS NULL").fetchone()[0], 7)
        self.assertEqual(self.c.execute("SELECT count(*) FROM station_observation WHERE external_key IS NULL AND assignment_id IS NOT NULL").fetchone()[0], 0)
        names = self.c.execute("SELECT display_name FROM toll_station WHERE display_name LIKE 'GALAPA%'").fetchall()
        self.assertEqual({r[0] for r in names}, {"GALAPA", "GALAPA 02"})

    def test_conflicting_locations_are_both_retained(self):
        rows = self.c.execute("""SELECT o.longitude,o.latitude FROM station_observation o
            JOIN station_identifier_assignment a USING(assignment_id)
            JOIN toll_station s USING(station_id) WHERE s.display_name='GALAPA'""").fetchall()
        self.assertEqual(len(rows), 3)
        self.assertGreater(max(r["latitude"] for r in rows) - min(r["latitude"] for r in rows), 0.09)

    def test_observations_and_mappings_cannot_be_rewritten(self):
        for sql in ["UPDATE station_observation SET source_name='merged'",
                    "DELETE FROM tariff_observation", "UPDATE station_identifier_assignment SET external_key='other'"]:
            with self.assertRaises(sqlite3.IntegrityError):
                self.c.execute(sql)

    def test_assignment_cannot_attach_to_another_external_id(self):
        row = dict(self.c.execute("SELECT * FROM station_observation WHERE assignment_id IS NOT NULL LIMIT 1").fetchone())
        row.update(observation_id="test-observation", record_id=self.record, external_key="wrong-key")
        # Use an unused record so uniqueness does not mask the FK assertion.
        row["record_id"] = self.c.execute("""SELECT record_id FROM source_record WHERE record_id NOT IN
            (SELECT record_id FROM station_observation) LIMIT 1""").fetchone()[0]
        with self.assertRaisesRegex(sqlite3.IntegrityError, "FOREIGN KEY"):
            self.put("station_observation", **row)

    def test_assignment_correction_does_not_retarget_history(self):
        a = dict(self.c.execute("SELECT * FROM station_identifier_assignment LIMIT 1").fetchone())
        original = self.c.execute("SELECT count(*) FROM station_observation WHERE assignment_id=?", (a["assignment_id"],)).fetchone()[0]
        old_assignment = a["assignment_id"]
        a.update(assignment_id="test-correction", supersedes_id=old_assignment,
                 station_id=self.c.execute("SELECT station_id FROM toll_station WHERE station_id<>? LIMIT 1", (a["station_id"],)).fetchone()[0])
        self.put("station_identifier_assignment", **a)
        self.assertEqual(self.c.execute("SELECT count(*) FROM station_observation WHERE assignment_id=?", (old_assignment,)).fetchone()[0], original)
        self.assertEqual(self.c.execute("SELECT count(*) FROM current_station_identifier WHERE assignment_id=?", (old_assignment,)).fetchone()[0], 0)

    def test_candidate_identity_can_progress_by_an_appended_approved_review(self):
        row = self.c.execute("SELECT * FROM current_toll_station_identity WHERE display_name='GALAPA 02'").fetchone()
        self.assertEqual(row["identity_state"], "candidate")
        a = dict(self.c.execute("SELECT * FROM station_identifier_assignment WHERE station_id=? LIMIT 1", (row["station_id"],)).fetchone())
        a.update(supersedes_id=a["assignment_id"], assignment_id="reviewed-galapa02", review_id=self.review)
        self.put("station_identifier_assignment", **a)
        self.assertEqual(self.c.execute("SELECT identity_state FROM current_toll_station_identity WHERE station_id=?", (row["station_id"],)).fetchone()[0], "identified")

    def test_suspension_cannot_use_null_as_zero(self):
        rule = dict(self.c.execute("SELECT * FROM toll_rule WHERE rule_kind='date_suspension'").fetchone())
        rule.update(rule_id="null-suspension", amount_override_cop_cent=None)
        with self.assertRaisesRegex(sqlite3.IntegrityError, "explicit zero"):
            self.put("toll_rule", **rule)

    def test_negative_or_fractional_money_rejected(self):
        for amount in [-1, 1.25]:
            ref = {**self.ref, "reference_id": "invalid-amount", "amount_cop_cent": amount, "supersedes_id": self.ref["reference_id"]}
            with self.assertRaises(sqlite3.IntegrityError):
                self.put("tariff_reference", **ref)

    def test_overlap_rejected_and_correction_preserves_old_snapshot_book(self):
        with self.assertRaisesRegex(sqlite3.IntegrityError, "Overlapping"):
            self.put("tariff_reference", **{**self.ref, "reference_id": "ambiguous"})
        correction = {**self.ref, "reference_id": "corrected", "amount_cop_cent": 123,
                      "supersedes_id": self.ref["reference_id"]}
        self.put("tariff_reference", **correction)
        self.put("tariff_reference_evidence", reference_id="corrected", record_id=self.record)
        self.assertEqual(self.c.execute("SELECT amount_cop_cent FROM tariff_reference WHERE reference_id=?", (self.ref["reference_id"],)).fetchone()[0], self.ref["amount_cop_cent"])
        self.assertEqual(self.c.execute("SELECT count(*) FROM revision_tariff_reference WHERE reference_id=?", (self.ref["reference_id"],)).fetchone()[0], 1)
        self.assertEqual(self.c.execute("SELECT amount_cop_cent FROM current_approved_tariff_reference WHERE reference_id='corrected'").fetchone()[0], 123)

    def test_interval_overlap_and_exclusive_end(self):
        t = {**self.ref, "reference_id": "interval", "scope_kind": "effective_interval",
             "reviewed_for_date": None, "effective_from": "2026-12-01", "effective_to_exclusive": "2027-01-01"}
        self.put("tariff_reference", **t)
        self.put("tariff_reference_evidence", reference_id="interval", record_id=self.record)
        with self.assertRaisesRegex(sqlite3.IntegrityError, "Overlapping"):
            self.put("tariff_reference", **{**t, "reference_id": "intersect", "effective_from": "2026-12-31", "effective_to_exclusive": "2027-02-01"})
        self.put("tariff_reference", **{**t, "reference_id": "adjacent", "effective_from": "2027-01-01", "effective_to_exclusive": "2027-02-01"})
        self.assertEqual(len(tariff_references_on(self.c, "2026-12-31")), 1)
        self.assertEqual(len(tariff_references_on(self.c, "2027-01-01")), 0)  # adjacent lacks reviewed evidence

    def test_fuel_unknown_units_cannot_be_approved_by_accident(self):
        observation = self.c.execute("SELECT observation_id FROM fuel_price_observation LIMIT 1").fetchone()[0]
        with self.assertRaisesRegex(sqlite3.IntegrityError, "gallon"):
            self.put("fuel_price_reference", reference_id="invalid-fuel", observation_id=observation,
                     amount_cop_cent_per_l=100, conversion_factor_decimal="3.785411784",
                     reviewed_for_date="2026-11-27", review_id=self.review)

    def test_draft_cannot_be_activated_or_published(self):
        with self.assertRaisesRegex(sqlite3.IntegrityError, "published"):
            self.c.execute("UPDATE routing_dataset SET active_revision_id=?", (self.revision,))
        with self.assertRaises(sqlite3.IntegrityError):
            self.c.execute("UPDATE routing_revision SET status='validated'")
        with self.assertRaises(sqlite3.IntegrityError):
            self.c.execute("UPDATE routing_revision SET status='published'")

    def synthetic_graph(self):
        # Synthetic topology exists only in this isolated test database.
        for node, longitude in [("test-a", -75.0), ("test-b", -74.9)]:
            self.put("graph_node_identity", node_id=node, kind="city_access")
            self.put("revision_node", revision_id=self.revision, node_id=node, longitude=longitude,
                     latitude=10.0, active=1, evidence_record_id=self.record)
        for city, node in zip(self.c.execute("SELECT city_id FROM city LIMIT 2").fetchall(), ["test-a", "test-b"]):
            self.put("revision_city", revision_id=self.revision, city_id=city[0], node_id=node,
                     display_name="SYNTHETIC TEST", review_id=self.review)
        self.put("graph_edge_identity", edge_id="test-edge")
        self.put("revision_edge", revision_id=self.revision, edge_id="test-edge",
                 from_node_id="test-a", to_node_id="test-b", corridor_id=None, distance_m=100,
                 duration_s=None, duration_kind="unknown", active=1, toll_coverage="verified",
                 geometry_json=None, evidence_record_id=self.record)

    def test_cross_revision_endpoint_is_rejected(self):
        self.synthetic_graph()
        with self.assertRaisesRegex(sqlite3.IntegrityError, "FOREIGN KEY"):
            self.c.execute("UPDATE revision_edge SET to_node_id='not-in-this-revision'")

    def mark_synthetic_checks(self):
        self.c.execute("UPDATE revision_check SET outcome='passed',report_document_id=?,details='SYNTHETIC TEST FIXTURE'", (self.document,))
        self.c.execute("UPDATE routing_revision SET content_sha256=?", ("f" * 64,))

    def test_editing_draft_invalidates_prior_checks(self):
        self.synthetic_graph()
        self.mark_synthetic_checks()
        self.c.execute("UPDATE revision_edge SET distance_m=101")
        self.assertEqual(self.c.execute("SELECT count(*) FROM revision_check WHERE outcome='passed'").fetchone()[0], 0)
        self.assertIsNone(self.c.execute("SELECT content_sha256 FROM routing_revision").fetchone()[0])
        self.mark_synthetic_checks()
        self.c.execute("UPDATE routing_revision SET reviewed_for_date='2026-11-28'")
        self.assertEqual(self.c.execute("SELECT count(*) FROM revision_check WHERE outcome='passed'").fetchone()[0], 0)

    def test_snapshot_can_be_published_then_cannot_be_mutated(self):
        self.synthetic_graph()
        self.mark_synthetic_checks()
        self.c.execute("UPDATE routing_revision SET status='validated'")
        with self.assertRaisesRegex(sqlite3.IntegrityError, "draft"):
            self.c.execute("UPDATE revision_edge SET distance_m=101")
        with self.assertRaises(sqlite3.IntegrityError):
            self.c.execute("UPDATE routing_revision SET scope_description='edited'")
        self.c.execute("UPDATE routing_revision SET status='published'")
        self.c.execute("UPDATE routing_dataset SET active_revision_id=?", (self.revision,))
        self.assertEqual(self.c.execute("SELECT count(*) FROM active_graph_edge").fetchone()[0], 1)
        with self.assertRaises(sqlite3.IntegrityError):
            self.c.execute("DELETE FROM revision_check")

    def test_adding_evidence_invalidates_draft_and_is_blocked_after_validation(self):
        self.synthetic_graph()
        self.mark_synthetic_checks()
        self.put("tariff_reference_evidence", reference_id=self.ref["reference_id"], record_id=self.record)
        self.assertIsNone(self.c.execute("SELECT content_sha256 FROM routing_revision").fetchone()[0])
        self.mark_synthetic_checks()
        self.c.execute("UPDATE routing_revision SET status='validated'")
        other = self.c.execute("SELECT record_id FROM source_record WHERE record_id<>? LIMIT 1", (self.record,)).fetchone()[0]
        with self.assertRaisesRegex(sqlite3.IntegrityError, "sealed"):
            self.put("tariff_reference_evidence", reference_id=self.ref["reference_id"], record_id=other)

    def test_scope_date_cannot_reuse_previous_day_tariffs(self):
        self.synthetic_graph()
        self.c.execute("UPDATE routing_revision SET reviewed_for_date='2026-11-28'")
        self.mark_synthetic_checks()
        with self.assertRaisesRegex(sqlite3.IntegrityError, "snapshot date"):
            self.c.execute("UPDATE routing_revision SET status='validated'")

    def test_experimental_profile_cannot_be_published_even_with_passed_checks(self):
        self.synthetic_graph()
        self.put("preparation_profile", profile_id="test-profile", definition_json="{}", content_sha256="a"*64)
        self.put("revision_preparation_profile", revision_id=self.revision, profile_id="test-profile",
                 source_data_timestamp="2026-11-28T00:31:15Z", experimental_only=1)
        self.mark_synthetic_checks()
        with self.assertRaisesRegex(sqlite3.IntegrityError, "Experimental"):
            self.c.execute("UPDATE routing_revision SET status='validated'")


if __name__ == "__main__":
    unittest.main()
