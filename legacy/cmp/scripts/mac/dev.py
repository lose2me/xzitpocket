"""供 scripts/mac/*.sh 使用。仅依赖 macOS CLT 的 Python 3 标准库。"""
import argparse
import fcntl
import json
import os
from pathlib import Path
import re
import shutil
import subprocess as sp
import sys
import time

ROOT = Path(__file__).resolve().parents[2]
LOG = Path(os.environ.get("XZ_LOG_DIR", Path.home() / "Library/Logs/xzitpocket"))
AVD = "XzitPocket_Android"
HVD = "XzitPocket_Harmony"
APP = "live.xuda.xzitpocket"
ALL = ("android", "harmony", "ios")
DD = Path.home() / "Library/Developer/Xcode/DerivedData/xzitpocket-v3"
HCLI = Path(os.getenv("DEVECO_CLI_HOME", "/Applications/DevEco-Studio.app/Contents"))
EMU = HCLI / "tools/emulator/Emulator"
FAIL = (RuntimeError, OSError, sp.SubprocessError, ValueError, KeyError)


def require(ok, message):
    if not ok:
        raise RuntimeError(message)


def run(*args, cwd=ROOT, **kw):
    print("+", *args)
    sp.run(args, cwd=cwd, check=True, **kw)


def read(*args, timeout=20, optional=False):
    p = sp.run(args, capture_output=True, text=True, timeout=timeout)
    if p.returncode:
        if optional:
            return ""
        raise RuntimeError(p.stderr.strip() or p.stdout.strip() or str(args))
    return p.stdout.strip()


def launch(log, *args):
    with (LOG / log).open("ab") as f:
        return sp.Popen(args, stdin=sp.DEVNULL, stdout=f, stderr=f,
                        cwd=Path(args[0]).parent, start_new_session=True)


def wait_for(test, what, seconds=210, child=None):
    until = time.monotonic() + seconds
    while time.monotonic() < until:
        result = test()
        if result:
            return result
        if child and child.poll() not in (None, 0):
            raise RuntimeError(f"{what} 子进程异常退出，查看 {LOG}")
        time.sleep(2)
    raise RuntimeError(f"{what} 超时，查看 {LOG}")


def android_id():
    for serial in re.findall(r'^(emulator-\d+)\s+device\b', read("adb", "devices"), re.M):
        if AVD in read("adb", "-s", serial, "emu", "avd", "name", optional=True).splitlines():
            return serial


def android_start():
    child = None
    emu = Path(os.environ["ANDROID_HOME"]) / "emulator/emulator"
    require(AVD in read(emu, "-list-avds").splitlines(), f"缺少 AVD {AVD}")
    if not android_id() and not any(AVD in line and "qemu-system-" in line
                                    for line in read("ps", "-axo", "command").splitlines()):
        busy = set(re.findall(r"emulator-(\d+)", read("adb", "devices")))
        port = next((str(n) for n in range(5556, 5684, 2) if str(n) not in busy), None)
        require(port, "没有可用的模拟器端口")
        child = launch("avd.log", emu, "-avd", AVD, "-gpu", "host", "-no-boot-anim",
                       "-cores", "2", "-memory", "2560", "-port", port)
    serial = wait_for(android_id, "等待 Android 连接", child=child)
    def ready():
        adb = ("adb", "-s", serial, "shell")
        return (read(*adb, "getprop", "sys.boot_completed", optional=True) == "1" and
                read(*adb, "pm", "path", "android", optional=True).startswith("package:"))
    wait_for(ready, "等待 Android 启动", child=child)
    require(read("adb", "-s", serial, "shell", "getprop", "ro.product.cpu.abi") == "arm64-v8a",
            "需要 ARM64 AVD")
    return serial


def iphone():
    devices = json.loads(read("xcrun", "simctl", "list", "devices", "available", "-j"))["devices"]
    phones = []
    for key, items in devices.items():
        if ".iOS-" not in key:
            continue
        version = tuple(map(int, key.split(".iOS-")[1].split("-")))
        if version >= (26, 1):
            phones.extend((version, d) for d in items if d["name"].startswith("iPhone"))
    phones.sort(key=lambda p: (p[1]["name"] == "iPhone 17e", p[0]), reverse=True)
    for _, d in phones:
        if os.getenv("XZ_IOS_UDID", d["udid"]) == d["udid"]:
            return d
    raise RuntimeError("找不到 iOS 26.1+ iPhone，请检查 simctl list devices")


