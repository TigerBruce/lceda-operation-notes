# LCEDA API Safety

Use this reference before touching a live LCEDA Pro schematic through Run API Gateway.

## Connection and Scope

Use one API request at a time for initial verification:

```js
return await eda.dmt_SelectControl.getCurrentDocumentInfo()
return await eda.dmt_Schematic.getCurrentSchematicPageInfo()
```

Before writes, confirm:

- current document UUID
- page name
- board name
- whether the page is architecture-only or electrical detail
- user's write permission for that board/page

## Timing

- Wait 500-1000 ms between API operations.
- Every LCEDA `/execute` command must use a local watchdog timeout of 5 minutes or less. If the command does not
  finish inside that window, stop and read back after reconnect instead of stacking another request.
- Do not silently stall. If a command, patch, screenshot, or validation step blocks the workflow, switch to diagnosis:
  describe the failure, check connection/readback, and choose the next bounded action.
- Before any fragile write, define the readback object and fallback path. If no readback or fallback exists, do not write.
- Check the official API signature before first use or after any unexpected behavior. Runtime prototype discovery is
  useful for clues, but it is not enough to write a production schematic.
- Do not parallelize `activateDocument`, `zoomTo`, screenshot, or any view-state operation.
- Do not parallelize `/health` and `/execute`; keep all Run API Gateway requests serialized while the EDA window is active.
- If a modal appears or screenshots fail, stop writes and restore a known state.
- Do not use fixed old screen coordinates for `API Gateway -> Reconnect`; first locate the menu from a screenshot or ask the user to reconnect.
- For screenshots, first find the EDA window rectangle. If the window has negative coordinates on a multi-monitor
  desktop, capture the full virtual screen or crop by the EDA window rectangle. Capturing only the primary screen can
  return a desktop image and falsely appear as if EDA is not visible.
- A batch text-edit request can return HTTP 500 after the visible edits have already applied. Do not rerun the same batch. Read back one target at a time, then save with a separate guarded `SCH_Document.save()` call.
- Prefer single-object text writes for live schematic cleanup. A single-object text write can still return HTTP 500
  after the edit succeeds, so read back the exact primitive before retrying. Batch text writes are acceptable only
  for very small, non-critical sets and still need readback because Gateway may disconnect after partial success.

## Run API Gateway Auto-Reconnect

Official extension behavior verified from the installed Run API Gateway extension and public extension description:

- The extension scans Bridge ports `49620-49629`.
- If the Bridge is not found, it retries every `3000 ms`, up to `5` retries.
- The heartbeat interval is `15000 ms`; heartbeat timeout is `5000 ms`.
- Heartbeat timeout triggers `scanAndConnect()` again.

Required failure flow after HTTP 500, `EDA window disconnected`, or `/health` with `edaConnected:false`:

1. Stop all writes immediately.
2. Do not replay the failed `/execute` request; it may have partially applied.
3. Poll `/health` every 3 seconds for 25-30 seconds.
4. If `edaConnected:true` returns, continue with readback only: current document, source length or target primitive, then netlist if electrical.
5. Ask the user to click `API Gateway -> Reconnect` only after the auto-reconnect window fails.

Do not run `/health` in parallel with `/execute`. Do not start a second `/execute` while a reconnect or pending request may still be active.

If auto-reconnect succeeds after a failed write, first classify the failed operation as one of:

- no effect: readback proves the target is unchanged
- partial success: some targets changed
- full success with transport failure: all targets changed, but the HTTP call failed

Only the no-effect case may be retried directly. Partial/full success requires a fresh plan from the readback state.

## Modify Signatures

For LCEDA Pro V3.2.x, schematic primitive modify APIs are two-argument calls:

```js
await eda.sch_PrimitiveText.modify(primitiveId, patchObject)
await eda.sch_PrimitiveWire.modify(primitiveId, patchObject)
```

Do not use `modify({ primitiveId, ...patch })`.

Safe pattern:

1. `get(primitiveId)`.
2. `modify(primitiveId, patchObject)`.
3. wait.
4. `get(primitiveId)` or `getAll()` readback.
5. screenshot if visual.
6. netlist if electrical.

Page metadata APIs:

- `DMT_Schematic.modifySchematicPageName(schematicPageUuid, schematicPageName)` can rename a page and update title block `@Page Name`.
- `DMT_Schematic.modifySchematicPageTitleBlock(undefined, {'@Update Date': { value:'YYYY-MM-DD', showValue:true }})` can update one title block field.
- These metadata APIs may return HTTP 500 even when the change succeeds. Always read back `getCurrentSchematicPageInfo()` or `getCurrentSchematicAllSchematicPagesInfo()` before retrying.

