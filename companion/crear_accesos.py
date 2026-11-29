"""Crea (o quita con --quitar) los accesos directos de GoldPilot en el escritorio."""

import argparse
import subprocess
import sys
from pathlib import Path

SHORTCUTS = (("Iniciar GoldPilot", "iniciar"), ("Parar GoldPilot", "parar"),
             ("Estado de GoldPilot", "estado"), ("Panel de GoldPilot", "panel"))
# El panel se queda abierto hasta cerrar la consola, así que no lleva el aviso en una ventana.
NO_AVISO = ("panel",)


def desktop_path():
    import ctypes

    # Se pregunta a Windows porque el escritorio puede estar redirigido.
    path = ctypes.create_unicode_buffer(32768)
    if ctypes.windll.shell32.SHGetFolderPathW(None, 16, None, 0, path):
        raise OSError("No se pudo localizar el escritorio de Windows.")
    return Path(path.value)


def _quote(value):
    return "'" + str(value).replace("'", "''") + "'"


def shortcut_script(link, target, arguments, folder):
    return ("$ErrorActionPreference='Stop';"
            f"$s=(New-Object -ComObject WScript.Shell).CreateShortcut({_quote(link)});"
            f"$s.TargetPath={_quote(target)};$s.Arguments={_quote(arguments)};"
            f"$s.WorkingDirectory={_quote(folder)};$s.Save()")


def main(argv=None, desktop=None, runner=subprocess.run, executable=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--quitar", action="store_true")
    args = parser.parse_args(argv)
    desktop = Path(desktop) if desktop is not None else desktop_path()
    if args.quitar:
        for name, _ in SHORTCUTS:
            link = desktop / f"{name}.lnk"
            link.unlink(missing_ok=True)
            print(f"Borrado {link}")
        return 0
    pythonw = Path(executable or sys.executable).with_name("pythonw.exe")
    if not pythonw.is_file():
        raise RuntimeError(f"No se encuentra pythonw.exe junto a {executable or sys.executable}.")
    folder = Path(__file__).resolve().parent
    for name, command in SHORTCUTS:
        link = desktop / f"{name}.lnk"
        arguments = f"-m goldpilot_app {command}" + ("" if command in NO_AVISO else " --aviso")
        script = shortcut_script(link, pythonw, arguments, folder)
        runner(["powershell.exe", "-NoProfile", "-NonInteractive", "-Command", script],
               check=True, capture_output=True)
        print(f"Creado {link}")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        print(error, file=sys.stderr)
        sys.exit(1)
