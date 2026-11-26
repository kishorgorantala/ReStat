<#
.SYNOPSIS
    Read-only comparison of two PRISMA model packages (proto, message_table_type.xml, AMQP queue SQL)
    plus consistency checks of the new XML against the new proto.

.EXAMPLE
    .\scripts\Compare-PrismaModel.ps1 -OldDir output\.tmp\16_010_001 -NewDir output\.tmp\16.020.001
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$OldDir,
    [Parameter(Mandatory)][string]$NewDir,
    [string]$NewXmlPath
)

$ErrorActionPreference = 'Stop'

function Get-SingleFile([string]$dir, [string]$filter) {
    $f = @(Get-ChildItem -LiteralPath $dir -Filter $filter -File)
    if ($f.Count -ne 1) { throw "Expected exactly one '$filter' in $dir, found $($f.Count)" }
    return $f[0].FullName
}

function Read-Proto([string]$path) {
    $lines = Get-Content -LiteralPath $path -Encoding UTF8
    $msgs = @{}; $enums = @{}; $ext = @{}; $package = ''
    $msg = $null; $enumName = $null; $inExt = $false
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $l = $lines[$i]
        if ($l -match '^package\s+([\w\.]+)') { $package = $Matches[1]; continue }
        if ($l -match '^extend\s') { $inExt = $true; continue }
        if ($inExt) {
            if ($l -match '^}') { $inExt = $false; continue }
            if ($l -match '^\s*optional\s+(\w+)\s+\w+\s*=\s*(\d+)') { $ext[$Matches[1]] = [int]$Matches[2] }
            continue
        }
        if ($l -match '^message\s+(\w+)') {
            $msg = @{ name = $Matches[1]; line = $i + 1; tag = ''; grp = ''; snap = ''; live = ''; fields = [ordered]@{}; desc = @() }
            $msgs[$msg.name] = $msg; continue
        }
        if ($l -match '^enum\s+(\w+)') { $enumName = $Matches[1]; $enums[$enumName] = @(); continue }
        if ($l -match '^}') { $msg = $null; $enumName = $null; continue }
        if ($enumName) {
            if ($l -match '^\s*(\w+)\s*=\s*(-?\d+)') { $enums[$enumName] += "$($Matches[1])=$($Matches[2])" }
            continue
        }
        if (-not $msg) { continue }
        if ($l -match '^//') {
            if (-not $msg.tag -and $l -match '^//\s*(\[[^\]]+\](?:\s*\[[^\]]+\])*)') { $msg.tag = $Matches[1] }
            if ($l -match '#GRP#(\w+)#') { $msg.grp = $Matches[1] }
            if ($l -match '^//\s*Snapshots:\s*(.*)$') { $msg.snap = $Matches[1].Trim() }
            if ($l -match '^//\s*Live:\s*(.*)$') { $msg.live = $Matches[1].Trim() }
            continue
        }
        if ($l -match '^\s*(optional|repeated|required)\s+([\w\.]+)\s+(\w+)\s*=\s*(\d+)(.*)$') {
            $label = $Matches[1]; $ptype = $Matches[2]; $fname = $Matches[3]; $fno = $Matches[4]; $rest = $Matches[5]
            $isPk = $rest -match 'primary_key\)\s*=\s*true'
            $colType = ''; $comment = ''
            if ($rest -match '//\s*\[([^\]]*)\]\s*(.*)$') { $colType = $Matches[1].Trim(); $comment = $Matches[2].Trim() }
            $msg.fields[$fname] = [pscustomobject]@{
                label = $label; ptype = $ptype; no = $fno; pk = $isPk; col = $colType; comment = $comment
                sig = "$label $ptype #$fno [$colType]$(if ($isPk) { ' PK' })"
            }
        }
    }
    return @{ package = $package; msgs = $msgs; enums = $enums; ext = $ext }
}

function Read-Xml([string]$path) {
    $lines = Get-Content -LiteralPath $path -Encoding UTF8
    $entries = [ordered]@{}; $dups = @(); $header = ''
    foreach ($l in $lines) {
        if ($l -match '<messages\s+([^>]*)>') { $header = $Matches[1].Trim() }
        if ($l -match '<!--') { continue }
        if ($l -match 'message name="(\w+)" type="(\w*)" partitionedBy="([^"]*)" stg="([^"]*)" update="([^"]*)" snap="([^"]*)" live="([^"]*)"') {
            $e = [pscustomobject]@{ name = $Matches[1]; type = $Matches[2]; pb = $Matches[3]; stg = $Matches[4]; upd = $Matches[5]; snap = $Matches[6]; live = $Matches[7] }
            if ($entries.Contains($e.name)) { $dups += $e.name } else { $entries[$e.name] = $e }
        }
    }
    return @{ header = $header; entries = $entries; dups = $dups }
}

