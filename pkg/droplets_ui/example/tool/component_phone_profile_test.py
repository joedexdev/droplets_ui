import unittest

import component_phone_profile as profile


class ComponentPhoneProfileTest(unittest.TestCase):
    def test_parse_ged_matches_private_parser(self):
        parsed = profile.parse_ged("36 390000\n", "0 0 100\n")
        self.assertEqual(parsed["frequencyKHz"], 390000)
        self.assertEqual(parsed["loadingPercent"], 0)
        busy = profile.parse_ged("12 950000", "99 0 1")
        self.assertEqual(busy["frequencyKHz"], 950000)
        self.assertEqual(busy["loadingPercent"], 99)
        self.assertEqual(profile.parse_ged("390000", "37 63 0")["frequencyKHz"], 390000)
        with self.assertRaises(ValueError):
            profile.parse_ged("", "")

    def test_parse_display_ignores_serials(self):
        info = profile.parse_display(
            'DisplayDeviceInfo{"Built-in Screen": ... renderFrameRate 60.0, '
            'fps=60.0, uniqueId="local:0"}'
        )
        self.assertEqual(info["renderFrameRate"], 60.0)

    def test_parse_battery_thermal_meminfo(self):
        battery = profile.parse_battery(
            "  level: 76\n  scale: 100\n  temperature: 282\n  voltage: 4255\n  status: 2\n"
        )
        self.assertEqual(battery["levelPercent"], 76)
        self.assertEqual(battery["temperatureC"], 28.2)
        self.assertEqual(battery["voltageMv"], 4255)
        thermal = profile.parse_thermal(
            "Thermal Status: 0\n"
            "\tTemperature{mValue=41.4, mType=0, mName=CPU, mStatus=0}\n"
            "\tTemperature{mValue=42.0, mType=1, mName=GPU, mStatus=0}\n"
            "\tTemperature{mValue=28.0, mType=3, mName=SKIN, mStatus=0}\n"
        )
        self.assertEqual(thermal["thermalStatus"], 0)
        self.assertEqual(thermal["temperaturesC"]["CPU"], 41.4)
        self.assertEqual(thermal["temperaturesC"]["SKIN"], 28.0)
        mem = profile.parse_meminfo("TOTAL PSS: 123456 TOTAL RSS: 234567")
        self.assertEqual(mem, {"pssKiB": 123456, "rssKiB": 234567})
        self.assertEqual(profile.parse_meminfo("unavailable"), {})

    def test_summarize_rows_uses_round_medians_and_keeps_spread(self):
        rows = [
            {"component": "carousel-basic", "state": "rebuild", "round": 0,
             "frames": 100, "missedBudget": 2, "missedTolerance": 1,
             "hostBuilds": 101, "buildP50Us": 2000, "buildP95Us": 5000,
             "buildP99Us": 9000, "rasterP50Us": 1000, "rasterP95Us": 4000,
             "rasterP99Us": 8000, "totalP50Us": 5000, "totalP95Us": 12000,
             "totalP99Us": 18000, "pssKiB": 100000, "rssKiB": 150000,
             "gpu": {"medianMHz": 390.0, "medianLoadingPercent": 20},
             "round_": 0},
            {"component": "carousel-basic", "state": "rebuild", "round": 1,
             "frames": 100, "missedBudget": 4, "missedTolerance": 3,
             "hostBuilds": 102, "buildP50Us": 3000, "buildP95Us": 7000,
             "buildP99Us": 11000, "rasterP50Us": 1500, "rasterP95Us": 5000,
             "rasterP99Us": 9000, "totalP50Us": 6000, "totalP95Us": 14000,
             "totalP99Us": 20000, "pssKiB": 110000, "rssKiB": 160000,
             "gpu": {"medianMHz": 450.0, "medianLoadingPercent": 40},
             "round_": 1},
            {"component": "carousel-basic", "state": "idle", "round": 0,
             "frames": 0, "missedBudget": 0, "missedTolerance": 0,
             "hostBuilds": 0, "buildP50Us": 0, "buildP95Us": 0,
             "buildP99Us": 0, "rasterP50Us": 0, "rasterP95Us": 0,
             "rasterP99Us": 0, "totalP50Us": 0, "totalP95Us": 0,
             "totalP99Us": 0, "pssKiB": 90000, "rssKiB": 140000,
             "gpu": {"medianMHz": None, "medianLoadingPercent": None},
             "round_": 0},
        ]
        summary = profile.summarize_rows(rows)
        rebuild = next(
            row for row in summary
            if row["component"] == "carousel-basic" and row["state"] == "rebuild"
        )
        self.assertEqual(rebuild["rounds"], 2)
        self.assertEqual(rebuild["missedBudgetTotal"], 6)
        self.assertEqual(rebuild["missedToleranceByRound"], [1, 3])
        self.assertEqual(rebuild["buildP95UsMedian"], 6000)
        self.assertEqual(rebuild["pssKiBMedian"], 105000)
        self.assertEqual(rebuild["gpuMedianMHz"], 420.0)
        self.assertEqual(rebuild["gpuMedianLoadingPercent"], 30.0)
        idle = next(
            row for row in summary
            if row["component"] == "carousel-basic" and row["state"] == "idle"
        )
        self.assertIsNone(idle["buildP95UsMedian"])
        self.assertEqual(idle["framesByRound"], [0])


    def test_protocol_chunks_reassemble_long_messages(self):
        import json
        payload = json.dumps({"component": "select-search", "state": "query", "pad": "x" * 800})
        chunks = [payload[i:i + 350] for i in range(0, len(payload), 350)]
        parts = {}
        messages = []
        for index, chunk in enumerate(chunks):
            message = profile.consume_protocol_line(
                f"COMPONENT_PHONE_PART TRIAL {index} {len(chunks)} {chunk}\n", parts
            )
            if message:
                messages.append(message)
        self.assertEqual(len(messages), 1)
        self.assertEqual(messages[0][0], "COMPONENT_PHONE_TRIAL")
        self.assertEqual(json.loads(messages[0][1]), json.loads(payload))
        self.assertEqual(parts, {})
        tag, body = profile.consume_protocol_line("COMPONENT_PHONE_START {}\n", {})
        self.assertEqual((tag, body), ("COMPONENT_PHONE_START", "{}"))
        self.assertIsNone(profile.consume_protocol_line("unrelated log line\n", {}))

    def test_percentile_nearest_rank(self):
        self.assertEqual(profile.percentile([], .95), None)
        self.assertEqual(profile.percentile([1, 2, 3, 4, 5, 6, 7, 8, 9, 10], .95), 10)
        self.assertEqual(profile.percentile([1, 2, 3, 4, 5, 6, 7, 8, 9, 10], .5), 5)


if __name__ == "__main__":
    unittest.main()
