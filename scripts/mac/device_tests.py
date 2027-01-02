"""Run on the named emulators using a separate installation and sandbox."""
import fcntl
import json
import os
import re
import shutil
from zipfile import ZipFile

import dev

BUNDLE = dev.BASE_ID + '.verification'
ENTRY = 'integration_test/device_suite.dart'


def replace_once(path, old, new):
    data = path.read_text()
    dev.require(data.count(old) == 1, f'无法确定测试包名 {path}')
    path.write_text(data.replace(old, new))


def stage_android(app):
    # Flutter starts the built APK but resolves the package to stop and
    # uninstall from the source namespace. A debug suffix alone misses that.
    gradle = app / 'build.gradle.kts'
    for field in ('namespace', 'applicationId'):
        replace_once(gradle, f'{field} = "{dev.BASE_ID}"', f'{field} = "{BUNDLE}"')
    replace_once(gradle, 'applicationIdSuffix = ".flutter"', '')

    # Relative manifest entries and generated resources follow the namespace.
    # Keep wire names such as MethodChannel identifiers unchanged.
    package = re.compile(r'^(package|import) ' + re.escape(dev.BASE_ID) + r'\b', re.M)
    for path in (app / 'src').rglob('*.kt'):
        path.write_text(package.sub(r'\1 ' + BUNDLE, path.read_text()))


def stage(platform):
    host = 'ohos' if platform == 'harmony' else platform
    directory = dev.stage_sources('integration-' + host, (host, 'integration_test'), [
        '.gradle', '.hvigor', '.kotlin', '.idea', 'oh_modules', 'build', '.cxx',
        'local.properties', '*.p12', '*.cer', '*.jks', '*.keystore', 'key.properties',
        'flutter_assets', 'rawfile', 'entry/src/main/ets/plugins', 'Pods', '.symlinks',
        'xcuserdata', 'DerivedData', '*.mobileprovision', 'Flutter/ephemeral',
        'Flutter/Generated.xcconfig', 'Flutter/flutter_export_environment.sh',
        'Runner/GeneratedPluginRegistrant.*',
    ])
    lock = 'scripts/mac/pubspec-ohos.lock' if host == 'ohos' else 'pubspec.lock'
    shutil.copyfile(dev.ROOT / lock, directory / 'pubspec.lock')
    if host == 'ohos':
        path = directory / 'ohos/AppScope/app.json5'
        config = json.loads(path.read_text())
        config['app']['bundleName'] = BUNDLE
        path.write_text(json.dumps(config, ensure_ascii=False))
    elif host == 'ios':
        path = directory / 'ios/Runner.xcodeproj/project.pbxproj'
        text = path.read_text()
        dev.require(f'PRODUCT_BUNDLE_IDENTIFIER = {dev.APP};' in text, '未找到 iOS 调试标识')
        path.write_text(text.replace(dev.APP, BUNDLE))
    else:
        stage_android(directory / 'android/app')
    tests = sorted((directory / 'integration_test').glob('*_test.dart'))
    dev.require(tests, '没有找到设备测试')
    imports = [f"import '{path.name}' as suite{i};" for i, path in enumerate(tests)]
    calls = [f'  suite{i}.main();' for i in range(len(tests))]
    (directory / ENTRY).write_text('\n'.join(imports + ['void main() {'] + calls + ['}', '']))
    return directory


def android_result(output):
    # JUnit includes unmet assumptions in its "OK" total. AndroidJUnitRunner
    # reports them separately (-4), like ignored tests (-3).
    codes = re.findall(r'^INSTRUMENTATION_STATUS_CODE: (-?\d+)$', output, re.M)
    passed = codes.count('0')
    skipped = codes.count('-3') + codes.count('-4')
    ok = re.search(r'^OK \((\d+) tests?\)$', output, re.M)
    if not ok or not passed or passed + codes.count('-4') != int(ok[1]):
        raise RuntimeError('Android 原生设备测试结果不完整或未通过\n' + output)
    return f'Android 原生设备测试通过 {passed} 项，跳过 {skipped} 项'


def android_instrumentation(directory, serial):
    """Use uniquely named local calendar events and temporary notifications."""
    dev.require(re.fullmatch('emulator-[0-9]+', serial), '仅在 Android 模拟器上运行设备测试')
    adb = ('adb', '-s', serial)
    dev.run('./gradlew', '-Ptarget-platform=android-arm64', ':app:assembleDebug',
            ':app:assembleDebugAndroidTest', cwd=directory / 'android')
    apk = directory / 'build/app/outputs/apk'
    try:
        for file in ('debug/app-debug.apk', 'androidTest/debug/app-debug-androidTest.apk'):
            dev.run(*adb, 'install', '-t', '-r', apk / file)
        grants = ['READ_CALENDAR', 'WRITE_CALENDAR']
        if int(dev.read(*adb, 'shell', 'getprop', 'ro.build.version.sdk')) >= 33:
            grants.append('POST_NOTIFICATIONS')
        for permission in grants:
            dev.run(*adb, 'shell', 'pm', 'grant', BUNDLE, 'android.permission.' + permission)
        output = dev.read(*adb, 'shell', 'am', 'instrument', '-w', '-r',
                          BUNDLE + '.test/androidx.test.runner.AndroidJUnitRunner', timeout=150)
        print(android_result(output))
    finally:
        for name in (BUNDLE + '.test', BUNDLE):
            dev.read(*adb, 'uninstall', name, optional=True)


