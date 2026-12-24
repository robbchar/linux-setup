"""Tests for the lock-caps plugin: python3 -m unittest discover tests"""
import ctypes
import ctypes.util
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

PLUGIN = Path(__file__).parents[1] / "omarchy/plugins/robbchar.lock-caps"
KEYMAP = PLUGIN / "ignore-caps.xkb"
XKBCOMMON = ctypes.util.find_library("xkbcommon")

# Keeps each option in a file, and logs each change.
FAKE_HYPRCTL = r"""#!/usr/bin/env bash
cd "$FAKE_DIR"
case "$1" in
  getoption) jq -n --arg v "$(cat "${2#input:}")" '{str: $v}' ;;
  eval)
    if [[ -e fail ]]; then echo "error"; exit 0; fi
    value="${2#*kb_file = \"}"
    printf '%s' "${value%%\"*}" >kb_file
    echo "$2" >>changes
    echo ok ;;
esac
"""


class Script(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.dir = Path(tmp.name)
        fake = self.dir / "hyprctl"
        fake.write_text(FAKE_HYPRCTL)
        fake.chmod(0o755)
        self.env = {**os.environ, "FAKE_DIR": tmp.name, "XDG_RUNTIME_DIR": tmp.name,
                    "PATH": f"{tmp.name}:{os.environ['PATH']}"}
        self.set(kb_file="[[EMPTY]]", kb_layout="us", kb_variant="")

    def set(self, **options):
        for name, value in options.items():
            (self.dir / name).write_text(value)

    def keymap(self):
        return (self.dir / "kb_file").read_text()

    def changes(self):
        log = self.dir / "changes"
        return len(log.read_text().splitlines()) if log.exists() else 0

    def start(self, *args):
        return subprocess.Popen(["bash", PLUGIN / "keymap.sh", *args], env=self.env, stderr=subprocess.DEVNULL)

    def run_script(self, *args):
        return self.start(*args).wait()

    def test_lock_loads_the_keymap_and_unlock_unloads_it(self):
        self.assertEqual(self.run_script("lock"), 0)
        self.assertEqual(self.keymap(), str(KEYMAP))
        self.assertEqual(self.run_script("unlock"), 0)
        self.assertEqual(self.keymap(), "")

    def test_one_bar_per_monitor_changes_the_keymap_once(self):
        for action, expected in (("lock", str(KEYMAP)), ("unlock", "")):
            before = self.changes()
            bars = [self.start(action) for _ in range(4)]
            self.assertEqual([bar.wait() for bar in bars], [0] * 4)
            self.assertEqual(self.keymap(), expected)
            self.assertEqual(self.changes() - before, 1)

    def test_other_layouts_keep_their_own_keymap(self):
        for options in ({"kb_layout": "de"}, {"kb_layout": "us,dk"}, {"kb_variant": "dvorak"}):
            with self.subTest(options):
                self.set(kb_layout="us", kb_variant="")
                self.set(**options)
                self.assertEqual(self.run_script("lock"), 0)
                self.assertEqual(self.changes(), 0)

    def test_a_keymap_file_of_your_own_stays(self):
        self.set(kb_file="/home/me/mine.xkb")
        for action in ("lock", "unlock"):
            self.assertEqual(self.run_script(action), 0)
        self.assertEqual(self.changes(), 0)

    def test_failure_is_reported_and_unlock_can_be_retried(self):
        self.run_script("lock")
        (self.dir / "fail").touch()
        self.assertNotEqual(self.run_script("unlock"), 0)
        (self.dir / "fail").unlink()
        self.assertEqual(self.run_script("unlock"), 0)
        self.assertEqual(self.keymap(), "")

    def test_rejects_other_arguments(self):
        self.assertEqual(self.run_script("toggle"), 2)
        self.assertEqual(self.changes(), 0)


@unittest.skipUnless(XKBCOMMON, "needs libxkbcommon")
class Keymap(unittest.TestCase):
    SHIFT, LOCK = 1, 2
    ROWS = {  # first key code of each row: plain, shifted
        10: ("1234567890-=", "!@#$%^&*()_+"),
        24: ("qwertyuiop[]", "QWERTYUIOP{}"),
        38: ("asdfghjkl;'`", 'ASDFGHJKL:"~'),
        51: ("\\zxcvbnm,./", "|ZXCVBNM<>?"),
    }

    def setUp(self):
        self.xkb = ctypes.CDLL(XKBCOMMON)
        for name in ("xkb_context_new", "xkb_keymap_new_from_string", "xkb_state_new"):
            getattr(self.xkb, name).restype = ctypes.c_void_p
        context = ctypes.c_void_p(self.xkb.xkb_context_new(0))
        self.map = ctypes.c_void_p(self.xkb.xkb_keymap_new_from_string(context, KEYMAP.read_bytes(), 1, 0))
        self.assertTrue(self.map.value, "the keymap doesn't compile")

    def typed(self, first, count, held, locked):
        state = ctypes.c_void_p(self.xkb.xkb_state_new(self.map))
        self.xkb.xkb_state_update_mask(state, held, 0, locked, 0, 0, 0)
        text = ""
        for key in range(first, first + count):
            char = ctypes.create_string_buffer(8)
            self.xkb.xkb_state_key_get_utf8(state, key, char, 8)
            text += char.value.decode()
        return text

    def test_types_the_same_with_caps_lock_on_and_off(self):
        for first, (plain, shifted) in self.ROWS.items():
            for locked in (0, self.LOCK):
                with self.subTest(row=plain, caps=bool(locked)):
                    self.assertEqual(self.typed(first, len(plain), 0, locked), plain)
                    self.assertEqual(self.typed(first, len(shifted), self.SHIFT, locked), shifted)


if __name__ == "__main__":
    unittest.main()
