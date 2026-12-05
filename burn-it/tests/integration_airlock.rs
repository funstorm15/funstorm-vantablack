use std::fs;

use burn_it::airlock::export_files;
use burn_it::config::Config;
use burn_it::session::storage::{destroy_session_dirs, scan_upperdir_diff};

#[test]
fn airlock_exports_only_approved_files_and_burns_rest() {
    let tmp = tempfile::tempdir().unwrap();
    let upper = tmp.path().join("session/upper");
    let saved_root = tmp.path().join("saved");

    fs::create_dir_all(upper.join("workspace")).unwrap();
    fs::write(upper.join("workspace/writeup.md"), b"# Flag\n").unwrap();
    fs::write(upper.join("workspace/huge_dump.pcap"), b"noise").unwrap();

    let mut cfg = Config::default();
    cfg.general.saved_dir = saved_root.to_string_lossy().to_string();

    let diff = scan_upperdir_diff(&upper, &cfg.airlock.ignore_patterns).unwrap();
    let approved: Vec<_> = diff
        .into_iter()
        .filter(|e| e.rel_path.ends_with("writeup.md"))
        .collect();

    let exported_dir = export_files(&cfg, "burn-1234", &approved).unwrap();
    assert!(exported_dir.join("workspace/writeup.md").is_file());
    assert!(!exported_dir.join("workspace/huge_dump.pcap").exists());

    destroy_session_dirs(&tmp.path().join("session")).unwrap();
    assert!(!upper.exists());
}
