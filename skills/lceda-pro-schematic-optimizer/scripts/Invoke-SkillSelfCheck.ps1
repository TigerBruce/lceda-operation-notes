param(
    [string]$SkillDir = (Split-Path -Parent $PSScriptRoot)
)

$ErrorActionPreference = 'Stop'

function Assert-True {
    param(
        [bool]$Condition,
        [string]$Message
    )
    if (-not $Condition) {
        throw $Message
    }
}

$skillPath = Join-Path $SkillDir 'SKILL.md'
$agentPath = Join-Path $SkillDir 'agents/openai.yaml'
$qualityPath = Join-Path $SkillDir 'references/schematic-quality-gates.md'
$apiPath = Join-Path $SkillDir 'references/lceda-api-safety.md'
$scenarioPath = Join-Path $SkillDir 'references/self-check-scenarios.md'
$auditPath = Join-Path $SkillDir 'scripts/Invoke-LcedaNetworkMarkerAudit.ps1'

Assert-True (Test-Path -LiteralPath $skillPath) 'Missing SKILL.md'
Assert-True (Test-Path -LiteralPath $agentPath) 'Missing agents/openai.yaml'
Assert-True (Test-Path -LiteralPath $qualityPath) 'Missing schematic-quality-gates.md'
Assert-True (Test-Path -LiteralPath $apiPath) 'Missing lceda-api-safety.md'
Assert-True (Test-Path -LiteralPath $scenarioPath) 'Missing self-check-scenarios.md'
Assert-True (Test-Path -LiteralPath $auditPath) 'Missing network marker audit script'

$skill = Get-Content -LiteralPath $skillPath -Raw -Encoding UTF8
$allText = @(
    $skill,
    (Get-Content -LiteralPath $agentPath -Raw -Encoding UTF8),
    (Get-Content -LiteralPath $qualityPath -Raw -Encoding UTF8),
    (Get-Content -LiteralPath $apiPath -Raw -Encoding UTF8),
    (Get-Content -LiteralPath $scenarioPath -Raw -Encoding UTF8),
    (Get-Content -LiteralPath $auditPath -Raw -Encoding UTF8)
) -join "`n"