def harmony_device():
    require(EMU.is_file(), f"缺少鸿蒙模拟器命令 {EMU}，请检查 DevEco Studio 安装")
    raw = read(EMU, "-list", "-details")
    records = [] if raw in ("", "[Empty]") else json.loads(raw)
    if isinstance(records, dict):
        records = [records]
    for d in records:
        if d.get("name") == HVD:
            return d
    # 部分版本仅返回运行中的设备，启动时仍可按名称指定。
    return {}


def harmony_start():
    d = harmony_device()
    child = None
    if str(d.get("isRunning")).lower() != "true":
        child = launch("hvd.log", EMU, "-start", HVD)
    def connect():
        d = harmony_device()
        if str(d.get("isRunning")).lower() != "true":
            return
        # macOS Emulator 26.0.1 默认端口在 -details 中显示为 notset。
        port = str(d.get("hw.hdc.port") or "notset")
        if port == "notset":
            port = "5555"
        require(port.isdecimal(), f"无法识别 HDC 端口 {port}")
        target = "127.0.0.1:" + port
        if target not in read("hdc", "list", "targets", optional=True).splitlines():
            read("hdc", "tconn", target, optional=True)
            return
        hdc = ("hdc", "-t", target, "shell")
        if (read(*hdc, "param", "get", "bootevent.boot.completed", optional=True) == "true"
                and re.search(r"^ID:\s*\d+:|^bundle", read(*hdc, "bm", "dump", "-a", optional=True),
                              re.MULTILINE | re.IGNORECASE)):
            return target
    return wait_for(connect, f"等待鸿蒙模拟器与包管理器，请检查是否已创建 {HVD}", child=child)


def ios_gui():
    dev = Path(read("xcode-select", "-p")).resolve()
    hub = dev.parent / "Applications/DeviceHub.app"
    return hub if hub.exists() else dev / "Applications/Simulator.app"


def quit_idle_ios_gui():
    if os.getenv("XZ_HEADLESS"):
        return
    devices = json.loads(read("xcrun", "simctl", "list", "devices", "-j"))["devices"]
    if any(d["state"] != "Shutdown" for group in devices.values() for d in group):
        print("其他模拟器仍在运行或切换状态，保留 iOS 管理窗口")
        return

    # 只请求当前 Xcode 已运行的应用正常退出，避免关闭后又被自动唤起。
    gui = ios_gui()
    result = read("osascript", "-l", "JavaScript", "-e", """
        ObjC.import("AppKit")
        function run(argv) {
            const apps = $.NSWorkspace.sharedWorkspace.runningApplications.js
                .filter(app => ObjC.unwrap(app.bundleURL.path) === argv[0]);
            for (const app of apps) {
                if (!app.terminate && !app.terminated) throw Error("应用拒绝退出");
            }
            return apps.map(app => app.processIdentifier).join(",");
        }
    """, gui)
    if result:
        wait_for(lambda: not read("ps", "-p", result, "-o", "pid=", optional=True),
                 f"退出 {gui.stem}", 16)
        print(gui.stem, "已退出")


def start(platform):
    if platform == "android":
        serial = android_start()
    elif platform == "ios":
        serial = iphone()["udid"]
        run("xcrun", "simctl", "bootstatus", serial, "-b", timeout=240)
        if not os.getenv("XZ_HEADLESS"):
            gui = ios_gui()
            args = ("--args", "-CurrentDeviceUDID", serial) if gui.name == "Simulator.app" else ()
            run("open", "-g", gui, *args)
    else:
        serial = harmony_start()
        print("鸿蒙设备架构", read("hdc", "-t", serial, "shell", "uname", "-m"))
    print(platform, "已就绪", serial)
    return serial


def open_app(platform):
    """只将已安装的应用带回前台，不触发编译和覆盖安装。"""
    serial = start(platform)
    if platform == "android":
        out = read("adb", "-s", serial, "shell", "am", "start", "-W", "-n",
                   APP + "/com.haooz.chedule.ui.activities.MainActivity", timeout=60)
        require("Status: ok" in out, out)
    elif platform == "harmony":
        out = read("hdc", "-t", serial, "shell", "aa", "start", "-a", "EntryAbility",
                   "-b", APP, "-m", "entry", timeout=60)
        require("start ability successfully" in out.lower(), out)
    else:
        run("xcrun", "simctl", "launch", serial, APP)
    print(platform, "已请求打开掌上徐工")


