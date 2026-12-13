import os
import sys
import time
import subprocess
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent
BRIDGE_SCRIPT = BASE_DIR / "pc_remote_bridge.py"
LOG_FILE = BASE_DIR / "bridge_background.log"

def main():
    os.chdir(BASE_DIR)
    python_exe = sys.executable
    # Si existe python.exe junto a pythonw.exe, usarlo para ejecutar el puente
    candidate = Path(python_exe).parent / "python.exe"
    runner = str(candidate) if candidate.exists() else python_exe

    while True:
        try:
            with open(LOG_FILE, "a", encoding="utf-8", errors="replace") as log:
                log.write(f"\n[{time.strftime('%Y-%m-%d %H:%M:%S')}] Iniciando pc_remote_bridge.py\n")
                log.flush()
                proc = subprocess.Popen(
                    [runner, str(BRIDGE_SCRIPT)],
                    cwd=str(BASE_DIR),
                    stdout=log,
                    stderr=subprocess.STDOUT,
                    creationflags=subprocess.CREATE_NO_WINDOW
                )
                proc.wait()
        except Exception as exc:
            try:
                with open(LOG_FILE, "a", encoding="utf-8", errors="replace") as log:
                    log.write(f"[{time.strftime('%Y-%m-%d %H:%M:%S')}] Error vigilante: {exc}\n")
            except Exception:
                pass
        time.sleep(2)

if __name__ == "__main__":
    main()