"""供 scripts/mac/*.sh 使用。仅依赖 macOS CLT 的 Python 3 标准库。"""
import argparse
from contextlib import ExitStack, contextmanager
import signal
import socket
from urllib.parse import urlsplit
import hotreload
import fcntl
import json
import os
from pathlib import Path
import re
import shutil
import subprocess as sp
import sys
import time
from zipfile import BadZipFile, ZipFile

ROOT = Path(__file__).resolve().parents[2]
LOG = Path(os.environ.get("XZ_LOG_DIR", Path.home() / "Library/Logs/xzitpocket"))
AVD = "XzitPocket_Android"
HVD = "XzitPocket_Harmony"
BASE_ID = "live.xuda.xzitpocket"
APP = BASE_ID + ".flutter"
ALL = ("android", "harmony", "ios")
HCLI = Path(os.getenv("DEVECO_CLI_HOME", "/Applications/DevEco-Studio.app/Contents"))
EMU = HCLI / "tools/emulator/Emulator"
FAIL = (RuntimeError, OSError, sp.SubprocessError, ValueError, KeyError, BadZipFile)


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
        headless = ("-no-window", "-no-audio") if os.getenv("XZ_HEADLESS") else ()
        child = launch("avd.log", emu, "-avd", AVD, "-gpu", "host", "-no-boot-anim",
                       "-cores", "2", "-memory", "2560", "-port", port, *headless)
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
        if version >= (15, 0):
            phones.extend((version, d) for d in items if d["name"].startswith(("iPhone", "iPad")))
    phones.sort(key=lambda p: (p[1]["name"] == "iPhone 17e", p[0]), reverse=True)
    for _, d in phones:
        if os.getenv("XZ_IOS_UDID", d["udid"]) == d["udid"]:
            return d
    raise RuntimeError("找不到 iOS 15+ iPhone / iPad，请检查 simctl list devices")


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


def harmony_target(device):
    if str(device.get("isRunning")).lower() != "true":
        return None
    # macOS Emulator 26.0.1 默认端口在 -details 中显示为 notset。
    port = str(device.get("hw.hdc.port") or "notset")
    if port == "notset":
        port = "5555"
    require(port.isdecimal(), f"无法识别 HDC 端口 {port}")
    return "127.0.0.1:" + port


def harmony_start():
    d = harmony_device()
    child = None
    if str(d.get("isRunning")).lower() != "true":
        # Restoring a snapshot can leave hdc shell responsive but block HAP
        # transfers. A cold boot preserves the emulator's apps and user data.
        # DevEco 26 can start HDC without completing system boot in -noWindow.
        child = launch("hvd.log", EMU, "-start", HVD, "-bootMode", "coldboot")

    target = harmony_target(d)

    def connect():
        # The transport is sometimes registered before the OS answers shell
        # commands. A single probe must not consume the whole boot budget.
        try:
            return probe()
        except sp.TimeoutExpired:
            return None

    def probe():
        nonlocal target
        # Listing DevEco devices spins up another Emulator process each time.
        target = target or harmony_target(harmony_device())
        if target is None:
            return
        if target not in read("hdc", "list", "targets", optional=True).splitlines():
            read("hdc", "tconn", target, optional=True)
            return
        hdc = ("hdc", "-t", target, "shell")
        if (read(*hdc, "param", "get", "bootevent.boot.completed", optional=True) == "true"
                and re.search(r"^ID:\s*\d+:|^bundle", read(*hdc, "bm", "dump", "-a", optional=True),
                              re.MULTILINE | re.IGNORECASE)):
            return target
    return wait_for(connect, f"等待鸿蒙模拟器与包管理器，请检查是否已创建 {HVD}",
                    seconds=480, child=child)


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


