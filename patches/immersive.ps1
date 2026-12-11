# The eleventh part of the patches of Tessera v0.4.4, run after icons.ps1
# on the tree it left: the background a strip draws while a maximized window
# touches it, where the strip is told to turn solid then
# (`solid_when = "maximized"`), is white, so that the strip lies in the
# window under it as one with it instead of over the wallpaper. The pills
# and their panes of glass are drawn over it as before.
param([string]$Root = '.')
$ErrorActionPreference = 'Stop'
$path = Join-Path $Root 'crates/tessera/src/surface.rs'

$text = [System.IO.File]::ReadAllText($path)
$nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
$from = @'
        (strength > 0.001).then(|| theme.colors.surface_container.opacity(strength))
'@
$to = @'
        (strength > 0.001).then(|| {
            // White in the measure a maximized window has the strip turn
            // solid: the strip then lies in that window as one with it.
            let base = theme.colors.surface_container;
            gpui::Hsla {
                h: base.h,
                s: base.s * (1. - solid),
                l: base.l + (1. - base.l) * solid,
                a: strength,
            }
        })
'@
$from = $from -replace "`r?`n", $nl
$to = $to -replace "`r?`n", $nl
$count = ([regex]::Matches($text, [regex]::Escape($from))).Count
if ($count -ne 1) { throw "surface.rs: expected one background of the strip, found $count" }
$text = $text.Replace($from, $to)
[System.IO.File]::WriteAllText($path, $text)
"patched surface.rs"
