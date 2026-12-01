---
name: godot-debug-profiler
description: "Debug and profile Godot 4 games: GDScript parse and runtime errors, black or blank screens, shader compile and renderer-specific bugs, import and resource-loading failures, null/freed-instance and signal bugs, physics and input problems, animation/retargeting bugs, export-only failures, mobile and Web issues, plus performance profiling of draw calls, primitives, physics, scripts, memory, shader/VFX/post cost, and export size. Use when diagnosing defects or optimizing frame times; not for greenfield feature authoring."
---

# Godot Debug Profiler

Find root causes and optimize measured bottlenecks without breaking playability.

Resolve `<this-skill-dir>` from the actual loaded skill file; resolve sibling skills beside it before runner-discovered alternatives.

Follow the changed behavior's scope. Reuse the lead's existing reproduction and evidence; verify the affected path after a fix. A passing focused check only needs broader testing when shared behavior changed or an unresolved risk warrants it. Return measurements and defects to the lead for the consolidated verification pass.

## Reference

`references/debug-playbook.md` — symptom matrix, ordered triage for black/blank screens, errors, import and loading, loop/physics/animation, input and mobile, export-only and Web issues, the profiling sequence, and the `Diagnostics` snapshot shape. Read it when debugging or profiling anything non-obvious.

## Debug

Reproduce first, with the same command the user had (`godot --path <project>`, the exported binary, or the web URL) and read the Output/Debugger panel or stderr: every `SCRIPT ERROR`, `ERROR:`, and `WARNING:` line. Find the node or script that owns the failure (scene tree, autoload, signal wiring, input map, physics layers, resource path, shader, export preset), fix the root cause there, and retest the exact broken path. Useful tools: `python3 <godot-qa-release-skill-dir>/scripts/check_project.py <project>` (import, parse, smoke), `godot --path . --verbose`, the editor's Remote scene tree and Debugger (Errors, Profiler, Monitors, Video RAM, Misc), `print_tree_pretty()`, and `--debug-collisions`, `--debug-navigation`, `--debug-paths` run flags. The playbook's triage order covers the common causes, such as a missing input action, a node accessed before `_ready`, an `await` on a freed node, shared-resource mutation, and a renderer-specific shader.

## Profile

Profile the exported release build, or at least a rendering run (never `--headless`), when user-facing performance matters. Baseline one fixed scenario, classify the bottleneck (script CPU, physics, draw calls, fragment/overdraw, vertex/triangles, memory, or load time), change one thing, and re-measure the same scenario, confirming visuals and playability held. The playbook lists the monitors to baseline and the optimizations in order of payoff.

## Report

Lead with the root cause or the measured bottleneck. Then files changed, baseline and post metrics, commands, screenshots, the broken path retested, and residual risks.
