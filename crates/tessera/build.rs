// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tessera contributors.

//! Has the linker put the application manifest into the program, and
//! puts the icon of the program into it.

fn main() {
    println!("cargo:rerun-if-changed=tessera.manifest");
    let manifest = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("tessera.manifest");
    println!("cargo:rustc-link-arg-bins=/MANIFEST:EMBED");
    println!(
        "cargo:rustc-link-arg-bins=/MANIFESTINPUT:{}",
        manifest.display()
    );
    // A program without its icon shows a blank square in the dock, so a
    // build that cannot put it in fails.
    println!("cargo:rerun-if-changed=tessera.rc");
    println!("cargo:rerun-if-changed=tessera.ico");
    embed_resource::compile("tessera.rc", embed_resource::NONE)
        .manifest_required()
        .unwrap();
}