Rectangle-specific rule verified on LCEDA Pro V3.2.x:

- `SCH_PrimitiveRectangle.get()` can read visible objects with negative `topLeftY`.
- `SCH_PrimitiveRectangle.modify()` should receive the visual positive Y value. Example: to make readback `topLeftY=-575`, write `topLeftY:575`.
- Passing the negative readback Y back into `modify()` can move frames off the visible sheet.
- Style-only rectangle edits can also flip the Y sign. When changing rectangle color/line style, include full geometry and write visual positive Y.
- `lineType` changes are not reliable in every call. A verified P2 batch changed frame color but left `lineType=1` and returned HTTP 500. Do not repeatedly force frame line style; read back first and treat style cleanup as lower priority than electrical correctness.
- Before a broad rectangle relayout, test one rectangle, read it back, and screenshot.
- Rectangle batch writes can return HTTP 500 after partial or complete success. Use single-object writes when possible and always read back before retrying.

Text-specific rule:

- Check `ESCH_PrimitiveTextAlignMode` before changing text anchors.
- Official text enum: `0=LEFT_TOP`, `1=CENTER_TOP`, `2=RIGHT_TOP`, `3=LEFT_MIDDLE`, `4=CENTER_MIDDLE`, `5=RIGHT_MIDDLE`, `6=LEFT_BOTTOM`, `7=CENTER_BOTTOM`, `8=RIGHT_BOTTOM`.
- Existing multi-line text may ignore or remap the requested `alignMode`. Always read back.
- For multi-line labels, control line length first. If the text stays center-aligned, move the `x` coordinate to the visual center of the longest line instead of relying on left alignment.
- Connector pin contracts should use short lines, for example `1 +5V_IN`, `2 TXD -> RK RX`, `3 GND`, `4 RXD <- RK TX`, `5/6 GND / shield`.
- For FPC/connector pin maps, use compact table-like lines such as `1 +5V_IN | RK source`; this is more reviewable than prose such as `pin 1 comes from RK3576`.

NET label attribute rule:

- Mandatory network-marker scan: before and after any dangling NET/NETLABEL repair, scan all known network-marker
  object classes, not just the visible symptom:
  1. root `_NETLABEL_` `ATTR` records
  2. wire-attached `key:"NET"` `ATTR` records
  3. netflag `COMPONENT` records with child `Name` / `Global Net Name` attributes
  4. any source object whose type/key/value contains `NETLABEL`, `NET`, `PORT`, `FLAG`, or `Global Net Name`
- The repair is not complete until every class above has been scanned and the result is recorded.
- Any root `_NETLABEL_` with `parentId:"$$root"` is a dangling visual net label candidate, not a wire-attached
  `key:"NET"` attribute. This includes hidden white labels with tiny font size; do not filter only for visible text.
  Confirm by source scan and screenshot/readback before repair.
- Empty `key:"NET"` attributes attached to wire groups are not automatically errors. Many line/wire records can carry
  empty net attributes internally. Do not delete them by value alone.
- `SCH_PrimitiveAttribute.get()/modify()` may fail on source-discovered NET-label ATTR ids with HTTP 500.
- `SCH_PrimitiveAttribute.modify()` on an existing net label can move only the displayed attribute text. It is not
  proof that the label still names the wire in the netlist.
- On LCEDA Pro V3.2.121, moving HSE `NET` attributes incorrectly caused the editor to rebuild visible labels as
  root `_NETLABEL_` attributes. The visible text remained, but the real nets became anonymous names such as `$3N742`.
  Therefore, a NET-label edit passes only if the exported netlist shows the intended name on the affected pins.
- `SCH_PrimitiveWire.modify(wireId, { net })` is documented but was not reliable as an in-place repair for an
  existing HSE wire in the verified incident: it returned HTTP 500, and readback still showed an empty `wire.net`.
  Treat it as unverified for production repairs until a scratch-page test proves the full flow.
- The runtime prototype exposes `SCH_PrimitiveAttribute.createNetLabel(t,i,n)`, but the local official markdown did
  not document its signature. Do not use it on a real project until it has passed a scratch-page validation with
  screenshot and netlist checks.
