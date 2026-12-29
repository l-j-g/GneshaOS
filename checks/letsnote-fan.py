"""Non-privileged checks: use temporary sysfs files, never the live EC."""
import importlib.util
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

spec = importlib.util.spec_from_file_location(
    "fan", Path(__file__).resolve().parents[1] / "modules/letsnote/fan.py"
)
fan = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fan)


class FanChecks(unittest.TestCase):
    def test_curve_and_fast_increase(self):
        base_state = fan.CURVE[0][1]
        first_threshold = fan.CURVE[1][0]
        self.assertEqual(fan.target_state(first_threshold - 20), base_state)
        self.assertEqual(fan.target_state(first_threshold - 0.1), base_state)
        for lower, state in fan.CURVE[1:]:
            self.assertEqual(fan.target_state(lower), state)
        top_threshold, top_state = fan.CURVE[-1]
        self.assertEqual(fan.next_state(top_threshold + 1, base_state, None, 0), (top_state, None))

    def test_cooling_delay_resets_when_temperature_rebounds(self):
        base_state = fan.CURVE[0][1]
        step_threshold, step_state = fan.CURVE[1]
        cool_temp = step_threshold - fan.HYSTERESIS_C - 1
        rebound_temp = step_threshold - fan.HYSTERESIS_C + 1
        delay = fan.COOLING_DELAY_SECONDS
        self.assertEqual(fan.next_state(cool_temp, step_state, None, 0), (step_state, 0))
        self.assertEqual(fan.next_state(cool_temp, step_state, 0, delay - 1), (step_state, 0))
        self.assertEqual(fan.next_state(rebound_temp, step_state, 0, delay), (step_state, None))
        self.assertEqual(fan.next_state(cool_temp, step_state, delay + 1, 2 * delay + 1), (base_state, None))
        top_state = fan.CURVE[-1][1]
        prev_top_state = fan.CURVE[-2][1]
        self.assertEqual(fan.next_state(cool_temp, top_state, 0, delay), (prev_top_state, None))

    def test_missing_or_invalid_sensor_fails_instead_of_ignoring_it(self):
        with tempfile.TemporaryDirectory() as directory:
            p = Path(directory) / "temp"
            p.write_text("49000")
            self.assertEqual(fan.read_temperatures({"SEN6": p}), {"SEN6": 49})
            # Sensor sanity bounds (0..125C) are checked explicitly by read_temperatures.
            for value in ["nan", "-1000", "126000", "bad"]:
                p.write_text(value)
                with self.assertRaises((ValueError, RuntimeError)):
                    fan.read_temperatures({"SEN6": p})
            p.unlink()
            with self.assertRaises(OSError):
                fan.read_temperatures({"SEN6": p})

    def test_fan_requests_and_original_levels_restored(self):
        with tempfile.TemporaryDirectory() as directory:
            paths = [Path(directory) / name for name in sorted(fan.FAN_CHANNELS)]
            for p in paths:
                p.write_text("0")
            commands = []
            base_state = fan.CURVE[0][1]
            with patch.object(fan, "acpi", side_effect=lambda cmd: commands.append(cmd) or 0):
                fan.set_fans(paths, base_state)
                self.assertEqual([p.read_text().strip() for p in paths], [str(base_state)] * len(paths))
                fan.restore(list(zip(paths, [0] * len(paths))))
            self.assertEqual(commands, [fan.FIRMWARE_COMMAND, fan.MODE_QUERY])
            self.assertEqual([p.read_text().strip() for p in paths], ["0"] * len(paths))

    def test_hot_or_failed_monitor_restores_firmware(self):
        safe_temp = fan.MANUAL_RESUME_C - 25
        for temperatures in [{"TCPU": fan.FIRMWARE_CUTOFF_C}, OSError("sensor lost")]:
            commands = []
            with tempfile.TemporaryDirectory() as directory:
                paths = [Path(directory) / name for name in sorted(fan.FAN_CHANNELS)]
                for p in paths:
                    p.write_text("0")
                readings = [{"TCPU": safe_temp}]
                if isinstance(temperatures, Exception):
                    readings.append(temperatures)
                else:
                    readings.extend([
                        temperatures,
                        {"TCPU": fan.MANUAL_RESUME_C},
                        {"TCPU": fan.MANUAL_RESUME_C - 1},
                        OSError("stop after resume"),
                    ])
                with patch.object(fan, "read_temperatures", side_effect=readings), \
                     patch.object(fan, "acpi", side_effect=lambda cmd: commands.append(cmd) or 0), \
                     patch.object(fan, "notify"), patch.object(fan.time, "sleep"):
                    with self.assertRaises(OSError):
                        fan.control({}, list(zip(paths, [0] * len(paths))))
                expected = [fan.MANUAL_COMMAND, fan.FIRMWARE_COMMAND, fan.MODE_QUERY]
                if not isinstance(temperatures, Exception):
                    expected += [fan.MANUAL_COMMAND, fan.FIRMWARE_COMMAND, fan.MODE_QUERY]
                self.assertEqual(commands, expected)
                self.assertEqual([p.read_text().strip() for p in paths], ["0"] * len(paths))


if __name__ == "__main__":
    unittest.main()
