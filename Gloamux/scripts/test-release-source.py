#!/usr/bin/env python3
"""Regression checks for the source/archive publication guard, using a disposable Git repo."""
from pathlib import Path
import os
import shutil
import subprocess
import tempfile
import unittest

SOURCE = Path(__file__).with_name("release-source.py")


class ReleaseSourceTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.script = self.root / "Gloamux/scripts/release-source.py"
        self.script.parent.mkdir(parents=True)
        shutil.copyfile(SOURCE, self.script)
        self.git("init", "-q")
        self.git("config", "user.name", "Release test")
        self.git("config", "user.email", "release@example.com")
        (self.root / ".gitignore").write_text("build/\n")
        (self.root / "app.txt").write_text("reviewed source\n")
        self.git("add", ".")
        self.git("commit", "-qm", "Initial source")

    def git(self, *args):
        return subprocess.check_output(["git", *args], cwd=self.root)

    def digest(self):
        return subprocess.check_output(["python3", self.script], cwd=self.root)

    def test_new_commit_with_identical_source_preserves_fingerprint(self):
        before = self.digest()
        self.git("commit", "--allow-empty", "-qm", "History-only change")
        self.assertEqual(before, self.digest())

    def test_source_changes_and_new_files_invalidate_fingerprint(self):
        before = self.digest()
        (self.root / "app.txt").write_text("changed\n")
        self.assertNotEqual(before, self.digest())
        (self.root / "app.txt").write_text("reviewed source\n")
        (self.root / "new.txt").write_text("new release source\n")
        self.assertNotEqual(before, self.digest())

    def test_ignored_artifacts_do_not_change_fingerprint(self):
        before = self.digest()
        (self.root / "build").mkdir()
        (self.root / "build/Gloamux.dmg").write_bytes(b"archive")
        self.assertEqual(before, self.digest())

    def test_executable_bit_and_symlink_target_invalidate_fingerprint(self):
        before = self.digest()
        path = self.root / "app.txt"
        path.chmod(0o755)
        self.assertNotEqual(before, self.digest())
        path.chmod(0o644)
        os.symlink("app.txt", self.root / "link")
        linked = self.digest()
        (self.root / "link").unlink()
        os.symlink("missing.txt", self.root / "link")
        self.assertNotEqual(linked, self.digest())

    def test_deletion_and_rename_invalidate_fingerprint(self):
        before = self.digest()
        path = self.root / "app.txt"
        path.rename(self.root / "renamed.txt")
        self.assertNotEqual(before, self.digest())
        (self.root / "renamed.txt").unlink()
        self.assertNotEqual(before, self.digest())

    def test_staging_and_committing_reviewed_changes_preserves_fingerprint(self):
        (self.root / "new.txt").write_text("reviewed addition\n")
        before = self.digest()
        self.git("add", ".")
        self.git("commit", "-qm", "Record reviewed source")
        self.assertEqual(before, self.digest())


if __name__ == "__main__":
    unittest.main()
