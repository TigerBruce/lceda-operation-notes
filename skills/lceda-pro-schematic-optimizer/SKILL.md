---
name: lceda-pro-schematic-optimizer
description: Optimize professional schematics in LCEDA Pro / EasyEDA Pro, especially when using Run API Gateway or EDA APIs. Use for schematic readability, TI-style architecture pages, block-first layout, functional partitioning, component alignment, net-label cleanup, DRC/netlist verification, and safe API-assisted edits. Trigger for 嘉立创EDA专业版, 立创EDA, EasyEDA Pro, 原理图优化, 架构图, 功能分区, 网络标签重叠, API Gateway, or schematic review tasks.
---

# LCEDA Pro Schematic Optimizer

Use this skill to turn a schematic from "electrically connected" into a readable engineering document. The core rule is:

1. Place functional blocks first.
2. Align components inside each block second.
3. Route wires and place NET labels last.

Do not skip stages. If the block layout is wrong, local wire cleanup only makes a bad schematic look superficially tidy.

## Safety Boundary

- Confirm project, board, page, and user permission before any write.
- Operate only on pages and boards explicitly allowed by the user.
- Treat reference boards/pages as read-only unless the user explicitly grants write access.
- Never modify footprints, package bindings, supplier parts, or library associations. Report footprint problems only.
- Do not delete user pages or reference pages.
- Back up or export before broad changes when the workflow allows it.
- Wait 500-1000 ms between LCEDA API operations.
- If an API call returns HTTP 500 or disconnects, stop writes, let Run API Gateway auto-reconnect first, poll `/health`, then read back state before continuing.
- Do not ask the user to click Reconnect until the gateway's auto-reconnect window has failed.
- Do not stay silent while blocked. If an operation fails, times out, or needs a new method, switch to diagnosis and report the next concrete action.

## Required Workflow

### Stage 0: Read and Freeze Scope

Before changing anything:

- Read current project/document/page info.
- Identify schematic page names and board names.
- Identify what is architecture-only and what is electrical detail.
- Capture a baseline screenshot that actually contains the EDA window. On multi-monitor desktops, use the virtual
  screen or the EDA window rectangle; primary-screen screenshots can miss an off-screen/left-monitor EDA window.
- Run a baseline DRC/netlist check when working on electrical pages.

If the user reports an already-manufactured/reference board, mark it read-only.

### Stage 1: Block Layout

Only arrange page structure and functional blocks. Do not fix local wires yet.

Before editing a detail page, make a full module inventory for the whole sheet. Include every functional circuit, not
only the circuit currently being discussed. A Stage 1 pass is incomplete until each module is classified as
`accepted`, `needs compression`, `needs relocation`, or `blocked by unsafe API move`.

For architecture pages:

- Put external sensors/power/host outside the board boundary.
- Put board-owned blocks inside a clear board boundary.
- Use top band for power flow.
- Use middle band for main signal flow.
- Use bottom band for timing, layout intent, and connector contract.
- Avoid component values, footprints, API notes, and long prose on architecture pages.

For electrical detail pages:

- Decide the best location for major blocks before moving individual parts.
- Give each block a minimum readable bounding box before alignment. Keep the block no larger than needed for
  readability; do not let one local circuit sprawl just because empty sheet space exists.
- Keep analog input, MCU/ADC, power, connector, clock/reset, and debug sections visually separated.
- Explicitly include support modules such as regulator, connector, SWD/debug, notes/constraints, analog front-end,
  and unused-pin handling. Do not report the page as improved when only the MCU block was processed.
- Do not move a real electrical block unless the API or manual operation can move components, wires, labels, and notes together safely.

Checkpoint: save/capture screenshot and review block boundaries before moving to Stage 2.
If the screenshot shows a large internal empty lane in a block, return to block layout and compress the module before
touching labels or wires.

### Stage 2: Component and Text Alignment

Only align items inside approved blocks.

- Align repeated channels to a consistent grid.
- Compress each functional block to its minimum readable footprint before final wire cleanup: enough room for labels,
  values, pin names, and review notes, but no large unused lane inside the block.
- Keep designator, value, pin name, and net label readable.
- Put section titles at the top-left of each block.
- Keep section titles short enough to fit inside the frame; put secondary constraints in a local note.
- Keep labels at least one longest-net-name width away from IC bodies and pin names.
- Keep notes short and local to their block when possible.
- Do not change footprints or packages while aligning components.