- `valueVisible:false` on NET-label ATTR can be normalized back to `true`.
- If primitive APIs fail and the overlap must be corrected, use `SYS_FileManager.getDocumentSource()` / `setDocumentSource()` only as a narrow whitelist patch: exact ATTR ids, guarded page/board, verify `key` and `value`, edit only visual fields, then read back source and run netlist.

Component/netflag movement rule:

- `SCH_PrimitiveComponent.modify(...)` only works for normal components. A verified zero-displacement write on a netflag failed with `仅当器件类型为元件时允许使用该函数进行修改`.
- `SCH_PrimitiveComponent.createNetFlag(type, netName, x, y, rotation, mirror)` can create power/GND netflags.
  When relocating a netflag and direct modify is unavailable, create the replacement first, read it back, then delete
  the old netflag by exact primitive id. This avoids deleting the only visible power/GND marker if the Gateway returns
  HTTP 500 mid-operation.
- Do not move P2 electrical blocks by modifying components alone; netflags and wires will be left behind.
- Official `SCH_SelectControl` can select primitives but does not document a group-move method.
- For electrical block relocation, use only a verified group-move path and run netlist after the move.
- Dangling netflag check is separate from dangling NET-label check. A power/GND netflag is a `COMPONENT` with child
  `Name` / `Global Net Name` attributes; it can float even when `root _NETLABEL_ count = 0`.
- For netflag components, verify that a wire line endpoint or segment passes through the component connection point.
  In the verified V3.2.121 source, the component `x/y` coordinate was the connection point for `+3V3_MCU`,
  `+A3V3_MCU`, and `GND` netflags.
- A netflag can also be valid when its connection point coincides with a component pin. A dangling-netflag scanner must
  check both wire segment contact and pin contact, with a small coordinate tolerance. Do not delete a connector shield
  or strap netflag just because no separate wire segment touches it.
- Exclude the marker's own pin from pin-contact evidence. Otherwise every netflag appears connected to itself and true
  dangling markers can be missed.
- A zero-length wire at the same coordinate is not enough evidence by itself. Classify it as suspicious unless there is
  also a real wire segment or a foreign component pin at the same point.
- After electrical dangling passes, run a visual ownership check: a netflag must sit in the module that owns or consumes
  the rail/signal. A connected power marker placed in a neighboring clock/reset block is still a schematic readability
  failure.
- If a netflag has no connected wire, repair by deleting the exact `COMPONENT` and all child `ATTR` records only after
  a restore source file and source guards are in place.
- For a local GND/power netflag under decoupling capacitors, keep the netflag centered on the capacitor group's common
  node. If a source whitelist patch is used, move the netflag component, its visible attributes, and the attached wire
  endpoint together. Do not leave a horizontal offset tail.

## Source Write Rule

`SYS_FileManager.setDocumentSource(...)` is a last resort. Prefer primitive APIs for existing visible objects. If source write is unavoidable, use a small whitelist patch and read the document source back immediately.

Large-source and large-netlist rule:

- Avoid returning a full `getDocumentSource()` payload, a full parsed source tree, or a full `SCH_Netlist.getNetlist()`
  result through Run API Gateway on a live project. These full-object returns can produce HTTP 500 while the EDA window
  remains connected. Prefer official `getAll()`/`get()` calls with filtered, small summaries.
- If `getDocumentSource()` is required for a last-resort patch, do not combine it with broad recursive output. Return
  only counts, exact target ids, or write a restore file outside the EDA call.
- After a large-return HTTP 500, poll `/health` and continue with small readback scripts. Do not infer an electrical
  failure solely from the transport error.

Official signature rule:

- `SYS_FileManager.getDocumentSource()` takes no document/page argument in the public API.
- `SYS_FileManager.setDocumentSource(source)` takes one argument only.
- Never call `setDocumentSource(tabId, source)` or `setDocumentSource(pageId, source)`. That misuse can overwrite the active page with the wrong payload or truncate the source.
- Activate the intended document/page first, verify current page info, then call the one-argument source API.
- Do not combine `setDocumentSource(source)` with a large return payload. Write source in one guarded call, then read back in a separate call.

For source patches, never change net `value`, `parentId`, line geometry, components, packages, or footprints unless that specific electrical edit is separately approved and verified.

When locating a V3 source record, do not end the record at the first `|` after the header. The payload delimiter is
`||`, so use `start = lastIndexOf('{"type":"', headerIndex)`, `payloadStart = indexOf('||', headerIndex)`, and
`end = indexOf('|', payloadStart + 2)`. The earlier shortcut `indexOf('|', headerIndex)` captures only the header and
causes false "not found" or partial-edit behavior.

