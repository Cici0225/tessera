// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tessera contributors.

//! What the version resource of a program file says of the program: the
//! name it gives itself and who made it, as Task Manager shows them.

#![allow(unsafe_code)]

use std::path::Path;

use windows::Win32::Storage::FileSystem::{
    GetFileVersionInfoSizeW, GetFileVersionInfoW, VerQueryValueW,
};
use windows::core::PCWSTR;

use super::files::{text_in, wide};

/// The texts of a version resource that name a program, each `None`
/// where the file has no such text.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub(super) struct FileVersion {
    /// What the program is, such as `Microsoft Edge`: `FileDescription`.
    pub description: Option<String>,
    /// Who made it: `CompanyName`.
    pub company: Option<String>,
}

/// The program `path` names, as the user knows it: its file description,
/// or else its file name without the extension. It reads the file.
pub fn program_name(path: &Path) -> String {
    let stem = path
        .file_stem()
        .map(|stem| stem.to_string_lossy().into_owned());
    FileVersion::of(path)
        .description
        .or(stem)
        .unwrap_or_else(|| path.to_string_lossy().into_owned())
}

impl FileVersion {
    /// What the file at `path` says, in the first language of its
    /// resource; nothing for a file without one.
    pub fn of(path: &Path) -> Self {
        let Some(block) = block(path) else {
            return Self::default();
        };
        let Some(language) = language(&block) else {
            return Self::default();
        };
        let text = |name: &str| text(&block, &format!(r"\StringFileInfo\{language}\{name}"));
        Self {
            description: text("FileDescription"),
            company: text("CompanyName"),
        }
    }
}

/// The version resource of the file `path`, whole.
fn block(path: &Path) -> Option<Vec<u8>> {
    let path = wide(&path.to_string_lossy());
    let file = PCWSTR(path.as_ptr());
    // SAFETY: the path is NUL-terminated and outlives the calls; the block
    // is as long as Windows says it must be.
    unsafe {
        let size = GetFileVersionInfoSizeW(file, None);
        if size == 0 {
            return None;
        }
        let mut block = vec![0u8; size as usize];
        GetFileVersionInfoW(file, None, size, block.as_mut_ptr().cast()).ok()?;
        Some(block)
    }
}

/// The part of `block` at `part`, as a pointer into it and the length
/// Windows gives.
fn query(block: &[u8], part: &str) -> Option<(*const u8, usize)> {
    let part = wide(part);
    let mut found = std::ptr::null_mut();
    let mut length = 0u32;
    // SAFETY: the block is a version resource read whole, and the name
    // of the part is NUL-terminated; both outlive the call.
    let ok = unsafe {
        VerQueryValueW(
            block.as_ptr().cast(),
            PCWSTR(part.as_ptr()),
            &mut found,
            &mut length,
        )
    };
    (ok.as_bool() && !found.is_null() && length > 0)
        .then_some((found.cast_const().cast::<u8>(), length as usize))
}

/// The first language and code page of `block`, as the name of its
/// table of texts, such as `040904b0`.
fn language(block: &[u8]) -> Option<String> {
    let (languages, length) = query(block, r"\VarFileInfo\Translation")?;
    if length < 4 {
        return None;
    }
    // SAFETY: Windows found at least four bytes there, within the block,
    // which outlives this read.
    let words = unsafe { std::slice::from_raw_parts(languages.cast::<u16>(), 2) };
    Some(format!("{:04x}{:04x}", words[0], words[1]))
}

/// The text of `block` at `part`, trimmed; `None` where it is empty.
fn text(block: &[u8], part: &str) -> Option<String> {
    let (text, length) = query(block, part)?;
    // SAFETY: the length is of characters here, with the NUL, all within
    // the block, which outlives this read.
    let text = unsafe { std::slice::from_raw_parts(text.cast::<u16>(), length) };
    let text = text_in(text).trim().to_owned();
    (!text.is_empty()).then_some(text)
}