def stop(platform):
    if platform == "android":
        serial = android_id()
        if serial:
            run("adb", "-s", serial, "emu", "kill")
            wait_for(lambda: serial not in read("adb", "devices"), "关闭 AVD", 90)
    elif platform == "ios":
        d = iphone()
        if d["state"] != "Shutdown":
            run("xcrun", "simctl", "shutdown", d["udid"])
            wait_for(lambda: iphone()["state"] == "Shutdown", "关闭 iPhone", 90)
        quit_idle_ios_gui()
    elif str(harmony_device().get("isRunning")).lower() == "true":
        run(EMU, "-stop", HVD)
        wait_for(lambda: str(harmony_device().get("isRunning")).lower() != "true", "关闭鸿蒙", 90)
    print(platform, "已关闭")


def android(serial):
    run("./gradlew", ":androidApp:assembleDebug", "--console=plain",
        "-PRELEASE_STORE_FILE=/dev/null/no-release-signing", "-PxzitpocketAndroidEmulator=false")
    if serial:
        adb = ("adb", "-s", serial)
        run(*adb, "install", "-r", "androidApp/build/outputs/apk/debug/androidApp-debug.apk")
        run(*adb, "shell", "am", "start", "-S", "-W", "-n",
            APP + "/com.haooz.chedule.ui.activities.MainActivity")
        time.sleep(5)
        pid = read(*adb, "shell", "pidof", APP, optional=True)
        if not pid:
            run(*adb, "logcat", "-d", "-b", "crash", "-t", "50")
            raise RuntimeError("Android 应用启动后未存活")
        print("Android PID", pid)


def ios(serial):
    from swift_overlay import prepare
    udid = serial or iphone()["udid"]
    run("xcodebuild", "-project", "iosApp/iosApp.xcodeproj", "-scheme", "iosApp",
        "-configuration", "Debug", "-destination", "platform=iOS Simulator,id=" + udid,
        "-derivedDataPath", DD, "-jobs", "1", *prepare(ROOT), "DEVELOPMENT_TEAM=", "ONLY_ACTIVE_ARCH=YES",
        "JAVA_HOME=" + os.environ["JAVA_HOME"], "build")
    if serial:
        app = DD / "Build/Products/Debug-iphonesimulator/xzitpocket.app"
        run("xcrun", "simctl", "install", udid, app)
        line = read("xcrun", "simctl", "launch", "--terminate-running-process", udid, APP)
        print(line)
        pid = int(line.rsplit(" ", 1)[-1])
        time.sleep(5)
        require("xzitpocket" in read("ps", "-p", str(pid), "-o", "comm=", optional=True),
                "iOS 应用启动后未存活，查看模拟器日志")


def stage_harmony(product):
    # 独立的调试副本，绝不让 Hvigor 读取仓库中的发布签名。
    host = ROOT / "harmonyApp"
    stage = ROOT / "build/mac-harmony/harmonyApp"
    stage.mkdir(parents=True, exist_ok=True)
    sibling = stage.parent / "ohos"
    if not sibling.exists():
        sibling.symlink_to(ROOT / "ohos", target_is_directory=True)
    opts = ["--exclude=" + s for s in ("build", ".hvigor", ".cxx", "oh_modules", ".idea",
            "/build-profile.json5", "local.properties", "sign", "*.p12", "*.p7b", "*.cer",
            "agconnect-services.json", ".preview", ".test")]
    run("rsync", "-a", "--delete", *opts, str(host) + "/", str(stage) + "/")
    config = json.loads((host / "build-profile.json5").read_text())
    app = config["app"]
    app["signingConfigs"] = []
    for p in app["products"]:
        p.pop("signingConfig", None)
    selected = next(p for p in app["products"] if p["name"] == product)
    local = Path.home() / ".config/xzitpocket/harmony-debug.json"
    if local.is_file():
        signing = json.loads(local.read_text())
        require(signing["name"] == "macDebug", "只接受 macDebug 调试签名")
        app["signingConfigs"] = [signing]
        selected["signingConfig"] = "macDebug"
    dest = stage / "build-profile.json5"
    dest.touch(mode=0o600)
    data = json.dumps(config, ensure_ascii=False, indent=2)
    if dest.read_text() != data:
        dest.write_text(data)
    return stage


