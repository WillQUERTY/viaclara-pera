import sys
import unittest
from decimal import Decimal
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
from audit_sources import name_key, numeric_id, check_url
from source_normalization import dane_coordinate, efficiency_m_per_l


class SourceContractTests(unittest.TestCase):
    def test_decimal_comma_is_source_specific(self):
        self.assertEqual(dane_coordinate("-74,815546", "longitude"), Decimal("-74.815546"))
        self.assertEqual(dane_coordinate("10,977961", "latitude"), Decimal("10.977961"))

    def test_ambiguous_or_nonfinite_coordinates_are_rejected(self):
        for value in ["1,000.5", "NaN", "Infinity", "", "10 000", "1e2"]:
            with self.subTest(value=value), self.assertRaises(ValueError):
                dane_coordinate(value, "latitude")

    def test_axis_bounds_and_unknown_axis(self):
        for value, axis in [("91", "latitude"), ("181", "longitude"), ("1", "x")]:
            with self.subTest(axis=axis), self.assertRaises(ValueError):
                dane_coordinate(value, axis)

    def test_ids_do_not_truncate_or_invent_missing_values(self):
        self.assertEqual(numeric_id("001.0"), "1")
        for value in [None, "", "1.5", "NaN", "Infinity", "-1", "A1"]:
            self.assertIsNone(numeric_id(value))

    def test_names_normalize_accents_but_keep_distinctions(self):
        self.assertEqual(name_key("RÍO BOGOTÁ"), name_key("Rio Bogota"))
        self.assertNotEqual(name_key("Los Garzones 1"), name_key("Los Garzones 2"))

    def test_efficiency_is_exact_and_bounded(self):
        self.assertEqual(efficiency_m_per_l("12.345"), 12345)
        for value in ["0", "-1", "12.3456", "NaN", "1000.001", "1,5", 12.3]:
            with self.subTest(value=value), self.assertRaises(ValueError):
                efficiency_m_per_l(value)

    def test_download_destinations_are_limited(self):
        check_url("https://www.datos.gov.co/resource/7gj8-j6i3.json")
        for value in ["http://www.datos.gov.co/", "https://example.com/", "file:///C:/Windows"]:
            with self.subTest(url=value), self.assertRaises(ValueError):
                check_url(value)


if __name__ == "__main__":
    unittest.main()
