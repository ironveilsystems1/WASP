#!/usr/bin/env python3
"""check-diagrams.py: the diagrams and the words beside them are what tools/diagrams.py draws (10.59)."""
import pathlib, subprocess, sys
sys.exit(subprocess.run([sys.executable, str(pathlib.Path(__file__).resolve().parent.parent / "tools/diagrams.py"), "--check"]).returncode)
