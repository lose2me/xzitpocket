"""监听器集成测试，仅在临时目录中写入测试源文件，以记录命令代替构建。"""
import os
from pathlib import Path
import signal
import subprocess as sp
import sys
import tempfile
import time
import unittest

from dev import ALL, affected


class WatchTest(unittest.TestCase):
    def test_mapping(self):
        for name, platforms in {
            "core/src/commonMain/Test.kt": ALL,
            "native/nexio-native/src/lib.rs": ALL,
            "ui-shared/src/portable/a.kt": ALL,
            "ui-shared/src/compottie/a.kt": ("android", "ios"),
            "ui-shared/src/skikoMain/a.kt": ("harmony", "ios"),
            "third_party/softglass/src/skikoMain/a.kt": ("ios",),
            "core/src/jvmShared/a.kt": ("android",),
            "core/src/nativeMain/a.kt": ("ios",),
            "androidApp/src/a.kt": ("android",),
            "iosApp/iosApp/b.swift": ("ios",),
            "ohos/ohosApp/src/a.kt": ("harmony",),
            "harmonyApp/entry/src/main/resources/rawfile/composeResources/a.xml": (),
            "androidApp/build/a.kt": (), "core/src/jvmTest/x.kt": (),
            "native/nexio-native/target/debug/x": (), "iosApp/Frameworks/file": (),
        }.items():
            self.assertEqual(affected(Path(name)), platforms, name)

    def test_coalescing(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            script = root / "scripts/mac/dev.py"
            script.parent.mkdir(parents=True)
            code = Path(__file__).with_name("dev.py").read_text()
            fake = """if sys.argv[1] == 'run':
    with (ROOT / "events").open("a") as f:
        print(*sys.argv[2:], file=f)
    time.sleep(3)
    sys.exit(0)
"""
            script.write_text(code.replace('if __name__ == "__main__":', fake + '\nif __name__ == "__main__":'))
            env = dict(os.environ, XZ_LOG_DIR=str(root / "logs"))
            cmd = [sys.executable, "-Bu", script, "watch"]
            worker = sp.Popen(cmd, env=env, start_new_session=True)
            try:
                time.sleep(1)
                self.assertEqual(sp.run(cmd, env=env, timeout=3).returncode, 1)
                for name in ("androidApp", "iosApp", "harmonyApp", "core/build"):
                    (root / name).mkdir(parents=True)
                (root / "core/build/generated").touch()
                for _ in range(4):
                    (root / "androidApp/test.kt").write_text(str(_))
                    time.sleep(.12)
                time.sleep(2.3)
                self.assertEqual((root / "events").read_text(), "android\n")
                (root / "iosApp/test.swift").touch()
                (root / "harmonyApp/test.ets").touch()
                time.sleep(5.3)
                self.assertEqual((root / "events").read_text(), "android\nharmony ios\n")
            finally:
                worker.send_signal(signal.SIGINT)
                self.assertEqual(worker.wait(timeout=6), 130)


if __name__ == "__main__":
    unittest.main()
