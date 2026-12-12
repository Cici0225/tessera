# Applies to a checkout of Tessera v0.4.4 already patched by apply.ps1 and
# icons.ps1:
#  12. an icon an application adds hidden is not forgotten: it stands where
#      the settings put it or, as nothing was chosen for it, where an icon
#      that is new goes, so the icons of applications that hide theirs from
#      the start (WeChat and Doubao among them) are seen;
#  13. the image chosen for a program stands for the programs it starts too,
#      whose names begin with its own and a separator, as WorkBuddy.exe
#      starts WorkBuddy-app.exe.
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

# 12. The icons applications add hidden
$shownFrom = @'
    /// The icons to show, oldest first.
    fn shown(&self) -> Vec<TrayIcon> {
        let mut icons: Vec<TrayIcon> = self
            .entries
            .values()
            .filter(|entry| !entry.hidden)
            .map(|entry| TrayIcon {
'@
$shownTo = @'
    /// The icons applications keep, oldest first, the hidden among them:
    /// where an icon stands is the choice of the settings, of Windows, or
    /// of what an icon that is new does, and an application that hides its
    /// icon asks for the overflow rather than for nothing.
    fn shown(&self) -> Vec<TrayIcon> {
        let mut icons: Vec<TrayIcon> = self
            .entries
            .values()
            .map(|entry| TrayIcon {
                hidden: entry.hidden,
'@
Edit 'platform/win32/tray.rs' @(Change $shownFrom $shownTo 'the icons shown')

$fieldFrom = @'
    pub pixels: Option<Arc<IconPixels>>,
    /// Grows whenever the application replaces the image.
    pub image_version: u64,
}
'@
$fieldTo = @'
    pub pixels: Option<Arc<IconPixels>>,
    /// Grows whenever the application replaces the image.
    pub image_version: u64,
    /// Whether the application keeps the icon hidden, for it to stand in
    /// the overflow unless the settings put it elsewhere.
    pub hidden: bool,
}
'@
Edit 'platform/win32/tray.rs' @(Change $fieldFrom $fieldTo 'the hidden field')

$choiceFrom = @'
            let windows = choice_for(&choices, &icon);
'@
$choiceTo = @'
            let windows = match icon.hidden {
                true => Some(false),
                false => choice_for(&choices, &icon),
            };
'@
Edit 'modules/tray/model.rs' @(Change $choiceFrom $choiceTo 'the hidden choice')

# 13. The images of the programs a program starts
$replacementFrom = @'
    pub fn replacement(&self, executable: &Path) -> Icon {
        let name = executable.file_name()?.to_str()?.to_lowercase();
        self.replacement_named(&name)
    }
'@
$replacementTo = @'
    pub fn replacement(&self, executable: &Path) -> Icon {
        let name = executable.file_name()?.to_str()?.to_lowercase();
        if let Some(icon) = self.replacement_named(&name) {
            return Some(icon);
        }
        // A program may put its windows up through another of its own, as
        // WorkBuddy.exe does through WorkBuddy-app.exe: the image chosen for
        // it then stands for that other too, if its name begins with its own
        // and a separator, so that `app` does not take `apple` with it.
        let stem = name.strip_suffix(".exe").unwrap_or(&name);
        let key = self.replacements.keys().find(|key| {
            let other = key.strip_suffix(".exe").unwrap_or(key);
            if other == stem {
                return false;
            }
            match name.strip_prefix(other) {
                Some(rest) => matches!(rest.chars().next(), Some('-' | '_' | '.' | ' ')),
                None => false,
            }
        })?;
        self.replacement_named(key.as_str())
    }
'@
Edit 'icons.rs' @(Change $replacementFrom $replacementTo 'the images of started programs')

"all done"