def launch_harmony(serial, bundle):
    # The emulator can switch its display off during a long compilation. Only
    # wake the configured local emulator. Swipe only on its locked-screen error.
    require(serial and serial == harmony_target(harmony_device()), f"找不到 {HVD} {serial}")
    shell = ("hdc", "-t", serial, "shell")
    command = (*shell, "aa", "start", "-a", "EntryAbility", "-b", bundle, "-m", "entry")
    read(*shell, "power-shell", "wakeup", timeout=60)
    result = read(*command, timeout=60)
    if "10106102" in result:
        read(*shell, "uitest", "uiInput", "swipe", "340", "1194", "340", "340", "800", timeout=60)
        time.sleep(1)
        result = read(*command, timeout=60)
    require("start ability successfully" in result.lower(), result)


def open_app(platform, serial=None):
    """只将已安装的应用带回前台，不触发编译和覆盖安装。"""
    serial = serial or start(platform)
    if platform == "android":
        out = read("adb", "-s", serial, "shell", "am", "start", "-W", "-n",
                   APP + "/" + BASE_ID + ".MainActivity", timeout=60)
        require("Status: ok" in out, out)
    elif platform == "harmony":
        launch_harmony(serial, BASE_ID if signing_file().is_file() else APP)
    else:
        run("xcrun", "simctl", "launch", serial, APP)
    print(platform, "已请求打开Nexio课程表")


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


def flutter_sdk(platform, release=False):
    base = Path(os.environ['OH_FLUTTER_ROOT' if platform == 'harmony' else 'FLUTTER_ROOT'])
    if platform == 'harmony' and release:
        # Some Flutter OH releases ship an Intel-only macOS AOT compiler.
        # An optional local host SDK must use exactly the same engine.
        alternate = os.getenv('XZ_OH_RELEASE_ROOT')
        if alternate:
            sdk = Path(alternate)
            version = 'bin/internal/engine.ohos.version'
            require((sdk/version).read_bytes() == (base/version).read_bytes(),
                    '鸿蒙发布工具与调试 SDK 引擎版本不一致')
            return sdk
    return base


def signing_file(release=False):
    env = 'XZ_HARMONY_RELEASE_SIGNING' if release else 'XZ_HARMONY_SIGNING'
    if env in os.environ:
        return Path(os.environ[env])
    name = 'harmony-release.json' if release else 'harmony-debug.json'
    local = ROOT / 'signing' / 'harmony' / name
    if local.is_file():
        return local
    # Keep supporting signing files made outside this checkout.
    return Path.home() / '.config' / 'xzitpocket' / name


def stage_sources(name, files, exclude):
    stage = ROOT / 'build' / name
    stage.mkdir(parents=True, exist_ok=True)
    for name in ('pubspec.yaml', 'analysis_options.yaml', 'LICENSE', 'assets', 'lib', *files):
        src, dst = ROOT / name, stage / name
        if src.is_dir():
            dst.mkdir(exist_ok=True)
            run('rsync', '-a', '--delete', *['--exclude='+s for s in exclude],
                str(src)+'/', str(dst)+'/')
        else:
            run('cp', '-p', src, dst)
    return stage


def remove_test_plugin(platform, stage):
    # iOS and Flutter OH can register development plugins in production.
    # Only change the staging manifest, after the locked graph is cached.
    if re.search(r'(?m)^  integration_test:', (stage/'pubspec.yaml').read_text()):
        flutter(platform, 'pub', 'remove', 'integration_test', '--offline', cwd=stage, release=True)


def stage_apple_release():
    # Flutter #163874 still registers iOS test plugins in Release. Resolve a
    # copy with pub itself, keeping the developer's project and lock intact.
    stage = stage_sources('flutter-ios-release', ('ios', 'pubspec.lock'), [
        'Pods', '.symlinks', 'xcuserdata', 'DerivedData', '*.mobileprovision',
        '*.p12', '*.cer', 'Flutter/ephemeral', 'Flutter/Generated.xcconfig',
        'Flutter/flutter_export_environment.sh', 'Runner/GeneratedPluginRegistrant.*',
    ])
    remove_test_plugin('ios', stage)
    return stage


