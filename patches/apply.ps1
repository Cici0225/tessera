# Applies to a checkout of Tessera v0.4.4:
#   1. the app menu of the Start menu keeps the pointer from the tiles under it;
#   2. the network widget draws the signal as the fan of Wi-Fi, with every
#      arc whatever the signal is, as tall as the Bluetooth glyph beside it
#      and with its foot as high;
#   3. the pills of the bars take the accent color of Windows, under a pane
#      of frosted glass: milky toward the top, shaded and with a soft shadow
#      at its bottom, a bright line round its edge;
#   4. a button of the dock draws nothing under its icon, and is dragged to
#      another place, where the order of the buttons is kept;
#   5. the Start button of the dock is a white disc.
param([string]$Root = '.')
$ErrorActionPreference = 'Stop'
$src = Join-Path $Root 'crates/tessera/src'

function Change([string]$from, [string]$to, [string]$name) {
    [pscustomobject]@{ From = $from; To = $to; Name = $name }
}

function Edit([string]$relative, [object[]]$edits) {
    $path = Join-Path $src $relative
    $text = [System.IO.File]::ReadAllText($path)
    $nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
    foreach ($edit in $edits) {
        $from = $edit.From -replace "`r?`n", $nl
        $to = $edit.To -replace "`r?`n", $nl
        $count = ([regex]::Matches($text, [regex]::Escape($from))).Count
        if ($count -ne 1) { throw "${relative}: expected one '$($edit.Name)', found $count" }
        $text = $text.Replace($from, $to)
    }
    [System.IO.File]::WriteAllText($path, $text)
    "patched $relative"
}