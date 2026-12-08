# Schematic Quality Gates

Use this reference when judging whether a schematic is moving toward professional reference-design quality.

## Definition

A good schematic is not merely connected. It expresses system architecture, electrical connections, key constraints, design basis, bring-up access, and production handoff information in a layered way.

## Page Structure

Recommended minimum page split:

- `SYSTEM_ARCHITECTURE`: system boundary, external objects, power flow, signal flow, interface contract, timing/layout constraints.
- `DETAIL`: real components, real nets, BOM-bearing parts, package links, layout constraints, debug access.
- Additional pages only when complexity justifies it: Power, MCU, Analog Input, Connector, Protection, Debug.

## Architecture Page Rules

Architecture pages should read like a TI reference-design cover/block page:

- Left: external sensors or field inputs.
- Middle: board boundary and board-owned function blocks.
- Right: external host or downstream system.
- Top: power tree.
- Middle: main signal chain.
- Bottom: review notes or contracts.

Do not put component values, footprints, API notes, backup notes, or long prose in the architecture page.

Architecture boundaries must match the real assembly and detail pages. If P2 shows NTC parts as Board1 BOM-bearing
components, the P1 Board1 boundary must include the NTC channel block. Only place a block outside the board boundary
when it is genuinely external, such as the RK3576 host/mating board.

For the RK3576 temperature-acquisition module, P1 should use exactly these conceptual boundaries:

- `BOARD1 TEMP_ACQ MODULE`: power entry, 3V3 rail, analog quiet rail, RC ADC front-end, STM32 sampler, FPC interface.
- `NTC SENSOR CHANNELS`: inside Board1 only if the sensors are assembled on Board1; otherwise outside the board boundary with neutral wording.
- `RK3576 HOST / MATING BOARD`: outside Board1; interface contract only, no internal host circuitry.
- The host block must state ownership and direction, not just existence. Use short lines such as `host board read-only`, `sources +5V_IN`, and `RX<=MCU_TXD; TX=>MCU_RXD`.

P1 power flow should be a top-band left-to-right path:

`FPC1 Pin1 +5V_IN -> LDO2 -> +3V3_MCU -> L2/C16 -> +AV3_MCU -> NTC bias + MCU VDDA`

P1 signal flow should be a middle-band left-to-right path:

`NTC_CH[1..5] sensing nodes -> RC front-end -> NTC_CH[1..5]_ADC -> STM32 ADC mux -> UART -> FPC1 -> RK3576`

SWD, clock, reset, boot, and bring-up are side blocks, not the main business signal flow.

## Detail Page Rules

Detail pages own true electrical connectivity.

- A detail-page review must cover every module on the sheet: sensor/front-end, MCU/ADC, regulator/power tree,
  connector, debug/SWD, clock/reset/BOOT, notes/constraints, and title block. Do not optimize only the MCU block and
  leave the other circuits outside the same layout standard.
- Place repeated channels with identical geometry.
- Place MCU/ADC so inputs, UART, SWD, reset, clock, and power pins are easy to audit.
- Keep power and analog rail filters local and clearly named.
- Keep connector pin contracts readable.
- Keep reset, BOOT, clock, and debug circuits visually isolated from unrelated blocks.
- Use short wires inside a function block and NET labels across blocks.
- Write constraint/review-note areas as short reviewable items, not prose paragraphs. One line should carry one
  checkable fact such as `wait >= 5*tau` or `R_BIAS=10k`.

## Three-Stage Optimization Gate

Never optimize in the wrong order.

1. Block layout: page structure, boundaries, external objects, major blocks, flow direction.
2. Component alignment: devices, titles, values, designators, note text inside each block.
3. Wiring and NET labels: short wires, single labels, no overlaps, DRC/netlist verification.

Failure condition: If line cleanup starts before block layout is approved, stop and return to Stage 1.

Parameter rule:

- Decide the best block positions before aligning devices.
- Keep 30-50 schematic units between major section frames on A4 detail pages unless the local grid demands more.
- Repeated channels should share one channel height and one label column; do not tune channels one by one.
- Do not use long cross-page-looking wires to express architecture. Use short local wires plus labels or a block-level note.
- Allocate sub-block space before local alignment. For an MCU power/clock/reset area, clock/reset/BOOT should occupy
  the left local lane, MCU VDD decoupling should sit near the MCU VDD pin-entry lane, and analog-rail filtering should
  occupy the upper/right lane. If the decoupling group crowds reset/clock while there is open space toward the MCU
  power pins, move the whole decoupling group toward the power-pin entry before fixing labels or wires.
- Use a simple whitespace score before wiring: identify the target pin-entry x/y, the nearest unrelated block boundary,
  and the free lane width. A local decoupling group should normally be closer to the IC power pins than to unrelated
  reset/clock labels. Do not leave a large empty lane on the IC side while reset or clock labels are crowded.
- Use a minimum-module-volume gate before any local cleanup. For each functional block, define the smallest rectangle
  that can contain the devices, required labels, values, and one short note without overlap. Start from this minimum
  rectangle, then add only the clearance required for review readability.