def harmony(serial):
    serial = serial or harmony_start()
    arch = read("hdc", "-t", serial, "shell", "uname", "-m")
    require(arch in ("aarch64", "arm64", "x86_64"), f"无法识别鸿蒙架构 {arch}")
    x64 = arch == "x86_64"
    abi, product, target = (("x86_64", "emulator", "OhosX64") if x64 else
                            ("arm64-v8a", "default", "OhosArm64"))
    rust = ("x86_64" if x64 else "aarch64") + "-unknown-linux-ohos"
    if rust not in read("rustup", "target", "list", "--installed").splitlines():
        run("rustup", "target", "add", rust)
    if x64:
        sources = Path(os.environ["XZITPOCKET_OHOS_DB_SOURCES"])
        require(all((sources / s).is_dir() for s in ("sqldelight", "sqliter", "stately")),
                "缺少 x86_64 数据库源码，请查看 AGENT.md §3.4")
    home = os.environ["NEXIO_JAVA_HOME"]
    require(home and (Path(home) / "bin/java").is_file(), "缺少 JDK 21")
    env = dict(os.environ, JAVA_HOME=home, PATH=home + "/bin:" + os.environ["PATH"])
    # Hvigor 在 Java 中直接调用 WrapperMain，需同时限制该进程的 Gradle 参数。
    env["JAVA_TOOL_OPTIONS"] = env.get("JAVA_TOOL_OPTIONS", "") + (
        ' "-Dorg.gradle.jvmargs=-Xmx2650m -XX:ActiveProcessorCount=4 -Dfile.encoding=UTF-8"'
        ' -Dorg.gradle.workers.max=2 -Dorg.gradle.parallel=false -Dorg.gradle.daemon.idletimeout=180000')
    env["ORG_GRADLE_PROJECT_kotlin.native.jvmargs"] = "-Xmx3g"
    run("bash", "ohos/third_party/compose_arkui_utils/build.sh", abi, env=env)
    # 编译器第一次会输出数千条 CAdapterGenerator 警告，完整记录留在本机。
    log = LOG / "ohos-link.log"
    print("鸿蒙原生编译日志", log)
    with log.open("w") as output:
        cmd = ["./gradlew", ":ohosApp:linkDebugShared" + target, "--console=plain",
               "-PxzitpocketOhosEmulator=" + str(x64).lower()]
        with sp.Popen(cmd, cwd=ROOT / "ohos", env=env, stdout=sp.PIPE, stderr=sp.STDOUT,
                      text=True, errors="replace") as proc:
            for line in proc.stdout:
                output.write(line)
                if line.startswith(("> Task", "BUILD ", "e: ", "error:", "FAILURE:")):
                    print(line.rstrip())
                    output.flush()
            code = proc.wait()
    if code:
        print("".join(log.read_text().splitlines(True)[-45:]), file=sys.stderr)
        raise RuntimeError(f"鸿蒙原生构建退出码 {code}，详见 {log}")
    stage = stage_harmony(product)
    run("ohpm", "install", cwd=stage, env=env)
    run("hvigorw", "--mode", "module", "-p", "module=entry@default", "-p", "product=" + product,
        "-p", "buildMode=debug", "assembleHap", "--incremental", "--no-daemon", cwd=stage, env=env)
    files = list((stage / "entry/build" / product / "outputs/default").glob("*.hap"))
    signed = bool(json.loads((stage / "build-profile.json5").read_text())["app"]["signingConfigs"])
    files = [f for f in files if f.name.endswith("-signed.hap") == signed]
    require(len(files) == 1, f"请检查调试 HAP 产物 {files}")
    return files[0]


def build(platform, serial):
    if platform == "android":
        android(serial)
    elif platform == "ios":
        ios(serial)
    else:
        hap = harmony(serial)
        if serial:
            hdc = ("hdc", "-t", serial)
            print("鸿蒙覆盖安装", hap)
            out = read(*hdc, "install", "-r", hap, timeout=120)
            require(re.search("install (bundle successfully|success)", out, re.I), out)
            read(*hdc, "shell", "aa", "force-stop", APP, optional=True)
            out = read(*hdc, "shell", "aa", "start", "-a", "EntryAbility", "-b", APP, "-m", "entry", timeout=60)
            require("start ability successfully" in out.lower(), out)
            time.sleep(5)
            pid = read(*hdc, "shell", "pidof", APP, optional=True)
            require(pid.isdigit(), "鸿蒙应用未存活")
            print("鸿蒙启动成功，PID", pid)


