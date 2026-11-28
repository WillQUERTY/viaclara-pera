import json
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
from validate_pilot_data import extract_utpn, independent_station_ids, peso_amount, publishable, exemption_covers


class PilotValidationTests(unittest.TestCase):
    def test_operator_money_not_ambiguous_csv_format(self):
        self.assertEqual(peso_amount("$22.200"), 22200)
        self.assertEqual(peso_amount("$ 0"), 0)
        for value in ["12,600", "12.60", "-100", "NaN", "1.200.00"]:
            with self.subTest(value=value), self.assertRaises(ValueError):
                peso_amount(value)

    def test_downloaded_operator_prices_and_identity_are_extractable_without_js(self):
        html = (ROOT / "data/raw/pilot_extra_20261127T233900168441Z/utpn_tariffs.html").read_text(encoding="utf-8")
        locations, rates = extract_utpn(html)
        self.assertEqual({r["nombre"]: int(r["tarifa"]) for r in rates}, {"BAYUNCA": 12600, "GALAPA": 13300})
        self.assertEqual({r["nombre"]: r["id"] for r in locations}, {"BAYUNCA": "54", "GALAPA": "57"})
        self.assertTrue(all("toltip" not in r for r in locations))

    def test_changed_operator_layout_is_not_silently_empty(self):
        with self.assertRaises(ValueError):
            extract_utpn("<html><p>data unavailable</p></html>")

    def test_galapa_and_galapa02_are_not_the_same_location(self):
        same, distance = independent_station_ids((-74.902122, 10.837533), (-74.83706099, 10.882175))
        self.assertFalse(same)
        self.assertGreater(distance, 8000)

    def test_galapa_operator_point_conflicts_with_government_point(self):
        same, distance = independent_station_ids((-74.902122, 10.837533), (-74.8945263, 10.9292405))
        self.assertFalse(same)
        self.assertGreater(distance, 10_000)

    def test_station_agreement_is_a_tolerance_screen_not_name_matching(self):
        same, distance = independent_station_ids((-75.365173, 10.546992), (-75.3651177, 10.5469428))
        self.assertTrue(same)
        self.assertLess(distance, 10)

    def test_tariffs_alone_do_not_approve_routing(self):
        self.assertFalse(publishable({"tariffs": "approved"}))

    def test_papiros_exemption_is_limited_by_category_and_date(self):
        review = json.loads((ROOT / "data/reviews/pilot_caribe_2026-11-27.json").read_text(encoding="utf-8"))["pdf_reviews"][0]
        self.assertTrue(exemption_covers(review, "I", "2026-11-27"))
        self.assertFalse(exemption_covers(review, "III", "2026-11-27"))
        self.assertFalse(exemption_covers(review, "I", "2027-05-12"))
        self.assertFalse(exemption_covers(review, "I", "2026-05-11"))

    def test_official_domain_draft_cannot_authorize_zero_tariff(self):
        review = json.loads((ROOT / "data/reviews/pilot_caribe_2026-11-27.json").read_text(encoding="utf-8"))["pdf_reviews"][0]
        self.assertFalse(exemption_covers({**review, "publication_type": "draft_with_RAD_S_placeholders"}, "I", "2026-11-27"))

    def test_all_required_data_and_cost_model_must_pass(self):
        keys = ["connectivity", "driving_directions", "distance", "toll_coverage", "tariffs", "time_method", "cost_model"]
        checks = dict.fromkeys(keys, "approved")
        self.assertTrue(publishable(checks))
        for key in keys:
            with self.subTest(key=key):
                self.assertFalse(publishable({**checks, key: "pending"}))
                self.assertFalse(publishable({**checks, key: "rejected"}))


if __name__ == "__main__":
    unittest.main()
