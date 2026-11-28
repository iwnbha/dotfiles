#!/usr/bin/env python3
"""Exercise the installed CLI against fake tools, never a connected target."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]


class STM32Commands(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="stm32-contract-")
        self.addCleanup(self.temp.cleanup)
        self.base = Path(self.temp.name)
        self.config = self.base / "config"
        (self.config / "zsh").mkdir(parents=True)
        shutil.copyfile(
            ROOT / "home/dot_config/zsh/stm32-env.zsh",
            self.config / "zsh/stm32-env.zsh",
        )
        self.clt = self.base / "CLT with spaces"
        self.bin = self.base / "bin"
        self.bin.mkdir()
        self.command = self.bin / "stm32"
        shutil.copyfile(ROOT / "home/dot_local/bin/executable_stm32", self.command)
        self.command.chmod(0o755)
        self.trace = self.base / "calls.jsonl"
        mock = """#!/usr/bin/env python3
import json, os, sys
from pathlib import Path
call = {'tool': Path(sys.argv[0]).name, 'args': sys.argv[1:]}
with open(os.environ['STM32_TEST_TRACE'], 'a') as stream:
    stream.write(json.dumps(call) + '\\n')
print(json.dumps(call))
sys.exit(int(os.environ.get('STM32_TEST_EXIT', '0')))
"""
        for relative in (
            "STM32CubeProgrammer/bin/STM32_Programmer_CLI",
            "GNU-tools-for-STM32/bin/arm-none-eabi-gcc",
            "GNU-tools-for-STM32/bin/arm-none-eabi-gdb",
            "STLink-gdb-server/bin/ST-LINK_gdbserver",
        ):
            target = self.clt / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text(mock)
            target.chmod(0o755)
        (self.bin / "cmake").write_text(mock)
        (self.bin / "cmake").chmod(0o755)
        self.env = {k: v for k, v in os.environ.items() if not k.startswith("STM32_")}
        self.env.update(
            HOME=str(self.base),
            XDG_CONFIG_HOME=str(self.config),
            STM32_CUBE_CLT=str(self.clt),
            STM32_TEST_TRACE=str(self.trace),
            PATH=str(self.bin) + os.pathsep + self.env["PATH"],
        )

    def call(self, *args, code=0, env=None):
        result = subprocess.run(
            [str(self.command), *args],
            env=env or self.env,
            cwd=self.base,
            text=True,
            capture_output=True,
            timeout=10,
        )
        self.assertEqual(result.returncode, code, result.stdout + result.stderr)
        return result

    def argv(self, *args, **kwargs):
        return json.loads(self.call(*args, **kwargs).stdout)

    def firmware(self, name):
        path = self.base / name
        path.write_bytes(b"test fixture, never sent to a real programmer")
        return str(path)

    def test_native_passthrough_preserves_argument_boundaries(self):
        native = ["-c", "port=usb1", "-w", "a file;$(touch PWNED).elf", "-v"]
        for prefix in ([], ["cli"], ["--"]):
            with self.subTest(prefix=prefix):
                self.assertEqual(self.argv(*prefix, *native)["args"], native)
        self.assertFalse((self.base / "PWNED").exists())

    def test_listing_is_nonintrusive_and_accepts_interfaces(self):
        self.assertEqual(self.argv("list")["args"], ["-l", "stlink-only"])
        self.assertEqual(self.argv("list", "all")["args"], ["-l"])
        self.assertEqual(self.argv("list", "usb")["args"], ["-l", "usb"])

    def test_connection_defaults_and_native_override(self):
        self.assertEqual(self.argv("connect")["args"], ["-c", "port=SWD"])
        native = ["port=JTAG", "sn=probe two", "freq=1000", "mode=UR"]
        self.assertEqual(self.argv("connect", *native)["args"], ["-c", *native])
        self.assertEqual(
            self.argv("connect", "sn=one", "-r32", "0x08000000", "4")["args"],
            ["-c", "port=SWD", "sn=one", "-r32", "0x08000000", "4"],
        )

    def test_flash_verifies_without_implicit_reset_or_mass_erase(self):
        firmware = self.firmware("firmware with spaces.elf")
        self.assertEqual(
            self.argv("flash", firmware, "sn=one")["args"],
            ["-c", "port=SWD", "sn=one", "-w", firmware, "-v"],
        )
        self.assertEqual(
            self.argv("flash", firmware, "port=usb1", "--", "-rst")["args"],
            ["-c", "port=usb1", "-w", firmware, "-v", "-rst"],
        )

    def test_bad_firmware_or_address_never_invokes_programmer(self):
        firmware = self.firmware("firmware.bin")
        for args in (
            ("flash", "missing.elf"),
            ("flash", firmware),
            ("flash", firmware, "sn=one"),
            ("flash", firmware, "bad"),
        ):
            with self.subTest(args=args):
                self.call(*args, code=2)
        self.assertFalse(self.trace.exists())
        self.assertEqual(
            self.argv("flash", firmware, "0x08004000", "freq=1000")["args"],
            ["-c", "port=SWD", "freq=1000", "-w", firmware, "0x08004000", "-v"],
        )

    def test_reset_is_explicit(self):
        self.assertEqual(
            self.argv("reset", "sn=one")["args"], ["-c", "port=SWD", "sn=one", "-rst"]
        )

    def test_build_uses_project_preset_or_explicit_directory(self):
        for args in (
            ["--preset", "debug", "--parallel", "4", "--target", "firmware"],
            ["build dir", "--config", "Debug", "--", "-v"],
        ):
            with self.subTest(args=args):
                self.assertEqual(
                    self.argv("build", *args),
                    {"tool": "cmake", "args": ["--build", *args]},
                )
        self.call("build", code=2)

    def test_debuggers_keep_native_arguments(self):
        args = ["firmware.elf", "-ex", "target extended-remote localhost:1234"]
        self.assertEqual(
            self.argv("gdb", *args), {"tool": "arm-none-eabi-gdb", "args": args}
        )
        self.assertEqual(
            self.argv("server", "-d", "-p", "1234")["args"],
            ["-cp", str(self.clt / "STM32CubeProgrammer/bin"), "-d", "-p", "1234"],
        )
        args = ["-cp", "/custom programmer", "-d", "-p", "1234"]
        self.assertEqual(self.argv("server", *args)["args"], args)
        for args in (
            ["--stm32cubeprogrammer-path=/custom path", "-d"],
            ["--config-file=server config.txt"],
            ["-c", "server config.txt"],
        ):
            self.assertEqual(self.argv("server", *args)["args"], args)

    def test_help_doctor_and_dry_run_do_not_invoke_tools(self):
        self.call("help")
        for name in ("list", "connect", "flash", "reset", "build"):
            self.call(name, "--help")
        self.call("doctor")
        result = self.call("--dry-run", "connect", "sn=probe two")
        self.assertIn("STM32_Programmer_CLI", result.stdout)
        self.assertFalse(self.trace.exists())

    def test_status_and_missing_pinned_tools(self):
        self.call("connect", code=37, env={**self.env, "STM32_TEST_EXIT": "37"})
        self.call(
            "connect",
            code=127,
            env={**self.env, "STM32_PROGRAMMER_CLI": "/missing/tool"},
        )
        self.call(
            "connect",
            code=127,
            env={**self.env, "STM32_CUBE_CLT": "/missing/pinned/clt"},
        )
        self.call("conect", code=2)

    def test_environment_is_idempotent_and_keeps_host_tools_first(self):
        vendor_cmake = self.clt / "CMake/bin/cmake"
        vendor_cmake.parent.mkdir(parents=True)
        vendor_cmake.write_text("#!/bin/sh\nexit 99\n")
        vendor_cmake.chmod(0o755)
        result = subprocess.run(
            [
                "zsh",
                "-fc",
                """
                source "$XDG_CONFIG_HOME/zsh/stm32-env.zsh"
                before="$PATH"
                source "$XDG_CONFIG_HOME/zsh/stm32-env.zsh"
                [[ "$PATH" == "$before" ]] || exit 1
                [[ "$(command -v cmake)" == "$1/cmake" ]] || exit 2
                [[ "$CC" == host-clang && "$CFLAGS" == project-flags ]] || exit 3
            """,
                "_",
                str(self.bin),
            ],
            env={
                **self.env,
                "CC": "host-clang",
                "CFLAGS": "project-flags",
                "PATH": str(vendor_cmake.parent) + os.pathsep + self.env["PATH"],
            },
            capture_output=True,
            text=True,
            timeout=10,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(result.stdout, "")
        self.assertFalse(self.trace.exists())

    def test_invalid_install_root_does_not_remove_system_paths(self):
        result = subprocess.run(
            [
                "zsh",
                "-fc",
                """
                before="$PATH"
                source "$XDG_CONFIG_HOME/zsh/stm32-env.zsh"
                [[ "$PATH" == "$before" ]]
            """,
            ],
            env={**self.env, "STM32_CUBE_CLT": "/usr"},
            capture_output=True,
            text=True,
            timeout=10,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_legacy_alias_migration_preserves_custom_aliases(self):
        result = subprocess.run(
            [
                "zsh",
                "-fc",
                """
                alias stm32=STM32_Programmer_CLI
                source "$1"
                (( ! ${+aliases[stm32]} )) || exit 1
                [[ "$(whence -w stm32)" == "stm32: command" ]] || exit 2
                alias stm32="custom-programmer --project"
                source "$1"
                [[ "$aliases[stm32]" == "custom-programmer --project" ]] || exit 3
            """,
                "_",
                str(ROOT / "home/dot_config/zsh/aliases.zsh"),
            ],
            env=self.env,
            capture_output=True,
            text=True,
            timeout=10,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