def doctor(platform):
    sdk = Path(os.environ["ANDROID_HOME"])
    def executable(name):
        return shutil.which(name) or f"未找到命令 {name}"
    jdk = "NEXIO_JAVA_HOME" if platform == "harmony" else "JAVA_HOME"
    java = Path(os.environ[jdk]) / "bin/java"
    version = "21" if platform == "harmony" else "25"
    require(java.is_file() and read(java, "--version").startswith("openjdk " + version + "."),
            f"{jdk} 需要 JDK {version}")
    installed = read("rustup", "target", "list", "--installed").splitlines()
    if platform == "android":
        require("aarch64-linux-android" in installed, "缺少 Rust Android ARM64 目标")
        checks = [executable(t) for t in ("adb", "emulator", "sdkmanager", "avdmanager", "cargo-ndk")]
        checks += [Path(os.getenv("ANDROID_NDK_HOME", "/missing")) / "source.properties",
                   sdk / "build-tools/37.0.0/aapt2"]
        require(any(sdk.glob("platforms/android-37*/android.jar")), "缺少 SDK 37")
        require(AVD in read("emulator", "-list-avds").splitlines(), f"缺少 {AVD}")
        print(read("adb", "version"), android_id() or "模拟器离线")
    elif platform == "ios":
        require({"aarch64-apple-ios", "aarch64-apple-ios-sim"}.issubset(installed), "缺少 Rust iOS 目标")
        checks = [read("xcrun", "-f", "simctl"), read("xcrun", "-f", "xcodebuild")]
        print(read("xcodebuild", "-version"), iphone()["name"], iphone()["state"])
    else:
        checks = [EMU, Path(os.environ["OHOS_NDK_HOME"]) / "llvm/bin/clang",
                  Path(os.environ["NEXIO_JAVA_HOME"]) / "bin/java"]
        checks += [executable(t) for t in ("ohpm", "hvigorw", "hdc", "node")]
    missing = [p for p in checks if not p or not Path(p).exists()]
    require(not missing, f"工具或 SDK 缺失 {missing}")
    if platform == "harmony":
        print(read(EMU, "-version"), read("hdc", "-v"))
        print("Node", read("node", "--version"), "OHPM", read("ohpm", "--version"))
        device = harmony_device()
        require(device, f"未检测到 {HVD}，首次运行请先执行 ./scripts/mac/setup-harmony.sh")
        print(HVD, device.get("isRunning"), read("hdc", "list", "targets"))
    print(platform, "基础检查通过")


def dispatch(action, platforms):
    failed = False
    if action == "doctor":
        for name in ("JAVA_HOME", "NEXIO_JAVA_HOME", "ANDROID_HOME", "ANDROID_NDK_HOME",
                     "DEVECO_CLI_HOME", "DEVECO_SDK_HOME", "OHOS_NDK_HOME"):
            print(name, os.getenv(name) or "未找到")
        for command in ("java -version", "rustc -V", "cargo ndk --version", "rustup target list --installed",
                        "cmake --version", "ninja --version", "fswatch --version"):
            try:
                run(*command.split())
            except FAIL as e:
                print(e)
                failed = True
    for platform in platforms:
        print(f"【{platform}】{action}")
        try:
            if action == "doctor":
                doctor(platform)
            if action == "open":
                open_app(platform)
            if action in ("restart", "stop"):
                stop(platform)
            if action in ("start", "restart"):
                start(platform)
            if action in ("run", "build"):
                build(platform, start(platform) if action == "run" else None)
        except FAIL as exc:
            print(f"【{platform}】失败 {exc}", file=sys.stderr)
            failed = True
    return int(failed)