def harmony_result(log):
    # hilog truncates long process names on the left. The PID has already
    # been obtained from the full bundle name on this emulator.
    suffix = '.' + BUNDLE.split('.', 2)[-1] + '/'
    lines = [s.partition('flutter settings log message: ')[-1] for s in log.splitlines()
             if suffix in s and 'flutter settings log message: ' in s]
    report = '\n'.join(lines)
    if 'Some tests failed' in report or 'No tests ran' in report:
        raise RuntimeError(report[-4500:])
    if re.search(r'\+\d+: All tests passed!', report):
        return report


def harmony_suite(directory):
    # DevEco's emulator accepts unsigned HAPs. No personal keys are required.
    dev.flutter('harmony', 'build', 'hap', '--debug', '--no-pub', '--no-codesign',
                '--target', ENTRY, cwd=directory)
    sdk = dev.flutter_sdk('harmony')
    env = dict(os.environ, FLUTTER_ROOT=str(sdk), PATH=str(sdk/'bin')+':'+os.environ['PATH'])
    dev.run(dev.HCLI/'tools/hvigor/bin/hvigorw', '--mode', 'module',
            '-p', 'product=default', '-p', 'module=entry@ohosTest', '-p', 'buildMode=debug',
            '-p', 'FLUTTER_TARGET='+ENTRY, '-p', 'TARGET_PLATFORM=ohos-arm64',
            'assembleHap', '--no-daemon', cwd=directory/'ohos', env=env)
    outputs = directory/'ohos/entry/build/default/outputs'
    run_harmony_test_package(directory/'build/ohos/hap/entry-default-unsigned.hap',
                             outputs/'ohosTest/entry-ohosTest-unsigned.hap')


def hypium_result(log):
    # aa can exit successfully even when a test failed or none was collected.
    result = re.search(r'Tests run: (\d+), Failure: (\d+), Error: (\d+), Pass: (\d+), Ignore: (\d+)', log)
    if result and re.search(r'^TestFinished-ResultCode: 0\s*$', log, re.MULTILINE):
        total, failed, errors, passed, ignored = map(int, result.groups())
        if total > 0 and passed == total and not (failed or errors or ignored):
            return result.group()
    raise RuntimeError('鸿蒙原生测试未通过\n' + log[-4500:])


def run_harmony_test_package(hap, tests):
    # Validate both artifacts before installing them or starting a device.
    for file, module in [(hap, 'entry'), (tests, 'entry_test')]:
        with ZipFile(file) as bundle:
            config = json.loads(bundle.read('module.json'))
            dev.require(config['app']['bundleName'] == BUNDLE, '测试包标识不匹配')
            dev.require(config['module']['name'] == module, '测试模块标识不匹配')
    serial = dev.start('harmony')
    hdc = ('hdc', '-t', serial)
    result = dev.read(*hdc, 'install', '-r', hap, tests, timeout=120)
    dev.require('install bundle successfully' in result.lower(), result)
    try:
        dev.launch_harmony(serial, BUNDLE)
        pid = None

        def completed():
            nonlocal pid
            current = dev.read(*hdc, 'shell', 'pidof', BUNDLE, optional=True)
            if not pid and current.isdecimal():
                pid = current
            if pid:
                report = harmony_result(dev.read(*hdc, 'shell', 'hilog', '-x', '-P', pid))
                dev.require(report or current == pid, f'鸿蒙测试进程 {pid} 已退出')
                return report

        print(dev.wait_for(completed, '等待鸿蒙设备测试结果', seconds=240))
        dev.read(*hdc, 'shell', 'aa', 'force-stop', BUNDLE)
        result = dev.read(*hdc, 'shell', 'aa', 'test', '-b', BUNDLE, '-m', 'entry_test',
                          '-s', 'unittest', 'OpenHarmonyTestRunner', '-w', '30', timeout=75)
        print('Hypium', hypium_result(result))
    finally:
        dev.run(*hdc, 'uninstall', BUNDLE)


def run(platforms):
    for platform in platforms:
        with (dev.LOG / f'{platform}.lock').open('a') as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            directory = stage(platform)
            dev.flutter(platform, 'pub', 'get', cwd=directory)
            if platform == 'harmony':
                harmony_suite(directory)
            else:
                serial = dev.start(platform)
                dev.flutter(platform, 'test', '--no-pub', '-r', 'expanded', '-d', serial,
                            ENTRY, cwd=directory)
                if platform == 'android':
                    android_instrumentation(directory, serial)