- Reject layouts where a local circuit uses a wide internal empty lane while another sub-block in the same section is
  crowded. First compress the sparse sub-block toward its related pins, then re-balance section spacing.
- For small support circuits such as reset RC, BOOT strap, resonator, LDO output decoupling, and two-cap MCU decoupling,
  the block should usually read as a compact cell. Long rails through the cell are a failure unless they express the
  main power flow.
- Target local support-cell dimensions on A4 detail pages: keep height close to the connected pin stack, keep wire
  stubs under 30-50 schematic units when a netflag/NET label already names the net, and keep unused internal width
  below roughly one component pitch plus label clearance.
- Keep section titles short. If a title starts listing subtopics, shorten it to the block purpose and move details
  into a local note. Example: use `MCU POWER / CLOCK / RESET`, then put `BOOT0=GND` in the nearby note.
- Do not put standalone direction glyphs such as `>` inside architecture blocks when flow arrows already show
  direction. They read like temporary markup and reduce reference-design polish.

## Net Label Readability

- One NET label per wire segment.
- Long labels need enough horizontal lead length.
- Labels must not overlap IC body, pin number, pin name, value, or section border.
- Same logical signal names must match between architecture and detail pages.
- Architecture-page flow labels may use shorter functional names, such as `NTC ADC x5`, when the exact net name would
  collide with a block border. Keep exact net names on the detail page and inside block notes.
- Connector pin contracts should be local to the connector but must be short-line text. Do not write a single long sentence that crosses the section border or adjacent block.
- Connector contracts should read like a small review table: `pin net | direction/owner`. Example: `1 +5V_IN | host source`, `2 TXD | local -> host_RX`, `4 RXD | host_TX -> local`.
- When LCEDA text remains center-aligned, place the text anchor by the visual center of the longest line, not by the desired left edge.

Parameter rule:

- For a row of IC pin labels, set wire lead length from the longest visible net name in that row.
- Minimum lead length should be at least `text_width(longest_net_name) + 10 schematic units`.
- If exact text width is unavailable, reserve `6 units * character_count + 10 units` for 6-8 pt Latin net labels.
- Place the label center/anchor so the text does not touch the IC outline, pin number, no-connect cross, or adjacent label.
- A GND/power symbol already names the net; do not add extra same-segment GND/power NET text unless it clarifies a connector contract.
- Local GND symbols for decoupling or filter capacitors must sit on the visual centerline of the connected device
  group. Do not offset the GND symbol and compensate with a horizontal "tail" wire.
- For paired or grouped decoupling capacitors, place the GND symbol directly below the common bottom node. The vertical
  drop may be short, but it must remain centered so the reader sees the return reference immediately.
- Static strap pins such as `BOOT0=GND` should use a horizontal, inline GND symbol on the same row as the IC pin.
  This reads as a configuration strap. A vertical drop is acceptable electrically but is weaker documentation when it
  crowds nearby clock/reset circuitry.
- Never leave multiple same-name NET labels on one short local wire. For X1/HSE-style dense areas, keep exactly one
  `GND` label on the GND segment, and keep `HSE_IN` / `HSE_OUT` labels on their own rows. A rotated label that crosses
  another signal row is a failed readability check even if the exported netlist is correct.

## NTC Temperature Acquisition Example

For a 5-channel NTC temperature module:

- Architecture page: show `5x NTC Sensors -> NTC Divider + RC Filter x5 -> Sampling MCU/ADC -> RK3576 Connector -> RK3576 Host`.
- Power tree: `+5V_IN -> 3V3 regulator -> +3V3_MCU -> analog quiet rail -> local loads`.
- Detail page: left NTC repeated channels, center MCU/ADC, right/top power, connector, SWD, reset, and HSE clock.
- Notes: ADC mux wait `>= 5*tau`, discard first conversion, average settled samples.
- If using 10k bias and 100nF at the ADC node, the midpoint Thevenin resistance is about 5k, so `5*tau` is about 2.5 ms. Treat this as an engineering note to verify against actual NTC resistance range and ADC input requirements.
- Do not call NTC channels `external` unless the sensor placement is confirmed. Neutral wording such as `NTC SENSOR CHANNELS` avoids misleading the reviewer.
- Put the FPC/connector pin map next to the connector, not only in a remote notes block.

## Acceptance

Professional quality means:

- A reviewer can follow the design intent without oral explanation.
- A PCB designer can infer key placement/layout constraints.
- A firmware/bring-up engineer knows reset, clock, boot, ADC, UART, and debug paths.
- DRC/netlist checks agree with the visual schematic.

## Screenshot Self-Check Gate

After every write batch, capture the actual EDA window and inspect it before saving or reporting progress. The gate
fails if any of these are visible:

- net marker text overlaps a component value, designator, pin name, or another net marker
- a power/GND marker appears to belong to the wrong functional block
- a local support cell has a long unused rail or large internal empty lane while neighboring items are crowded
- a frame boundary cuts through a wire, marker, title, or component text
- a module title is duplicated, clipped, or uses inconsistent color/style without intent
- a text label is visually floating even if the electrical audit says it touches a net

If this gate fails, fix the visual issue and capture again. Do not rely on API audit alone.