Assert-True ($skill -match '(?s)^---\s*\nname:\s*lceda-pro-schematic-optimizer\s*\ndescription:\s*.+?\n---') 'Invalid SKILL.md frontmatter'
Assert-True (($skill -split "`n").Count -lt 500) 'SKILL.md is too long'
Assert-True ($skill -match 'Place functional blocks first') 'Missing block-first rule'
Assert-True ($skill -match 'Align components inside each block second') 'Missing component alignment stage'
Assert-True ($skill -match 'Route wires and place NET labels last') 'Missing wiring-last stage'
Assert-True ($skill -match 'Stage 1: Block Layout') 'Missing Stage 1 block layout section'
Assert-True ($skill -match 'full module inventory') 'Missing full module inventory rule'
Assert-True ($skill -match 'Stage 2: Component and Text Alignment') 'Missing Stage 2 alignment section'
Assert-True ($skill -match 'Stage 3: Wiring and Net Labels') 'Missing Stage 3 wiring section'
Assert-True ($skill -match 'Never modify footprints') 'Missing no-footprint-change rule'
Assert-True ($allText -match 'Do not modify footprints/packages/library bindings') 'Missing package/library no-change rule'
Assert-True ($skill -match 'Operate only on pages and boards explicitly allowed') 'Missing board/page scope rule'
Assert-True ($skill -match '500-1000 ms') 'Missing API wait rule'
Assert-True ($skill -match 'HTTP 500') 'Missing HTTP 500 handling'
Assert-True ($allText -match 'Do not silently stall' -and $allText -match 'switch to diagnosis') 'Missing stall-to-diagnosis rule'
Assert-True ($allText -match '5 minutes or less' -and $allText -match 'explicit timeout') 'Missing bounded timeout rule'
Assert-True ($allText -match 'official API signature') 'Missing official API signature check rule'
Assert-True ($allText -match 'readback object' -and $allText -match 'fallback path') 'Missing readback/fallback-before-write rule'
Assert-True (($allText -match 'auto-reconnect') -or ($allText -match 'Auto-Reconnect')) 'Missing Run API Gateway auto-reconnect rule'
Assert-True ($allText -match '49620-49629') 'Missing Run API Gateway port scan range'
Assert-True ($allText -match '3000 ms' -and $allText -match '15000 ms' -and $allText -match '5000 ms') 'Missing Run API Gateway retry/heartbeat timing'
Assert-True ($allText -match 'Poll `/health` every 3 seconds') 'Missing health polling reconnect procedure'
Assert-True ($allText -match 'read back state') 'Missing HTTP 500 readback rule'
Assert-True ($skill -match 'SCH_ManufactureData\.getNetlistFile') 'Missing netlist verification API'
Assert-True ($allText -match 'After any wire edit' -and $allText -match 'export netlist') 'Missing netlist-after-wire-edit behavior'
Assert-True ($allText -match 'setDocumentSource' -and $allText -match 'last resort') 'Missing source-write-last-resort rule'
Assert-True ($allText -match 'setDocumentSource\(source\)' -and $allText -match 'Never call `setDocumentSource\(tabId, source\)`') 'Missing official one-argument setDocumentSource rule'
Assert-True ($allText -match 'getDocumentSource\(\)') 'Missing no-argument getDocumentSource rule'
Assert-True ($allText -match 'Dangling NET auto-repair' -or $allText -match 'Dangling root NET-label auto-repair') 'Missing dangling NET auto-repair flow'
Assert-True ($allText -match 'Mandatory network-marker scan' -and $allText -match 'root `_NETLABEL_`' -and $allText -match 'wire-attached `key:"NET"`' -and $allText -match 'netflag `COMPONENT`') 'Missing mandatory all-network-marker scan rule'
Assert-True ($allText -match 'NETLABEL' -and $allText -match 'PORT' -and $allText -match 'FLAG' -and $allText -match 'Global Net Name') 'Missing broad NET/PORT/FLAG object scan rule'
Assert-True ($allText -match 'parentId:"\$\$root"' -and $allText -match 'key:"_NETLABEL_"') 'Missing root NETLABEL detection rule'
Assert-True ($allText -match 'hidden white labels' -and $allText -match 'do not filter only for visible text') 'Missing hidden root NETLABEL detection rule'
Assert-True ($allText -match 'root `_NETLABEL_` count should be `0`') 'Missing zero root NETLABEL quality gate'
Assert-True ($allText -match 'Empty `key:"NET"` attributes attached to wire groups are not automatically errors') 'Missing empty NET non-error rule'
Assert-True ($allText -match 'Dangling netflag auto-repair') 'Missing dangling netflag auto-repair flow'
Assert-True ($allText -match 'separate from dangling NET-label check' -or $allText -match 'root `_NETLABEL_` 为 0 并不代表没有悬空网络符号') 'Missing separate netlabel/netflag warning'
Assert-True ($allText -match 'wire line endpoint or segment passes through the component connection point') 'Missing netflag connection-point rule'
Assert-True ($allText -match 'dangling netflag count should be `0`') 'Missing zero dangling-netflag quality gate'
Assert-True ($allText -match 'Reset pull-up verification rule' -and $allText -match 'pull-up resistor other side = `\+3V3_MCU`') 'Missing reset pull-up net verification rule'
Assert-True ($allText -match 'anonymous `\$' -or $allText -match 'R24.2=\$3N733') 'Missing anonymous reset pull-up failure example'
Assert-True ($allText -match 'Do not extend the reset pull-up power stub until it touches the main power rail') 'Missing reset pull-up local stub rule'
Assert-True ($allText -match 'vertical labels' -and $allText -match 'horizontal `NET` label') 'Missing reset pull-up NET label rotation lesson'
Assert-True ($allText -match 'HSE_IN') 'Missing dense clock net safety scenario'
Assert-True ($allText -match 'footprint') 'Missing footprint safety language'
Assert-True ($allText -match 'GND symbols' -and $allText -match 'horizontal "tail" wire') 'Missing centered GND symbol rule'
Assert-True ($allText -match 'Allocate sub-block space before local alignment') 'Missing sub-block space allocation rule'
Assert-True ($allText -match 'whitespace score') 'Missing whitespace scoring rule'
Assert-True ($allText -match 'minimum-module-volume gate') 'Missing minimum module volume gate'
Assert-True ($allText -match 'minimum readable bounding box') 'Missing minimum readable bounding box rule'
Assert-True ($allText -match 'compact cell') 'Missing compact support-cell rule'
Assert-True ($allText -match 'every module on the sheet') 'Missing whole-sheet module review rule'
Assert-True ($allText -match 'virtual screen' -and $allText -match 'window rectangle') 'Missing multi-monitor screenshot rule'
Assert-True ($allText -match 'createNetFlag\(type, netName, x, y, rotation, mirror\)') 'Missing createNetFlag relocation rule'
Assert-True ($allText -match 'coincides with a component pin') 'Missing netflag-pin contact rule'
Assert-True ($allText -match "componentId !== markerId") 'Missing self-pin exclusion in audit'
Assert-True ($allText -match 'zero-length wire') 'Missing zero-length wire suspicious rule'
Assert-True ($allText -match 'visual ownership') 'Missing visual ownership gate'
Assert-True ($allText -match 'Screenshot Self-Check Gate') 'Missing screenshot self-check gate'
Assert-True ($allText -match 'After every write batch' -and $allText -match 'Do not rely on API audit alone') 'Missing mandatory screenshot-after-write rule'
Assert-True ($allText -match 'full `SCH_Netlist\.getNetlist\(\)`') 'Missing large netlist return warning'
Assert-True ($allText -match 'getPrimitiveTypeByPrimitiveId' -and $allText -match 'netGroup') 'Missing netGroup wire API rule'

$forbidden = @(
    ('Board' + [char]50),
    ('\.e' + 'prj2?'),
    '[A-Z]:\\[^`r`n]*(LCEDA-Pro|projects)\\',
    '[A-Z]:\\Users\\[^\\`r`n]+',
    ('Tiger' + 'Bruce'),
    ('Tiger' + '_' + 'Bruce')
)

foreach ($pattern in $forbidden) {
    Assert-True (-not ($allText -match $pattern)) "Forbidden private/project-specific text found: $pattern"
}

$extraDocs = Get-ChildItem -LiteralPath $SkillDir -File -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -in @('README.md', 'INSTALLATION_GUIDE.md', 'QUICK_REFERENCE.md', 'CHANGELOG.md') }
Assert-True (-not $extraDocs) 'Extraneous top-level documentation file found'

[pscustomobject]@{
    ok = $true
    skill = 'lceda-pro-schematic-optimizer'
    files_checked = 5
    skill_lines = ($skill -split "`n").Count
    message = 'Skill self-check passed'
}
