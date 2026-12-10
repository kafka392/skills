# Source

- Upstream: https://github.com/pbakaus/impeccable
- Commit: 9e460a87ef338ee9d12c7beed8fedc597a5af5f7 (2026-11-24)
- Fetched: 2026-11-25
- Licence: Apache-2.0, see `LICENSE` and `NOTICE.md` in this folder
- Taken, unchanged, five reference files from `skill/reference/`: critique-rubric, shape,
  harden, clarify, onboard
- Not taken: the command line tool, the detector, the browser extension, live mode, the hooks,
  the other reference files. The detector reads HTML and CSS, which Ibuki's Godot tools do not have.

## Dead pointers in these files

They were cut out of a larger system, so a few lines point at things that are not here:

- `{{command_prefix}}impeccable polish`: ignore the hand-off line.
- `critique.md`, `new-work.md`: not included. Ibuki's critique procedure is
  `skills/library/tool-ux/reference/CRITIQUE.md`.
- `PRODUCT.md`, `impeccable init`: Ibuki's equivalent is the repo's `ARCHITECTURE.md`.