If a source patch is used to repair a net label, record the affected wire group ids, inserted attribute ids, and
pre/post netlist results. If `setDocumentSource(...)` returns HTTP 500 or disconnects the EDA window, do not repeat
the patch; reconnect and read back the source first because partial insertion may have occurred.

Dangling NET auto-repair flow verified on LCEDA Pro V3.2.121:

1. Create a restore source file before any write.
2. Run the mandatory network-marker scan across root `_NETLABEL_`, wire `NET`, netflag `COMPONENT`, and other
   NET/PORT/FLAG-like source objects.
3. Source-scan for all root `_NETLABEL_` records: `key:"_NETLABEL_"`, `parentId:"$$root"`.
   Hidden white/0.01 labels still count as dangling source artifacts.
4. Treat empty `key:"NET"` records as non-errors unless another check proves they are visible/dangling.
5. Guard document UUID, page name, board name, record type, id, `key`, `value`, and `parentId`.
6. Remove only the exact `ATTR` record for the dangling root `_NETLABEL_`.
7. Call `SYS_FileManager.setDocumentSource(source)` with one argument.
8. Read back source and verify the target id is absent.
9. Run DRC/netlist and the full network-marker scan again; root `_NETLABEL_` count should be `0` without changing expected nets.

Dangling netflag auto-repair flow verified on LCEDA Pro V3.2.121:

1. Create a restore source file before any write.
2. Run the mandatory network-marker scan across root `_NETLABEL_`, wire `NET`, netflag `COMPONENT`, and other
   NET/PORT/FLAG-like source objects.
3. Source-scan netflag `COMPONENT` records by child `Global Net Name` / `Name` attributes, for example `+3V3_MCU`,
   `+A3V3_MCU`, and `GND`.
4. Build a line endpoint/segment index from `LINE` records.
5. A netflag is dangling when no line endpoint or segment touches the netflag component connection point.
6. Guard page/board, component id, `partId`, `x/y`, child count, and child `Name` / `Global Net Name`.
7. Delete only the exact dangling `COMPONENT` record and its child `ATTR` records.
8. Read back source and verify the component id and child `parentId` are absent.
9. Run DRC/netlist and the full network-marker scan again; dangling netflag count should be `0`.

## Wire Safety

Schematic wires merge by shared coordinates. A signal bend point touching a GND/power endpoint can merge nets.

Wire API object-type rule:

- Before modifying a wire, call `SCH_Primitive.getPrimitiveTypeByPrimitiveId(id)`.
- If the primitive type is `netGroup`, do not assume `SCH_PrimitiveWire.modify(id, { line })` will persist the geometry.
  In a verified LCEDA Pro V3.2.x case, `modify` returned a wire-like object but readback stayed unchanged.
- For `netGroup` edits, prefer a tested group relocation workflow or a create-readback-delete sequence on a scratch page
  before using it on a live schematic. Always read back geometry after the edit; a successful return object is not proof.

Example risk:

- A 3-pin resonator has IN/GND/OUT pins close together.
- HSE_IN routed through the GND wire endpoint can become GND in the netlist.

Required mitigation:

- Route signal doglegs away from adjacent GND/power endpoints.
- After any wire edit, export netlist and check the exact affected pins.

Reset pull-up verification rule:

- Do not trust a visible power label near a reset pull-up. Verify the resistor pins by exported netlist.
- For an STM32-style NRST RC pull-up, the required result is typically:
  - reset pin = `NRST`
  - reset capacitor top = `NRST`
  - reset capacitor bottom = `GND`
  - pull-up resistor one side = `NRST`
  - pull-up resistor other side = `+3V3_MCU`
- If the pull-up side exports as an anonymous `$...` net, the visible `+3V3_MCU` marker is not actually naming that
  wire group. Repair the exact wire `NET` attribute or netflag connection, then re-run netlist.
- Prefer a short horizontal net stub for reset pull-up power labels when a vertical stub near crystal pins creates a
  false visual connection to HSE or resonator outlines.
- Do not extend the reset pull-up power stub until it touches the main power rail. That is visually read as a long
  power bus crossing the reset/clock block. Keep the stub local, short, and named by a horizontal `NET` label.
- A reset pull-up power `NET` label must not use `rotation:90`; vertical labels on short stubs are hard to read and
  can look like a wire or boundary.

## DRC and Netlist