def affected(path):
    parts = path.parts
    if not parts or any(p in {".git", ".idea", ".gradle", ".kotlin", "build", "target", "DerivedData",
            ".hvigor", "oh_modules", "node_modules", ".cxx", "xcuserdata", "Frameworks", ".preview",
            ".test", "__pycache__", ".DS_Store", "local.properties"} for p in parts):
        return ()
    s = path.as_posix()
    if (s.endswith(("~", ".swp", ".tmp", ".log", ".xcuserstate")) or
            s.startswith(("harmonyApp/entry/libs/", "ohos/third_party/compose_arkui_utils/lib/",
                          "ohos/third_party/compose_arkui_utils/skikobridge/lib/")) or
            "/rawfile/composeResources/" in s):
        return ()
    head = parts[0]
    if head == "androidApp":
        return ("android",)
    if head in ("harmonyApp", "ohos"):
        return ("harmony",)
    if head == "iosApp":
        return ("ios",)
    if head == "native":
        return ALL
    if head in ("gradle", "gradle.properties", "build.gradle.kts", "settings.gradle.kts"):
        return ("android", "ios")
    if head not in ("core", "ui-shared", "third_party"):
        return ()
    if "src" not in parts:
        return ("android", "ios") if path.suffix in (".kts", ".conf") else ()
    source = parts[parts.index("src")+1:][:1]
    if not source or source[0].endswith("Test") or source[0] == "jvmMain":
        return ()
    if source[0] in ("iosMain", "nativeMain", "nativeInterop"):
        return ("ios",)
    if source[0] in ("androidMain", "jvmShared"):
        return ("android",)
    if source[0] == "skikoMain":
        return ("ios",) if "softglass" in parts else ("harmony", "ios")
    if source[0] == "compottie":
        return ("android", "ios")
    return ALL


def watch(platforms):
    import selectors
    lock = (LOG / "watch.lock").open("a")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        raise RuntimeError("已有监听进程，请先退出它")
    monitor = sp.Popen(["fswatch", "-0", "-r", "-l", "0.3", "--event", "Created", "--event",
                        "Updated", "--event", "Removed", "--event", "Renamed", str(ROOT)],
                       stdout=sp.PIPE, start_new_session=True)
    poll = selectors.DefaultSelector()
    poll.register(monitor.stdout, selectors.EVENT_READ)
    pending, fragment, last, worker = set(), b"", 0, None
    print("监听中", *platforms, "按 Ctrl+C 结束")
    try:
        while True:
            if poll.select(0.2):
                buf = os.read(monitor.stdout.fileno(), 65536)
                require(buf, "fswatch 意外退出")
                paths = (fragment + buf).split(b"\0")
                fragment = paths.pop()
                for raw in paths:
                    path = Path(os.fsdecode(raw))
                    if ROOT not in path.parents or path.is_dir():
                        continue
                    changed = set(affected(path.relative_to(ROOT))).intersection(platforms)
                    if changed:
                        pending.update(changed)
                        last = time.monotonic()
            if worker and worker.poll() is not None:
                print("本轮更新失败，继续监听" if worker.returncode else "本轮更新完成")
                worker = None
            if pending and not worker and time.monotonic() - last >= 1.5:
                batch = [p for p in platforms if p in pending]
                print("合并变更，更新", *batch)
                worker = sp.Popen([sys.executable, "-Bu", __file__, "run", *batch], cwd=ROOT)
                pending.clear()
    finally:
        monitor.terminate()
        monitor.wait()
        poll.close()
        if worker and worker.poll() is None:
            worker.wait()
        lock.close()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("action", choices=["doctor", "open", "start", "stop", "restart", "build", "run", "watch"])
    parser.add_argument("platforms", nargs="*")
    args = parser.parse_args()
    selected = list(dict.fromkeys(args.platforms)) or ALL
    if set(selected).difference(ALL):
        parser.error("可选平台 android harmony ios")
    os.chdir(ROOT)
    LOG.mkdir(parents=True, exist_ok=True)
    os.environ["ORG_GRADLE_PROJECT_kotlin.daemon.jvmargs"] = "-Xmx1536m -XX:ActiveProcessorCount=3"
    os.environ["ORG_GRADLE_PROJECT_kotlin.native.jvmargs"] = "-Xmx3g"
    if args.action == "watch":
        return watch(selected)
    with (LOG / "operation.lock").open("a") as lock:
        if args.action != "doctor":
            fcntl.flock(lock, fcntl.LOCK_EX)
        return dispatch(args.action, selected)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        print("已停止")
        sys.exit(130)
    except FAIL as err:
        sys.exit(str(err))
