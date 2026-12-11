# The eleventh part of the patches of Tessera v0.4.4, run after icons.ps1
# on the tree it left: the background a strip draws while a maximized window
# touches it, where the strip is told to turn solid then
# (`solid_when = "maximized"`), is a dark glass that lets a share of the
# picture under it through, so that the strip dims the edge of the display
# instead of lying white over the wallpaper. The pills and their panes of
# glass are drawn over it as before.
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
            // Dark and half see-through in the measure a maximized window
            // has the strip turn solid: the strip then dims what is under
            // it instead of lying over it.
            let base = theme.colors.surface_container;
            let dim = 0.45;
            gpui::Hsla {
                h: base.h,
                s: base.s * (1. - solid),
                l: base.l * (1. - solid),
                a: strength + (dim - strength) * solid,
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
