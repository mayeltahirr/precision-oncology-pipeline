# lets tests import stuff from src/ without turning this into an installable
# package -- didn't feel like setting up a pyproject.toml just for that
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "src"))
