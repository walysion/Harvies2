import sys
import time
import subprocess
from pathlib import Path

bridge_file = Path(__file__).parent / "pc_remote_bridge.py"

while True:
    proc = subprocess.Popen([sys.executable, str(bridge_file)])
    proc.wait()
    time.sleep(2.0)