def stage_harmony(release=False):
    # Keep generated plugin metadata separate for the two Flutter SDKs.
    name = 'flutter-ohos-release' if release else 'flutter-ohos'
    stage = stage_sources(name, ('ohos',) if release else ('ohos', 'test'), [
        '.hvigor', '.idea', 'oh_modules', 'build', '.cxx', 'local.properties',
        '*.p12', '*.cer', '*.p7b', 'flutter_assets', 'rawfile', 'entry/src/main/ets/plugins',
    ])
    # The Harmony SDK pins a different set of Flutter dependencies. Seed
    # every staging directory with its own reproducible graph, even offline.
    shutil.copyfile(ROOT / 'scripts/mac/pubspec-ohos.lock', stage / 'pubspec.lock')
    config = signing_file(release)
    if not config.is_file() and not release:
        bundle = stage / 'ohos/AppScope/app.json5'
        app = json.loads(bundle.read_text())
        app['app']['bundleName'] = APP
        bundle.write_text(json.dumps(app, ensure_ascii=False))
    if os.getenv('XZ_HARMONY_REMINDER_AGENT') == '1':
        require(config.is_file(), '代理提醒需要已取得该权限的签名配置')
        module = stage / 'ohos/entry/src/main/module.json5'
        data = json.loads(module.read_text())
        data['module']['requestPermissions'].append({'name': 'ohos.permission.PUBLISH_AGENT_REMINDER'})
        module.write_text(json.dumps(data, ensure_ascii=False))
    if os.getenv('XZ_HARMONY_TRANSPARENT_CARDS') == '1':
        require(config.is_file(), '透明卡片背板需要已取得该能力的签名配置')
        profile = stage / 'ohos/entry/src/main/resources/base/profile/form_config.json'
        data = json.loads(profile.read_text())
        for form in data['forms']:
            form['transparencyEnabled'] = True
        profile.write_text(json.dumps(data, ensure_ascii=False))
    return stage


@contextmanager
def harmony_signing(stage, release):
    """Keep signing material out of source, tests, and completed builds."""
    config = signing_file(release)
    if not config.is_file():
        yield False
        return
    file = stage / 'ohos/build-profile.json5'
    original = file.read_bytes()
    profile = json.loads(re.sub(r',(\s*[}\]])', r'\1', original.decode()))
    signing = json.loads(config.read_text())
    profile['app']['signingConfigs'] = [signing]
    profile['app']['products'][0]['signingConfig'] = signing['name']
    file.chmod(0o600)
    try:
        file.write_text(json.dumps(profile, ensure_ascii=False))
        yield True
    finally:
        file.write_bytes(original)


def flutter(platform, *args, cwd=ROOT, release=False):
    sdk = flutter_sdk(platform, release)
    env = dict(os.environ, FLUTTER_ROOT=str(sdk), PATH=str(sdk/'bin')+':'+os.environ['PATH'])
    require((sdk/'bin/flutter').is_file(), f'缺少 Flutter SDK {sdk}')
    command = (sdk/'bin/flutter', *args)
    if args != ('pub', 'get'):
        return run(*command, cwd=cwd, env=env)
    # Recreate generated files from the exact locked graph without waiting
    # for the registry on each build. A first checkout, incomplete cache or
    # changed manifest still uses normal pub get and surfaces any errors.
    if (cwd / 'pubspec.lock').is_file():
        try:
            return run(*command, '--offline', '--enforce-lockfile', cwd=cwd,
                       env=env, capture_output=True)
        except sp.CalledProcessError:
            print('本地缓存无法还原锁定依赖，尝试在线解析')
    # Pub reports transient registry/Git failures as EX_UNAVAILABLE. Keep
    # the retry local to this child process and keep TLS checks enabled.
    for attempt in range(2):
        try:
            return run(*command, cwd=cwd, env=env)
        except sp.CalledProcessError as error:
            if error.returncode != 69:
                raise
        if attempt == 0:
            print('依赖服务暂不可用，切换 Git HTTP/1.1 重试')
            index = int(env.get('GIT_CONFIG_COUNT', '0'))
            env = {**env, 'GIT_CONFIG_COUNT': str(index + 1),
                   f'GIT_CONFIG_KEY_{index}': 'http.version',
                   f'GIT_CONFIG_VALUE_{index}': 'HTTP/1.1'}
    print('依赖服务仍不可用，按项目依赖约束检查本机缓存')
    run(*command, '--offline', cwd=cwd, env=env)


