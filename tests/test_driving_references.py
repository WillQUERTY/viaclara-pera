import copy
import json
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
from validate_driving_references import check_reference


class DrivingReferenceTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.payload = json.loads((ROOT / "data/raw/routing_reference_20261127T235123443265Z/cordialidad_forward.json").read_text(encoding="utf-8"))

    def test_consistent_reference_does_not_become_current_road_truth(self):
        result = check_reference(self.payload)
        self.assertTrue(result["accepted_as_external_model_reference"])
        self.assertFalse(result["accepted_as_current_road_truth"])
        self.assertIsNone(result["source_data_version"])

    def test_inconsistent_reported_distance_is_rejected(self):
        payload = copy.deepcopy(self.payload)
        payload["routes"][0]["distance"] *= 2
        with self.assertRaises(ValueError):
            check_reference(payload)

    def test_remote_snap_is_rejected(self):
        payload = copy.deepcopy(self.payload)
        payload["waypoints"][0]["distance"] = 1000
        with self.assertRaises(ValueError):
            check_reference(payload)

    def test_invalid_time_estimate_is_rejected(self):
        payload = copy.deepcopy(self.payload)
        payload["routes"][0]["duration"] = -1
        with self.assertRaises(ValueError):
            check_reference(payload)


if __name__ == "__main__":
    unittest.main()