function Read-Queues([string]$path) {
    $text = Get-Content -LiteralPath $path -Raw -Encoding UTF8
    $set = [ordered]@{}
    $rx = "values\s*\(model_id,SYSDATE,DATE'9999-12-31','([^']+)',(\d+),.*?,'([^']*)',SYSDATE,SYSDATE,'(\w+)'\)"
    foreach ($m in [regex]::Matches($text, $rx)) {
        $key = "{0} | q={1} | {2} | {3}" -f $m.Groups[1].Value, $m.Groups[2].Value, ($m.Groups[3].Value -replace ';.*$', ''), $m.Groups[4].Value
        $set[$key] = [pscustomobject]@{ conn = $m.Groups[1].Value; q = [int]$m.Groups[2].Value; dest = $m.Groups[3].Value }
    }
    return $set
}

function Write-Section([string]$title) { "`n=== $title ===" }

$oldProto = Read-Proto (Get-SingleFile $OldDir 'prisma2stx_business_*.proto')
$newProto = Read-Proto (Get-SingleFile $NewDir 'prisma2stx_business_*.proto')
$oldXml = Read-Xml (Get-SingleFile $OldDir 'message_table_type*.xml')
$carriedForward = -not $NewXmlPath -and -not (Get-ChildItem -LiteralPath $NewDir -Filter 'message_table_type*.xml' -File)
# No new XML yet: validate the old XML as if carried forward unchanged.
$newXml = if ($carriedForward) { $oldXml } elseif ($NewXmlPath) { Read-Xml (Resolve-Path -LiteralPath $NewXmlPath).Path } else { Read-Xml (Get-SingleFile $NewDir 'message_table_type*.xml') }
$oldQ = Read-Queues (Get-SingleFile $OldDir 'model_v*_insert_amqp_queues.sql')
$newQ = Read-Queues (Get-SingleFile $NewDir 'model_v*_insert_amqp_queues.sql')

"OLD: package $($oldProto.package) | msgs $($oldProto.msgs.Count) | enums $($oldProto.enums.Count) | ext $($oldProto.ext.Count) | xml $($oldXml.entries.Count) | queues $($oldQ.Count)"
"NEW: package $($newProto.package) | msgs $($newProto.msgs.Count) | enums $($newProto.enums.Count) | ext $($newProto.ext.Count) | xml $($newXml.entries.Count) | queues $($newQ.Count)"

# ---------------- Proto diff ----------------
Write-Section 'PROTO: messages added'
$newProto.msgs.Keys | Where-Object { -not $oldProto.msgs.ContainsKey($_) } | Sort-Object | ForEach-Object {
    $m = $newProto.msgs[$_]
    "+ $_ (L$($m.line)) ext=$($newProto.ext[$_]) $($m.tag) grp=$($m.grp) Snapshots='$($m.snap)' Live='$($m.live)' fields=$($m.fields.Keys.Count)"
}
Write-Section 'PROTO: messages removed'
$oldProto.msgs.Keys | Where-Object { -not $newProto.msgs.ContainsKey($_) } | Sort-Object | ForEach-Object { "- $_ ext=$($oldProto.ext[$_])" }

Write-Section 'PROTO: description changes (tag / Snapshots / Live)'
foreach ($k in ($oldProto.msgs.Keys | Sort-Object)) {
    if (-not $newProto.msgs.ContainsKey($k)) { continue }
    foreach ($p in 'tag', 'snap', 'live') {
        if ($oldProto.msgs[$k][$p] -ne $newProto.msgs[$k][$p]) { "~ $k.$p : '$($oldProto.msgs[$k][$p])' -> '$($newProto.msgs[$k][$p])'" }
    }
}

Write-Section 'PROTO: field changes (+ added, - removed, ~ changed)'
foreach ($k in ($oldProto.msgs.Keys | Sort-Object)) {
    if (-not $newProto.msgs.ContainsKey($k)) { continue }
    $fo = $oldProto.msgs[$k].fields; $fn = $newProto.msgs[$k].fields
    foreach ($f in $fn.Keys) {
        if (-not $fo.Contains($f)) { "+ $k.$f : $($fn[$f].sig)" }
        elseif ($fo[$f].sig -ne $fn[$f].sig) { "~ $k.$f : $($fo[$f].sig) -> $($fn[$f].sig)" }
    }
    foreach ($f in $fo.Keys) { if (-not $fn.Contains($f)) { "- $k.$f : $($fo[$f].sig)" } }
}

