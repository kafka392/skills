# Source

- Upstream: https://github.com/gamedev-skills/awesome-gamedev-agent-skills
- Commit: c6ca6c41c839b68319ffc08430b99ab768debc32 (2026-11-12)
- Fetched: 2026-11-25
- Licence: Apache-2.0, see `LICENSE` and `NOTICE` in this folder
- Taken, unchanged: `skills/godot/` (16 skills, pinned upstream to Godot 4.7.2) and
  `skills/disciplines/` (15 skills)
- Not taken: the router, the other engines, genres, workflows, templates, evals

## Files that are code, not text

Nothing here runs unless a session chooses to run it.

- `godot/*/assets/*.gd` (5 files): small check and test scripts for a Godot project.
- `godot/godot-nodes-scenes/scripts/check_godot_project.py`: a project checker. Standard library only.
- `disciplines/create-game-assets/scripts/*.py` (2 files): image reports. They need Pillow
  (`requirements.txt`). Installing a package is a dependency decision for the owner.

`godot-csharp` is included for completeness. Ibuki's Godot projects use GDScript.
