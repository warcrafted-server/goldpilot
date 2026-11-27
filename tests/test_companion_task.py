import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from xml.etree import ElementTree

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "companion"))
from goldpilot_app import task


class TaskTests(unittest.TestCase):
    def test_schedule_xml_and_create_command(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            executable = root / "python.exe"
            (root / "pythonw.exe").touch()
            calls = []

            class Result:
                returncode = 0
                stdout = b""
                stderr = b""

            def runner(arguments, **kwargs):
                calls.append(arguments)
                xml_path = Path(arguments[arguments.index("/XML") + 1])
                xml = xml_path.read_bytes().decode("utf-16")
                self.assertNotIn("ns0:", xml)
                tree = ElementTree.fromstring(xml)
                ns = {"t": task._NS}
                principal = tree.find(".//t:Principal", ns)
                actions = tree.find("t:Actions", ns)
                self.assertEqual(principal.attrib, {"id": "Author"})
                self.assertIsNone(principal.text)
                self.assertEqual(actions.attrib, {"Context": "Author"})
                self.assertIsNone(actions.text)
                self.assertEqual(tree.findtext(".//t:Interval", namespaces=ns), "PT15M")
                self.assertEqual(tree.findtext(".//t:MultipleInstancesPolicy", namespaces=ns), "IgnoreNew")
                self.assertEqual(tree.findtext(".//t:LogonType", namespaces=ns), "InteractiveToken")
                self.assertEqual(tree.findtext(".//t:Command", namespaces=ns), str(root / "pythonw.exe"))
                self.assertEqual(tree.findtext(".//t:WorkingDirectory", namespaces=ns), str(root / "companion & addons"))
                return Result()

            with patch.object(task, "__file__", str(root / "companion & addons" / "goldpilot_app" / "task.py")):
                task.run("instalar", runner, "win32", executable, {"USERDOMAIN": "DOMAIN", "USERNAME": "User"})
            self.assertEqual(calls[0][:5], ["schtasks.exe", "/Create", "/TN", task.TASK_NAME, "/XML"])
            self.assertEqual(calls[0][-1], "/F")
            self.assertFalse(Path(calls[0][5]).exists())

    def test_commands_and_platform(self):
        calls = []

        class Result:
            returncode = 0
            stdout = b""
            stderr = b""

        def runner(arguments, **kwargs):
            calls.append(arguments)
            return Result()

        task.run("quitar", runner, "win32")
        task.run("estado", runner, "win32")
        self.assertEqual(calls, [
            ["schtasks.exe", "/Delete", "/TN", task.TASK_NAME, "/F"],
            ["schtasks.exe", "/Query", "/TN", task.TASK_NAME],
        ])
        with self.assertRaisesRegex(RuntimeError, "solo está disponible en Windows"):
            task.run("estado", runner, "linux")

    def test_missing_pythonw(self):
        with tempfile.TemporaryDirectory() as directory:
            with self.assertRaisesRegex(RuntimeError, "No se encuentra pythonw.exe"):
                task.run("instalar", platform="win32", executable=Path(directory) / "python.exe")

    def test_estado_uses_return_code_not_localized_output(self):
        class Result:
            stdout = "texto localizado"
            stderr = ""

            def __init__(self, returncode):
                self.returncode = returncode

        self.assertEqual(task.run("estado", lambda *a, **k: Result(0), "win32"), "Tarea instalada.")
        self.assertEqual(task.run("estado", lambda *a, **k: Result(1), "win32"), "Tarea no instalada.")


if __name__ == "__main__":
    unittest.main()