Write-Section 'PROTO: enum changes'
foreach ($e in ($newProto.enums.Keys | Sort-Object)) {
    if (-not $oldProto.enums.ContainsKey($e)) { "+ $e : $($newProto.enums[$e] -join ', ')" }
    elseif (($oldProto.enums[$e] -join ',') -ne ($newProto.enums[$e] -join ',')) { "~ $e : [$($oldProto.enums[$e] -join ', ')] -> [$($newProto.enums[$e] -join ', ')]" }
}
foreach ($e in ($oldProto.enums.Keys | Sort-Object)) { if (-not $newProto.enums.ContainsKey($e)) { "- $e" } }

Write-Section 'PROTO: extension id changes'
foreach ($k in ($newProto.ext.Keys | Sort-Object)) {
    if (-not $oldProto.ext.ContainsKey($k)) { "+ $k = $($newProto.ext[$k])" }
    elseif ($oldProto.ext[$k] -ne $newProto.ext[$k]) { "~ $k : $($oldProto.ext[$k]) -> $($newProto.ext[$k])" }
}
foreach ($k in ($oldProto.ext.Keys | Sort-Object)) { if (-not $newProto.ext.ContainsKey($k)) { "- $k = $($oldProto.ext[$k])" } }

# ---------------- XML diff ----------------
if ($carriedForward) { "`n*** No message_table_type*.xml in $NewDir - checks below use the OLD XML as the carried-forward candidate ***" }
Write-Section 'XML: header'
"old: $($oldXml.header)"
"new: $($newXml.header)"
Write-Section 'XML: entry changes'
foreach ($k in $newXml.entries.Keys) {
    $n = $newXml.entries[$k]
    $sn = "type=$($n.type) pb='$($n.pb)' stg='$($n.stg)' update='$($n.upd)' snap='$($n.snap)' live='$($n.live)'"
    if (-not $oldXml.entries.Contains($k)) { "+ $k : $sn"; continue }
    $o = $oldXml.entries[$k]
    $so = "type=$($o.type) pb='$($o.pb)' stg='$($o.stg)' update='$($o.upd)' snap='$($o.snap)' live='$($o.live)'"
    if ($so -ne $sn) { "~ $k : $so -> $sn" }
}
foreach ($k in $oldXml.entries.Keys) { if (-not $newXml.entries.Contains($k)) { "- $k (removed or commented out)" } }

# ---------------- Queue diff ----------------
Write-Section 'AMQP queues: added'
$newQ.Keys | Where-Object { -not $oldQ.Contains($_) } | ForEach-Object { "+ $_" }
Write-Section 'AMQP queues: removed'
$oldQ.Keys | Where-Object { -not $newQ.Contains($_) } | ForEach-Object { "- $_" }

# ---------------- New XML vs new proto ----------------
$p = $newProto; $x = $newXml.entries
$repeatedTypes = @{}
foreach ($m in $p.msgs.Values) { foreach ($f in $m.fields.Values) { if ($f.label -eq 'repeated' -and $p.msgs.ContainsKey($f.ptype)) { $repeatedTypes[$f.ptype] = $true } } }
$liveQ = @{}; $snapQ = @{}
foreach ($q in $newQ.Values) { if ($q.conn -match 'StoreRequest_Live') { $liveQ[$q.q] = $true } elseif ($q.conn -match 'StoreRequest_Snap') { $snapQ[$q.q] = $true } }