def build(platform, *, release=False, run_app=False, compact=False):
    # Gradle and Hvigor both mutate intermediate trees.
    with (LOG / f'{platform}.lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        product = compile_app(platform, release, compact=compact)
        if run_app:
            # Avoid running both the compiler and a cold emulator at once.
            serial = start(platform)
            if platform == 'harmony':
                msg = read('hdc', '-t', serial, 'install', '-r', product, timeout=120)
                require('install bundle successfully' in msg.lower(), msg)
            elif platform == 'android':
                run('adb', '-s', serial, 'install', '-r', product)
            else:
                run('xcrun', 'simctl', 'install', serial, product)
            open_app(platform, serial)
            return serial


def verify_release_hap(product):
    # Check compiled Ark bytecode. An old Hvigor cache can outlive a corrected
    # registrant, including when switching a project from debug to release.
    with ZipFile(product) as bundle:
        bytecode = bundle.read('ets/modules.abc')
        require(b'IntegrationTestPlugin' not in bytecode and
                b'plugins.flutter.io/integration_test' not in bytecode,
                '鸿蒙发布包包含集成测试插件，请检查发布构建目录')


def compile_app(platform, release=False, *, compact=False):
    mode = '--release' if release else '--debug'
    # With --no-pub Flutter skips generating the release registrant and can
    # leave the test-only IntegrationTestPlugin in the Android/iOS app.
    plugins = '--pub' if release else '--no-pub'
    # Archive these alongside each release for offline flutter symbolize.
    symbols = ROOT / 'build' / 'symbols' / platform
    symbol_args = [f'--split-debug-info={symbols}'] if release else []
    if platform == 'harmony':
        stage = stage_harmony(release)
        flutter(platform, 'pub', 'get', cwd=stage, release=release)
        if release:
            remove_test_plugin(platform, stage)
        with harmony_signing(stage, release) as signed:
            flutter(platform, 'build', 'hap', mode, '--no-pub', *symbol_args,
                    '--codesign' if signed else '--no-codesign', cwd=stage, release=release)
        output = stage/'ohos/entry/build/default/outputs/default'
        suffix = 'signed' if signed else 'unsigned'
        product = output / f'entry-default-{suffix}.hap'
        require(product.is_file(), f'HAP 未生成，请检查 {product}')
        if release:
            verify_release_hap(product)
        # Keep debug and release outputs separate when running both in turn.
        hap = ROOT/'build/ohos'/mode[2:]/product.name
        hap.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(product, hap)
        print('HAP', hap)
        return hap
    elif platform == 'android':
        flutter(platform, 'pub', 'get')
        output = ROOT/'build/app/outputs/flutter-apk'
        if release:
            # Keep the universal APK for sideloading. Distribute a single
            # matching ABI so a phone only downloads one Flutter engine.
            args = ['build', 'apk', mode, plugins]
            if compact:
                args.append('--android-project-arg=xzCompactApk=true')
                symbols /= 'compact'
            flutter(platform, *args, f'--split-debug-info={symbols}/universal')
            flutter(platform, *args, '--split-per-abi', f'--split-debug-info={symbols}/abi')
            if compact:
                # Flutter reuses the same filenames on the next standard build.
                saved = ROOT/'build/android/compact'
                saved.mkdir(parents=True, exist_ok=True)
                for abi in ('', 'arm64-v8a-', 'armeabi-v7a-', 'x86_64-'):
                    shutil.copy2(output/f'app-{abi}release.apk', saved)
                output = saved
            print('APK', output)
        else:
            flutter(platform, 'build', 'apk', mode, plugins, '--target-platform=android-arm64')
        return output/f'app-{mode[2:]}.apk'
    else:
        flutter(platform, 'pub', 'get')
        stage = stage_apple_release() if release else ROOT
        flutter(platform, 'build', 'ios', mode, plugins, *symbol_args,
                '--no-codesign' if release else '--simulator',
                cwd=stage)
        if release:
            app = Path('build/ios/iphoneos/Runner.app')
            require((stage/app/'Runner').is_file(), f'Runner.app 未生成，请检查 {stage/app}')
            (ROOT/app).mkdir(parents=True, exist_ok=True)
            run('rsync', '-a', '--delete', str(stage/app)+'/', str(ROOT/app)+'/')
            return ROOT/app
        return ROOT/'build/ios/iphonesimulator/Runner.app'


def sync_harmony_sources():
    for name in ('assets', 'lib'):
        run('rsync', '-a', '--delete', str(ROOT/name)+'/',
            str(ROOT/'build/flutter-ohos'/name)+'/')


def harmony_attach(serial):
    """Flutter OH run requires a signature. Attach to our installed debug HAP."""
    hdc = ('hdc', '-t', serial)
    bundle = BASE_ID if signing_file().is_file() else APP

    def discover():
        pid = read(*hdc, 'shell', 'pidof', bundle, optional=True).strip()
        if not pid.isdecimal():
            return None
        log = read(*hdc, 'shell', 'hilog', '-x', '-P', pid, optional=True)
        matches = re.findall(r'The Dart VM service is listening on (http://127\.0\.0\.1:\d+/\S+)', log)
        return matches[-1] if matches else None

    uri = wait_for(discover, '等待鸿蒙应用 Dart VM', 45)
    with socket.socket() as listener:
        listener.bind(('127.0.0.1', 0))
        port = listener.getsockname()[1]
    local, remote = f'tcp:{port}', f'tcp:{urlsplit(uri).port}'
    # attach uses a random HDC forwarding rule when DDS takes over the
    # requested port. Create one exact rule and give DDS its own port.
    result = read(*hdc, 'fport', local, remote)
    require('OK' in result, f'HDC 端口转发失败 {result}')

    def cleanup():
        rule = f'{local} {remote}'
        if rule in read(*hdc, 'fport', 'ls', optional=True):
            read(*hdc, 'fport', 'rm', local, remote, optional=True)

    return ['attach', '--debug-url', uri, f'--host-vmservice-port={port}', '--dds-port=0'], cleanup


def debug_session(platform):
    sdk = flutter_sdk(platform)
    env = dict(os.environ, FLUTTER_ROOT=str(sdk), PATH=str(sdk/'bin')+':'+os.environ['PATH'])
    cwd = ROOT
    cleanup = None
    if platform == 'harmony':
        device = build(platform, run_app=True)
        cwd = ROOT/'build/flutter-ohos'
        args, cleanup = harmony_attach(device)
    else:
        device = start(platform)
        args = ['run','--debug']
    command = [sdk/'bin/flutter', *args, '--machine','-d',device]
    try:
        return hotreload.DebugSession(platform, command, cwd, env, cleanup)
    except BaseException:
        if cleanup:
            cleanup()
        raise


def watch(platforms):
    with ExitStack() as locks:
        for name in platforms:
            lock = locks.enter_context((LOG/f'watch-{name}.lock').open('a'))
            try:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                raise RuntimeError(f'{name} 已有脚本在监听') from None
        hotreload.watch(ROOT, platforms, debug_session, sync_harmony_sources)


def test(platforms, native=False):
    run(sys.executable, '-B', '-m', 'unittest', 'discover', '-s', ROOT/'scripts/mac')
    if any(p != 'harmony' for p in platforms):
        flutter('android', 'pub', 'get')
        flutter('android', 'analyze', '--no-pub')
        flutter('android', 'test', '--no-pub', '-r', 'expanded')
    if 'android' in platforms:
        # Flutter supplies gradlew and the wrapper JAR on a fresh checkout.
        # Config-only also resets generated paths after integration tests.
        flutter('android', 'build', 'apk', '--debug', '--target-platform', 'android-arm64',
                '--config-only', '--no-pub')
        run('./gradlew', '-Ptarget-platform=android-arm64', ':app:testDebugUnitTest', cwd=ROOT/'android')
    if 'ios' in platforms and native:
        destination = 'platform=iOS Simulator,id=' + iphone()['udid']
        flutter('ios', 'build', 'ios', '--debug', '--simulator', '--config-only', '--no-pub')
        run('xcodebuild', 'test', '-workspace', 'Runner.xcworkspace', '-scheme', 'Runner',
            '-configuration', 'Debug', '-destination', destination, '-only-testing:RunnerTests',
            '-parallel-testing-enabled', 'NO', '-derivedDataPath', ROOT/'build/ios-tests', cwd=ROOT/'ios')
    if 'harmony' in platforms:
        stage = stage_harmony()
        flutter('harmony', 'pub', 'get', cwd=stage)
        flutter('harmony', 'analyze', '--no-pub','lib','test',cwd=stage)
        flutter('harmony', 'test', '--no-pub', '-r', 'expanded', cwd=stage)


def interrupted(signum, frame):
    raise KeyboardInterrupt()


def main():
    parser = argparse.ArgumentParser(description='Nexio课程表 Flutter 开发工具')
    parser.add_argument('action', choices=['doctor','start','stop','restart','open','build','run','watch','test'])
    parser.add_argument('platforms', nargs='*', metavar='android|ios|harmony')
    parser.add_argument('--release', action='store_true', help='构建发布包，iOS 不签名')
    parser.add_argument('--compact', action='store_true',
                        help='压缩 Android 发布 APK 的原生库，减少下载量，安装后占用更多空间')
    parser.add_argument('--integration', action='store_true', help='使用独立测试包运行模拟器集成测试')
    parser.add_argument('--native', action='store_true', help='额外运行 iOS 模拟器 XCTest')
    args = parser.parse_intermixed_args()
    action = args.action
    platforms = list(dict.fromkeys(args.platforms or ALL))
    LOG.mkdir(parents=True, exist_ok=True)
    if not set(platforms).issubset(ALL):
        parser.error('平台参数仅可使用 android、ios、harmony')
    if args.release and action != 'build':
        parser.error('--release 只适用于 build.sh')
    if args.compact and (not args.release or platforms != ['android']):
        parser.error('--compact 只适用于 build.sh android --release')
    if (args.native or args.integration) and action != 'test':
        parser.error('--native 和 --integration 只适用于 test.sh')
    if action == 'test':
        if not args.integration or args.native:
            test(platforms, native=args.native)
        if args.integration:
            import device_tests
            device_tests.run(platforms)
        return 0
    if action == 'watch':
        watch(platforms)
        return 0
    results = []
    checked = set()
    for platform in platforms:
        print(f'【{platform}】{action}')
        try:
            if action == 'doctor':
                if flutter_sdk(platform) not in checked:
                    flutter(platform, 'doctor', '-v')
                    checked.add(flutter_sdk(platform))
                if platform == 'android':
                    require(AVD in read('emulator','-list-avds').splitlines(), f'找不到 {AVD}')
                elif platform == 'ios':
                    print(iphone()['name'])
                else:
                    print(harmony_device().get('name', HVD))
            if action in ('restart', 'stop'):
                stop(platform)
            if action in ('restart', 'start'):
                start(platform)
            if action == 'open':
                open_app(platform)
            if action in ('build', 'run'):
                build(platform, release=args.release, run_app=action == 'run', compact=args.compact)
        except FAIL as e:
            print(f'{platform} 失败 {e}', file=sys.stderr)
            results.append(platform)
    return int(bool(results))


if __name__ == '__main__':
    signal.signal(signal.SIGTERM, interrupted)
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(130)
    except FAIL as e:
        print(f'运行失败 {e}', file=sys.stderr)
        sys.exit(1)