Use:

```js
await eda.sch_Drc.check(false, false, false)
const file = await eda.sch_ManufactureData.getNetlistFile('check.json')
const text = await file.text()
const json = JSON.parse(text)
```

Remember:

- `getNetlistFile(...)` returns a Blob/File-like object. Call `await file.text()` before parsing.
- DRC may return only boolean.
- Netlist `components` is an object, not an array.
- `pinInfoMap` is keyed by pin number. In the verified V3.2.121 session, each entry uses fields such as
  `number`, `name`, and `net`; extract nets with `component.pinInfoMap['2'].net`, not a guessed `pin` field.
- Open or NC pins may be omitted from `pinInfoMap`. Treat a missing NC/open pin as acceptable only when the
  expected net is explicitly empty; do not treat it as a failed electrical connection by default.
- In the verified V3.2.121 session, one-argument `getNetlistFile(fileName)` worked; a two-argument form returned an empty object. Re-test before using alternate signatures.
- Keep netlist verification responses compact. A minimal `getNetlistFile(...).text()` call succeeded after a larger
  mixed DRC/netlist/target dump returned HTTP 500. If a large validation call fails, check health, read back the page,
  then retry with a smaller return payload.

## View And Screenshots

- Use API view control before screenshots. Do not use `SetCursorPos`, `mouse_event`, SendKeys, or fixed screen
  coordinates for LCEDA view control unless the user explicitly approves interactive UI automation.
- Verified no-mouse block-review flow on LCEDA Pro V3.2.121 / Run API Gateway, 2026-06-09:

```js
const componentIds = await eda.sch_PrimitiveComponent.getAllPrimitiveId()
const wireIds = await eda.sch_PrimitiveWire.getAllPrimitiveId()
const textIds = await eda.sch_PrimitiveText.getAllPrimitiveId()
const ids = Array.from(new Set([...componentIds, ...wireIds, ...textIds]))

await eda.sch_SelectControl.clearSelected()
await eda.sch_SelectControl.doSelectPrimitives(ids)
await eda.dmt_EditorControl.zoomToSelectedPrimitives(tabId)
```

- `SCH_SelectControl.clearSelected()` returned `true` and `getAllSelectedPrimitives_PrimitiveId()` read back zero
  selected ids after clearing.
- `SCH_SelectControl.doSelectPrimitives(ids)` returned `true` for 53 requested ids on the NTC-only draft page.
- Use `SCH_SelectControl.getAllSelectedPrimitives_PrimitiveId()` for selection readback. It returned 77 normalized
  ids after selecting 53 requested root ids; the editor may expand or normalize selected primitives, so exact root-id
  echo is not required.
- Do not use `SCH_SelectControl.getSelectedPrimitives_PrimitiveId()` as the block-selection validator. It returned
  zero in the same selected state where `getAllSelectedPrimitives_PrimitiveId()` returned 77.
- `DMT_EditorControl.zoomToSelectedPrimitives(tabId)` is the preferred block-review zoom API. Verified NTC bounds:
  `left=-56.66268518518524`, `right=667.1626851851852`, `bottom=175.5`, `top=710.2`.
- `DMT_EditorControl.zoomToRegion(left,right,top,bottom,tabId)` is usable when the region comes from a verified
  bounding box or `zoomToSelectedPrimitives()` result.
- `DMT_EditorControl.zoomTo(x,y,scaleRatio,tabId)` is callable, but not the default for block screenshots because
  returned Y bounds can be unintuitive.
- Avoid `zoomToAllPrimitives()` for review screenshots when off-sheet or far-away objects may exist; it can zoom out too far.
- For A4 schematic review use the sheet bounds directly, for example `zoomToRegion(0,1170,825,0,tabId)`.
- If `getCurrentRenderedAreaImage()` returns HTTP 500 or black images, use an OS window screenshot after fixed-region zoom and record the screenshot path.
- `getCurrentRenderedAreaImage()` can still return HTTP 500 after the display is awake. Treat it as optional, not as the primary screenshot method.

## Forbidden Actions

- Do not modify footprints/packages/library bindings.
- Do not delete reference boards/pages.
- Do not bulk-edit attributes without a narrow target list.
- Do not assume HTTP 500 means nothing happened.
- Do not trust visual overlap checks for electrical correctness.
- Do not run an unbounded operation or wait indefinitely; every command must have an explicit timeout.
- Do not use an undocumented or unverified API shape on a live schematic when a scratch-page test is possible.
