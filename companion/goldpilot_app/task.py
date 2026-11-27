"""Gestión de la tarea programada de Windows."""

import os
import subprocess
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path
from xml.etree.ElementTree import Element, SubElement, register_namespace, tostring


TASK_NAME = "GoldPilot Companion"
_NS = "http://schemas.microsoft.com/windows/2004/02/mit/task"
register_namespace("", _NS)


def _tag(parent, name, value=None, attributes=None):
    element = SubElement(parent, f"{{{_NS}}}{name}", attributes or {})
    if value is not None:
        element.text = str(value)
    return element


def task_xml(pythonw, working_directory, user):
    root = Element(f"{{{_NS}}}Task", {"version": "1.2"})
    registration = _tag(root, "RegistrationInfo")
    _tag(registration, "URI", TASK_NAME)
    triggers = _tag(root, "Triggers")
    trigger = _tag(triggers, "TimeTrigger")
    _tag(trigger, "StartBoundary", datetime.now(timezone.utc).replace(microsecond=0).isoformat())
    _tag(trigger, "Enabled", "true")
    repetition = _tag(trigger, "Repetition")
    _tag(repetition, "Interval", "PT15M")
    _tag(repetition, "StopAtDurationEnd", "false")
    principals = _tag(root, "Principals")
    principal = _tag(principals, "Principal", attributes={"id": "Author"})
    _tag(principal, "UserId", user)
    _tag(principal, "LogonType", "InteractiveToken")
    _tag(principal, "RunLevel", "LeastPrivilege")
    settings = _tag(root, "Settings")
    for name, value in (("MultipleInstancesPolicy", "IgnoreNew"),
                        ("DisallowStartIfOnBatteries", "false"),
                        ("StopIfGoingOnBatteries", "false"),
                        ("StartWhenAvailable", "true"),
                        ("ExecutionTimeLimit", "PT10M")):
        _tag(settings, name, value)
    actions = _tag(root, "Actions", attributes={"Context": "Author"})
    exec_action = _tag(actions, "Exec")
    _tag(exec_action, "Command", pythonw)
    _tag(exec_action, "Arguments", "-m goldpilot_app once")
    _tag(exec_action, "WorkingDirectory", working_directory)
    return '<?xml version="1.0" encoding="UTF-16"?>\n' + tostring(root, encoding="unicode")


def _run(arguments, runner, allow_failure=False):
    try:
        result = runner(arguments, capture_output=True, check=False)
    except (OSError, UnicodeError) as error:
        raise RuntimeError("No se pudo ejecutar schtasks.exe.") from error
    if result.returncode and not allow_failure:
        message = result.stderr or result.stdout or ""
        if isinstance(message, bytes):
            message = message.decode(errors="replace")
        raise RuntimeError("Error de schtasks.exe" + (f": {message.strip()}" if message.strip() else "."))
    return result


def run(action, runner=subprocess.run, platform=None, executable=None, environ=None, temp_factory=None):
    if (platform or sys.platform) != "win32":
        raise RuntimeError("La gestión de tareas programadas solo está disponible en Windows.")
    if action == "instalar":
        executable = Path(executable or sys.executable)
        pythonw = executable.with_name("pythonw.exe")
        if not pythonw.is_file():
            raise RuntimeError(f"No se encuentra pythonw.exe junto a {executable}.")
        env = os.environ if environ is None else environ
        user = "\\".join(value for value in (env.get("USERDOMAIN"), env.get("USERNAME")) if value)
        xml = task_xml(str(pythonw), str(Path(__file__).resolve().parent.parent), user)
        factory = temp_factory or tempfile.NamedTemporaryFile
        with factory(mode="w", encoding="utf-16", suffix=".xml", delete=False) as output:
            output.write(xml)
            path = output.name
        try:
            _run(["schtasks.exe", "/Create", "/TN", TASK_NAME, "/XML", path, "/F"], runner)
        finally:
            Path(path).unlink(missing_ok=True)
        return "Tarea instalada."
    if action == "quitar":
        _run(["schtasks.exe", "/Delete", "/TN", TASK_NAME, "/F"], runner)
        return "Tarea eliminada."
    if action == "estado":
        result = _run(["schtasks.exe", "/Query", "/TN", TASK_NAME], runner, allow_failure=True)
        return "Tarea instalada." if result.returncode == 0 else "Tarea no instalada."
    raise ValueError("Acción de tarea desconocida.")
