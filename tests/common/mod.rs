use std::{path::Path, process::Command};

/// Write a shell script that can be run.
///
/// Another process does the writing. A file this one has open is passed on to whatever other
/// tests start at that moment, and Linux refuses to run a file that is open for writing.
pub fn script(path: &Path, body: &str) {
    let write = "printf '#!/bin/sh\\n%s' \"$1\" >\"$0\" && chmod 755 \"$0\"";
    let done = Command::new("/bin/sh")
        .args(["-c", write])
        .arg(path)
        .arg(body)
        .status();
    assert!(done.unwrap().success(), "{}", path.display());
}
