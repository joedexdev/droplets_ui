import unittest

import component_macos_profile
import summarize_component_phone


class SummarizeComponentPhoneTest(unittest.TestCase):
    def test_states_match_macos_collector_and_chrome_table_renders(self):
        self.assertEqual(
            summarize_component_phone.STATES,
            component_macos_profile.STATES,
        )
        table = summarize_component_phone.chrome_tables(
            {
                "summary": [
                    {
                        "demo": "glass-tabs-vertical",
                        "samples": 2,
                        "passiveFramesMedian": 90,
                        "passiveP50MedianMs": 16.5,
                        "passiveP95MedianMs": 16.7,
                        "passiveP99MedianMs": 22.0,
                        "interactionP50MedianMs": 16.5,
                        "interactionP95MedianMs": 16.7,
                        "interactionP99MedianMs": 17.2,
                        "interactionOverToleranceMedian": 0,
                        "jsHeapUsedAfterMedianKiB": 100.0,
                        "readyHostsMedian": 1,
                    }
                ]
            }
        )
        self.assertIn("`glass-tabs-vertical`", table)
        self.assertIn("100", table)


if __name__ == "__main__":
    unittest.main()