Checkpoint: capture screenshot and inspect for overlaps before Stage 3.
This checkpoint is mandatory. After every schematic write batch, capture the EDA window, inspect the screenshot, and
record the result. Do not save or report completion while the screenshot still shows overlapping text, visually
floating net markers, oversized module frames, or labels in the wrong functional block.

### Stage 3: Wiring and Net Labels

Only now edit wires and NET labels.

- Before saving or declaring a page clean, run a network-marker audit equivalent to
  `scripts/Invoke-LcedaNetworkMarkerAudit.ps1`.
- Before repairing dangling network labels, scan all network-marker object classes: root `_NETLABEL_` attributes,
  wire-attached `key:"NET"` attributes, and netflag `COMPONENT` objects with child `Name` / `Global Net Name`.
- Prefer short local wires plus one NET label for cross-block links.
- On the same wire segment, keep only one NET label.
- Do not place a wire bend or endpoint on an adjacent GND/power wire endpoint.
- After any wire edit, verify affected pins with exported netlist, not just screenshot.
- Run DRC/netlist after edits.
- Treat electrical dangling and visual ownership as separate gates. A net marker can be electrically connected but
  still fail readability if it sits in the wrong module and visually implies ownership by a neighboring circuit.

For dense clock/reset/BOOT areas, use extra caution. HSE_IN/HSE_OUT/GND near a 3-pin resonator must stay separate in the netlist.

## LCEDA API Discipline

Use official/verified APIs first:

- `DMT_EditorControl.openDocument(...)`
- `DMT_EditorControl.activateDocument(...)`
- `DMT_EditorControl.zoomToSelectedPrimitives(tabId)`
- `DMT_EditorControl.zoomToRegion(left,right,top,bottom,tabId)`
- `DMT_EditorControl.zoomTo(x,y,scaleRatio,tabId)`
- `DMT_SelectControl.getCurrentDocumentInfo()`
- `DMT_Schematic.getCurrentSchematicPageInfo()`
- `SCH_SelectControl.clearSelected()`
- `SCH_SelectControl.doSelectPrimitives(ids)`
- `SCH_SelectControl.getAllSelectedPrimitives_PrimitiveId()`
- `SCH_PrimitiveText.get()/modify()`
- `SCH_PrimitiveRectangle.get()/modify()`
- `SCH_PrimitiveAttribute.get()/modify()`
- `SCH_PrimitiveWire.get()/modify()/create()`
- `SCH_Drc.check(...)`
- `SCH_ManufactureData.getNetlistFile(...)`

Do not rely on screenshots alone for electrical correctness.

For block review and screenshots, do not drive LCEDA with Win32 mouse/keyboard calls. Use:

1. collect the block primitive ids,
2. `SCH_SelectControl.clearSelected()`,
3. `SCH_SelectControl.doSelectPrimitives(ids)`,
4. `DMT_EditorControl.zoomToSelectedPrimitives(tabId)`,
5. then capture the virtual screen or EDA window.

Validate the selection with `getAllSelectedPrimitives_PrimitiveId()`, not `getSelectedPrimitives_PrimitiveId()`.
The editor may normalize or expand selected root ids, so exact id echo is not required. Avoid
`zoomToAllPrimitives()` for block screenshots when sheet borders or far-away primitives exist.

Read `references/lceda-api-safety.md` before using APIs that modify the schematic.

Every write must have a bounded command timeout, readback plan, and fallback path. Do not start a fragile API experiment on a live schematic without first checking the official API signature and deciding how to undo or verify it.

## Quality Gate

A passable schematic can generate a PCB. A good schematic communicates how the system works. A professional schematic supports review, PCB layout, bring-up, debug, BOM handoff, and reuse.

Before finishing, report:

- What changed by stage.
- Which pages/boards were touched.
- Which modules were reviewed and which modules remain unprocessed.
- The latest screenshot path and the visual self-check result.
- Whether any footprint/package issue was only reported, not changed.
- DRC/netlist result.
- Screenshot locations.
- Remaining gaps compared with the reference style.

## References

- For schematic standards and page organization, read `references/schematic-quality-gates.md`.
- For LCEDA API safety and failure handling, read `references/lceda-api-safety.md`.
- For realistic self-check scenarios, read `references/self-check-scenarios.md`.