Write-Section 'CHECK: proto messages missing from new XML (active entries) + suggested entry (verify partitionedBy/stg)'
$p.msgs.Keys | Where-Object { -not $x.Contains($_) } | Sort-Object | ForEach-Object {
    $m = $p.msgs[$_]
    $t = if ($repeatedTypes.ContainsKey($_)) { 'R' } elseif ($m.tag -match '\[Fact\]') { 'F' } elseif ($m.tag -match '\[Dimension\]') { 'D' } else { '?' }
    $pbs = ''
    if ($t -eq 'F') {
        $pbs = ($m.fields.Keys | Where-Object { $m.fields[$_].ptype -match '^u?int(32|64)$' -and ($_ -eq 'business_date' -or $m.fields[$_].comment -match '\bBusiness date\b') }) -join ','
    }
    $upd = if ($t -in 'F', 'D') { 'Y' } else { '' }
    $sn = if ($t -ne 'R' -and $m.snap -and $m.snap -notmatch '^no') { 'Y' } else { '' }
    $lv = if ($t -ne 'R' -and $m.live -match '^yes') { 'Y' } else { '' }
    "! $_ $($m.tag) ext=$($p.ext[$_]) Snapshots='$($m.snap)' Live='$($m.live)'"
    "    <message name=`"$_`" type=`"$t`" partitionedBy=`"$pbs`" stg=`"`" update=`"$upd`" snap=`"$sn`" live=`"$lv`"/>"
}

Write-Section 'CHECK: XML entries not defined in new proto (stale; ignored by ProtoX)'
$x.Keys | Where-Object { -not $p.msgs.ContainsKey($_) -and $_ -ne 'ENTITYNAME' } | ForEach-Object { "? $_ type=$($x[$_].type)" }

Write-Section 'CHECK: duplicate active XML entries'
$newXml.dups | Where-Object { $_ -ne 'ENTITYNAME' } | Sort-Object -Unique | ForEach-Object { "? $_" }

Write-Section 'CHECK: type / snap / live / partition / queue consistency'
foreach ($k in $x.Keys) {
    if (-not $p.msgs.ContainsKey($k)) { continue }
    $e = $x[$k]; $m = $p.msgs[$k]; $issues = @()
    $expType = if ($m.tag -match '\[Fact\]') { 'F' } elseif ($m.tag -match '\[Dimension\]') { 'D' } else { $null }
    if ($expType -and $e.type -notin @($expType, 'VT')) { $issues += "type xml=$($e.type) proto=$($m.tag)" }
    if ($repeatedTypes.ContainsKey($k) -and $e.type -ne 'R') { $issues += "used as repeated field but type=$($e.type) (expected R)" }
    if ($e.type -eq 'R' -and ($e.snap -eq 'Y' -or $e.live -eq 'Y' -or $e.upd -eq 'Y')) { $issues += "R type with flags set" }
    $protoSnap = [bool]$m.snap -and $m.snap -notmatch '^no'
    $protoLive = $m.live -match '^yes'
    if ($protoSnap -ne ($e.snap -eq 'Y')) { $issues += "snap xml='$($e.snap)' proto Snapshots='$($m.snap)'" }
    if ($protoLive -ne ($e.live -eq 'Y')) { $issues += "live xml='$($e.live)' proto Live='$($m.live)'" }
    if ($e.pb -and $e.pb -ne 'Y') { foreach ($c in $e.pb.Split(',')) { if (-not $m.fields.Contains($c.Trim())) { $issues += "partitionedBy '$c' is not a field" } } }
    if ($p.ext.ContainsKey($k)) {
        $id = $p.ext[$k]
        if (($e.live -eq 'Y') -ne $liveQ.ContainsKey($id)) { $issues += "live='$($e.live)' but Live queue $id present=$($liveQ.ContainsKey($id))" }
        if (($e.snap -eq 'Y') -ne $snapQ.ContainsKey($id)) { $issues += "snap='$($e.snap)' but Snap queue $id present=$($snapQ.ContainsKey($id))" }
    }
    if ($issues) { "! $k : $($issues -join ' | ')" }
}

Write-Section 'CHECK: F/D entries added vs old XML without update="Y" (template expects Y)'
foreach ($k in $x.Keys) {
    $e = $x[$k]
    if ($e.type -in 'F', 'D' -and $e.upd -ne 'Y' -and -not $oldXml.entries.Contains($k)) { "! $k : type=$($e.type) update='$($e.upd)' stg='$($e.stg)'" }
}
Write-Section 'INFO: all F/D entries without update="Y" (existing + new)'
foreach ($k in $x.Keys) { $e = $x[$k]; if ($e.type -in 'F', 'D' -and $e.upd -ne 'Y') { "  $k : type=$($e.type) update='$($e.upd)' stg='$($e.stg)' snap='$($e.snap)' live='$($e.live)'" } }

Write-Section 'CHECK: integer "Business date" fields missing from partitionedBy (only listed fields get YYYYMMDD <-> DATE handling; e.g. bt_start_date,bt_end_date)'
foreach ($k in ($p.msgs.Keys | Sort-Object)) {
    $m = $p.msgs[$k]; $pbCols = @()
    if ($x.Contains($k) -and $x[$k].pb) { $pbCols = $x[$k].pb.Split(',') | ForEach-Object { $_.Trim() } }
    foreach ($fname in $m.fields.Keys) {
        $f = $m.fields[$fname]
        if ($f.ptype -match '^u?int(32|64)$' -and $f.comment -match '\bBusiness date\b' -and $fname -ne 'business_date' -and $fname -notin $pbCols) {
            "! $k.$fname ($($f.ptype)) xml=$($x[$k].type) pb='$($x[$k].pb)' -> add to partitionedBy"
        }
    }
}
