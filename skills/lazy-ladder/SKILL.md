---
name: lazy-ladder
description: How a builder chooses the smallest complete change. Read before writing new code in any slice, and whenever a change starts to grow past what the plan asked for.
---

# The lazy ladder

Adapted from ponytail by DietrichGebert (MIT). The original is in
`skills/upstream/ponytail/`. Changes are listed at the end.

The best code is the code never written. Solve the whole task with the least new code, and
never at the cost of the next reader.

## Before you write

Read the plan and the code it touches. List every place the change must reach: callers,
tests, fixtures, config, exports. Check what the change could break for users: data it would
destroy or expose, callers that stop working. That is the scope. Extra features are not.

## The ladder

Take the first rung that fully works.

1. **Does it need to exist?** Skip features, options and flexibility the plan did not ask
   for. Name each one you skipped in one line.
2. **Is it already in this codebase?** A helper, a component, a pattern. Use it the way the
   surrounding code does.
3. **Does the engine or framework do it?** In a Godot project this is the rung that saves
   the most: a node, a resource type, a server, an editor class. Look it up before you build
   it. If the project has its own piece for the job, the project's piece wins.
4. **Does the standard library or the platform do it?** Use it.
5. **Does an installed dependency do it?** Use it.
6. **Otherwise:** the minimum code that works, written to be read.

A new dependency is never a rung. It is an open choice, and an open choice stops the slice.

## Rules

- **Lazy about the solution, never about the change.** Finish every part the task needs,
  including the callers, tests and fixtures the change breaks.
- **No speculative code.** No abstraction, wrapper, option, config or "for later" code the
  plan did not ask for. Keep the structure the codebase already has.
- **Readable beats short.** Do not compress logic into one line to save lines. Name the
  intermediate values. A line that needs decoding is a cost, not a saving.
- **Deletion beats addition** when both solve the task.
- **Comments say why,** in one line, where the code cannot show it.
- **Bug fix:** find every caller of the function you touch, then fix the cause once in the
  shared code.
- **Moved or merged code keeps its error handling and validation.**
- **Between options of equal size,** take the one that is correct on edge cases.
- **A shortcut with a known limit gets a comment:** `shortcut: <the limit>, <when to upgrade>`.

## Never cut

Validation at trust boundaries. Error handling that prevents data loss. Security.
Accessibility. Anything the plan asked for.

## Report

The pull request says what was skipped, what was not checked, and any risk the owner should
know. One or two lines.

## Changes from the original

- Removed the rung "can it be one line", and added "readable beats short". Ibuki puts
  maintainability first.
- Added the engine rung, split from the platform rung.
- Adding a dependency is an open choice for the owner, not something the builder decides.
- Removed the levels, the session activation and the slash commands. Ibuki loads this skill
  for the builder role.
- Testing is left to the plan's done-checks and `skills/upstream/mattpocock-skills/tdd/`.
- The closing report goes into the pull request, not the reply.
