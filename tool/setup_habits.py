"""Use the backend's single schema definition for Gym and shared Habits."""

import runpy

from pathlib import Path

script = Path(__file__).resolve().parents[2] / "api_fourteen_november/migrate/setup_gym_habits.py"
if __name__ == "__main__":
    if not script.is_file():
        raise SystemExit("Run migrate/setup_gym_habits.py in the API checkout.")
    runpy.run_path(str(script), run_name="__main__")
