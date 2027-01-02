"""Host-only checks. Never start a simulator or open a user's signing files."""
from contextlib import redirect_stdout
import io
import json
import os
from pathlib import Path
import sys
from tempfile import TemporaryDirectory
from unittest import TestCase
from zipfile import ZipFile
from unittest.mock import Mock, patch

import dev
import device_tests
import hotreload


class Files(TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)

    def test_mobile_suites_do_not_share_the_app_bundle_or_signing_data(self):
        for path in ('pubspec.yaml','pubspec.lock','analysis_options.yaml','LICENSE',
                     'scripts/mac/pubspec-ohos.lock','lib/main.dart','assets/art',
                     'integration_test/z_test.dart','integration_test/a_test.dart',
                     'ohos/local.properties','android/key.properties','ios/key.p12'):
            self.put(path)
        self.put('ohos/AppScope/app.json5', json.dumps({'app':{'bundleName':dev.BASE_ID}}))
        gradle = 'android/app/build.gradle.kts'
        self.put(gradle, f'namespace = "{dev.BASE_ID}"\napplicationId = "{dev.BASE_ID}"\n'
                         'debug { applicationIdSuffix = ".flutter" }')
        kotlin = 'android/app/src/main/kotlin/MainActivity.kt'
        self.put(kotlin, f'package {dev.BASE_ID}\nimport {dev.BASE_ID}.wearable.BandLink\n'
                         f'val channel = "{dev.BASE_ID}/device"')
        pbx='ios/Runner.xcodeproj/project.pbxproj'
        self.put(pbx, f'PRODUCT_BUNDLE_IDENTIFIER = {dev.APP}; group.{dev.APP}')
        with patch.object(dev,'ROOT',self.root), redirect_stdout(io.StringIO()):
            a,h,i=[device_tests.stage(p) for p in dev.ALL]
        build = (a/gradle).read_text()
        self.assertIn(f'namespace = "{device_tests.BUNDLE}"', build)
        self.assertIn(f'applicationId = "{device_tests.BUNDLE}"', build)
        self.assertNotIn('applicationIdSuffix', build)
        staged = (a/kotlin).read_text()
        self.assertIn(f'package {device_tests.BUNDLE}\n', staged)
        self.assertIn(f'import {device_tests.BUNDLE}.wearable.BandLink', staged)
        self.assertIn(f'"{dev.BASE_ID}/device"', staged)
        self.assertNotIn(device_tests.BUNDLE, (self.root/kotlin).read_text())
        self.assertIn(device_tests.BUNDLE,(h/'ohos/AppScope/app.json5').read_text())
        self.assertIn('group.'+device_tests.BUNDLE,(i/pbx).read_text())
        self.assertIn(dev.APP,(self.root/pbx).read_text())
        for directory,path in ((a,'android/key.properties'),(h,'ohos/local.properties'),(i,'ios/key.p12')):
            self.assertFalse((directory/path).exists())
            entry = (directory/device_tests.ENTRY).read_text()
            self.assertEqual(entry.count('.main();'), 2)
            self.assertLess(entry.index('a_test'), entry.index('z_test'))

    def test_harmony_checks_only_the_current_test_app(self):
        line='123 '+device_tests.BUNDLE+'/Flutter: flutter settings log message: 00:01 +2: '
        success=line+'All tests passed!'
        self.assertIsNone(device_tests.harmony_result(success.replace(device_tests.BUNDLE,dev.APP)))
        self.assertIsNone(device_tests.harmony_result(line+'Still running'))
        self.assertIn('All tests passed',device_tests.harmony_result(success))
        self.assertIn('All tests passed',device_tests.harmony_result(success.replace('live.xuda','e.xuda')))
        with self.assertRaises(RuntimeError):
            device_tests.harmony_result(line+'Some tests failed.')

    def test_harmony_rejects_a_stale_app_before_start_or_install(self):
        with TemporaryDirectory() as directory, patch.object(dev, 'start') as start:
            hap = Path(directory) / 'verification.hap'
            with ZipFile(hap, 'w') as package:
                package.writestr('module.json', json.dumps({
                    'app': {'bundleName': dev.APP}, 'comment': device_tests.BUNDLE}))
            with self.assertRaisesRegex(RuntimeError, '测试包标识不匹配'):
                device_tests.run_harmony_test_package(hap, hap)
            start.assert_not_called()

    def test_hypium_requires_a_complete_nonempty_pass(self):
        done = 'OHOS_REPORT_RESULT: stream=Tests run: 8, Failure: 0, Error: 0, Pass: 8, Ignore: 0'
        success = done+'\nTestFinished-ResultCode: 0\n'
        self.assertIn('Pass: 8', device_tests.hypium_result(success))
        for incomplete in ('', done, success.replace('8', '0'), success.replace('Pass: 8', 'Pass: 7'),
                           success.replace('Failure: 0', 'Failure: 1'),
                           success.replace('ResultCode: 0', 'ResultCode: 1')):
            with self.assertRaises(RuntimeError):
                device_tests.hypium_result(incomplete)

    def test_android_verification_rejects_a_physical_device(self):
        with self.assertRaises(RuntimeError):
            device_tests.android_instrumentation(self.root,'device-5555')

    def test_android_counts_completed_tests_separately_from_skips(self):
        def status(code):
            return f'INSTRUMENTATION_STATUS_CODE: {code}\n'

        partial = status(1) + status(0) + status(-3) + status(1) + status(-4)
        result = device_tests.android_result(partial + 'OK (2 tests)\n')
        self.assertIn('通过 1 项', result)
        self.assertIn('跳过 2 项', result)
        for output in (status(1), status(0) + status(-2) + 'FAILURES!!!',
                       status(-4) + 'OK (1 test)', status(0) + 'OK (2 tests)'):
            with self.assertRaises(RuntimeError):
                device_tests.android_result(output)

    def test_network_retry_preserves_git_config_then_uses_pinned_cache(self):
        self.put('bin/flutter')
        offline = dev.sp.CalledProcessError(69, 'flutter pub get')
        with patch.dict(os.environ, GIT_CONFIG_COUNT="1", GIT_CONFIG_KEY_0="test.initial"), \
                patch.object(dev, "flutter_sdk", return_value=self.root), \
                patch.object(dev, "run", side_effect=[offline, offline, None]) as mock:
            dev.flutter("harmony", "pub", "get", cwd=self.root)
            first, retry, cached = mock.call_args_list
            self.assertEqual(first.kwargs['env']['GIT_CONFIG_COUNT'], "1")
            self.assertEqual(retry.kwargs['env']['GIT_CONFIG_VALUE_1'], "HTTP/1.1")
            self.assertEqual(retry.kwargs['env']['GIT_CONFIG_KEY_0'], "test.initial")
            self.assertEqual(cached.args[-1], "--offline")
            self.assertEqual(cached.kwargs['cwd'], self.root)

    def test_failures_other_than_unavailable_are_reported(self):
        self.put('bin/flutter')
        failure = dev.sp.CalledProcessError(65, 'flutter pub get')
        with patch.object(dev, "flutter_sdk", return_value=self.root), \
                patch.object(dev, "run", side_effect=failure) as mock:
            with self.assertRaises(dev.sp.CalledProcessError):
                dev.flutter("android", "pub", "get", cwd=self.root)
            mock.assert_called_once()

    def test_release_regenerates_native_plugin_registrants(self):
        for platform in ('android', 'ios'):
            self.put('build/ios/iphoneos/Runner.app/Runner')
            with self.subTest(platform=platform), patch.object(dev, 'flutter') as flutter, \
                    patch.object(dev, 'stage_apple_release', return_value=self.root), \
                    patch.object(dev, 'ROOT', self.root), patch.object(dev, 'run'):
                dev.compile_app(platform, release=True)
                self.assertIn('--pub', flutter.call_args.args)
                self.assertNotIn('--no-pub', flutter.call_args.args)
                if platform == 'android':
                    symbols = self.root/'build/symbols/android'
                    flutter.assert_any_call(platform, 'build', 'apk', '--release', '--pub',
                                            f'--split-debug-info={symbols}/universal')
                    flutter.assert_any_call(platform, 'build', 'apk', '--release', '--pub',
                                            '--split-per-abi', f'--split-debug-info={symbols}/abi')
                else:
                    self.assertIn(f'--split-debug-info={self.root}/build/symbols/ios', flutter.call_args.args)
                dev.compile_app(platform, release=False)
                self.assertIn('--no-pub', flutter.call_args.args)

    def test_compression_only_applies_to_requested_android_release_apks(self):
        files = ('app-release.apk', 'app-arm64-v8a-release.apk',
                 'app-armeabi-v7a-release.apk', 'app-x86_64-release.apk')
        with patch.object(dev, 'ROOT', self.root), patch.object(dev, 'flutter') as flutter:
            for compact in (True, False):
                flutter.reset_mock()
                for name in files:
                    self.put('build/app/outputs/flutter-apk/' + name, 'compact' if compact else 'standard')
                apk = dev.compile_app('android', release=True, compact=compact)
                self.assertEqual(apk.read_text(), 'compact' if compact else 'standard')
                builds = [call.args for call in flutter.call_args_list if 'apk' in call.args]
                self.assertEqual(len(builds), 2)
                for args in builds:
                    self.assertEqual('--android-project-arg=xzCompactApk=true' in args, compact)
                    self.assertEqual('/android/compact/' in args[-1], compact)
        for name in files:
            self.assertEqual((self.root/'build/android/compact'/name).read_text(), 'compact')

    def test_locked_build_uses_only_exact_cached_dependencies(self):
        self.put('bin/flutter')
        self.put('pubspec.lock')
        with patch.object(dev, 'flutter_sdk', return_value=self.root), \
                patch.object(dev, 'run') as mock:
            dev.flutter('harmony', 'pub', 'get', cwd=self.root)
            mock.assert_called_once()
            self.assertEqual(mock.call_args.args[-2:], ('--offline', '--enforce-lockfile'))
            self.assertEqual(mock.call_args.kwargs['cwd'], self.root)

    def test_missing_packages_or_changed_manifest_can_still_resolve_online(self):
        self.put('bin/flutter')
        self.put('pubspec.lock')
        miss = dev.sp.CalledProcessError(65, 'flutter pub get --offline --enforce-lockfile')
        with patch.object(dev, 'flutter_sdk', return_value=self.root), \
                patch.object(dev, 'run', side_effect=[miss, None]) as mock:
            dev.flutter('android', 'pub', 'get', cwd=self.root)
            cached, online = mock.call_args_list
            self.assertEqual(cached.args[-2:], ('--offline', '--enforce-lockfile'))
            self.assertEqual(online.args, (self.root/'bin/flutter', 'pub', 'get'))

    def put(self, path, data=''):
        file = self.root/path
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(data)
        return file

    def change(self, path, data):
        before = hotreload.snapshot(self.root, dev.ALL)
        self.put(path, data)
        after = hotreload.snapshot(self.root, dev.ALL)
        return hotreload.changes(before, after, dev.ALL)

    def test_flutter_actions_and_priority(self):
        self.put('lib/a.dart', 'old')
        self.put('assets/sample', '')
        self.assertEqual(self.change('lib/a.dart', 'next'), dict.fromkeys(dev.ALL, 1))
        self.assertEqual(self.change('assets/sample', 'image'), dict.fromkeys(dev.ALL, 2))
        self.assertEqual(self.change('pubspec.yaml', 'sdk'), dict.fromkeys(dev.ALL, 3))
        self.assertEqual(self.change('lib/new.dart', ''), dict.fromkeys(dev.ALL, 3))
        before = hotreload.snapshot(self.root, dev.ALL)
        self.put('lib/a.dart', 'content')
        self.put('ios/Runner/Device.swift', '')
        self.put('assets/sample', 'new')
        after = hotreload.snapshot(self.root, dev.ALL)
        self.assertEqual(hotreload.changes(before, after, dev.ALL),
                         {'ios': 3, 'android': 2, 'harmony': 2})
        self.assertEqual(hotreload.changes(after, before, dev.ALL),
                         {'ios': 3, 'android': 2, 'harmony': 2})

    def test_native_and_generated(self):
        self.assertEqual(self.change('android/app/src/main/A.kt', ''), {'android': 3})
        self.assertEqual(self.change('ohos/entry/src/main/A.ets', ''), {'harmony': 3})
        self.assertEqual(self.change('ios/ScheduleWidget/A.swift', ''), {'ios': 3})
        self.assertEqual(self.change('ios/Runner/GeneratedPluginRegistrant.m', ''), {})
        self.assertEqual(self.change('ios/Flutter/ephemeral/ignored.swift', ''), {})
        self.assertEqual(self.change('build/flutter-ohos/lib/a.dart', ''), {})
        self.assertEqual(self.change('legacy/cmp/scripts/mac/start.sh', ''), {})

    def test_identical_xcode_rewrite_does_not_restart(self):
        path = 'ios/Runner.xcodeproj/project.pbxproj'
        self.put(path, 'ABC')
        self.assertEqual(self.change(path, 'ABC'), {})
        self.assertEqual(self.change(path, 'XYZ'), {'ios': 3})

    def test_optional_release_host_must_match_the_sdk(self):
        debug = self.root / 'debug'
        release = self.root / 'release'
        env = {'OH_FLUTTER_ROOT': str(debug), 'XZ_OH_RELEASE_ROOT': str(release)}
        with patch.dict(os.environ, env):
            self.put('debug/bin/internal/engine.ohos.version', 'engine')
            self.put('release/bin/internal/engine.ohos.version', 'outdated')
            self.assertEqual(dev.flutter_sdk('harmony'), debug)
            with self.assertRaises(RuntimeError):
                dev.flutter_sdk('harmony', release=True)
            self.put('release/bin/internal/engine.ohos.version', 'engine')
            self.assertEqual(dev.flutter_sdk('harmony', release=True), release)
            os.environ['XZ_OH_RELEASE_ROOT'] = ''
            self.assertEqual(dev.flutter_sdk('harmony', release=True), debug)

    def test_watch_lock_releases_on_exception(self):
        def duplicate(*args):
            dev.watch(['ios'])

        with patch.object(dev, 'LOG', self.root), patch.object(hotreload, 'watch', side_effect=duplicate):
            with self.assertRaisesRegex(RuntimeError, 'ios'):
                dev.watch(['android', 'ios'])
        with patch.object(dev, 'LOG', self.root), patch.object(hotreload, 'watch') as watch:
            dev.watch(['android', 'ios'])
            watch.assert_called_once()

    def test_apple_release_isolates_sdk_test_plugin_and_generated_metadata(self):
        for name in ['LICENSE','analysis_options.yaml','pubspec.lock','assets/a','lib/a',
                     'ios/Flutter/ephemeral/cache','ios/Runner/GeneratedPluginRegistrant.m',
                     'ios/Runner/AppDelegate.swift','ios/private.mobileprovision']:
            self.put(name)
        manifest = self.put('pubspec.yaml', 'dev_dependencies:\n  integration_test:\n    sdk: flutter\n')
        with patch.object(dev, 'ROOT', self.root), patch.object(dev, 'flutter') as flutter, \
                redirect_stdout(io.StringIO()):
            stage = dev.stage_apple_release()
            flutter.assert_called_once_with('ios', 'pub', 'remove', 'integration_test', '--offline',
                                            cwd=stage, release=True)
            self.assertIn('integration_test', manifest.read_text())
            self.assertTrue((stage/'ios/Runner/AppDelegate.swift').exists())
            self.assertFalse((stage/'ios/Runner/GeneratedPluginRegistrant.m').exists())
            self.assertFalse((stage/'ios/Flutter/ephemeral/cache').exists())
            self.assertFalse((stage/'ios/private.mobileprovision').exists())

    def test_harmony_release_drops_test_plugin_and_checks_the_compiled_hap(self):
        stage = self.root/'build/flutter-ohos-release'
        self.put('build/flutter-ohos-release/pubspec.yaml',
                 'dev_dependencies:\n  integration_test:\n    sdk: flutter\n')
        product = self.put('build/flutter-ohos-release/ohos/entry/build/default/outputs/default/'
                           'entry-default-unsigned.hap')
        with patch.object(dev, 'stage_harmony', return_value=stage), \
                patch.object(dev, 'ROOT', self.root), patch.object(dev, 'flutter') as flutter, \
                patch.object(dev, 'signing_file', return_value=self.root/'absent.json'), \
                redirect_stdout(io.StringIO()):
            for value in (b'IntegrationTestPlugin', b'plugins.flutter.io/integration_test', b'clean'):
                with ZipFile(product, 'w') as bundle:
                    bundle.writestr('ets/modules.abc', value)
                if value == b'clean':
                    output = dev.compile_app('harmony', release=True)
                    self.assertEqual(output.read_bytes(), product.read_bytes())
                else:
                    with self.assertRaisesRegex(RuntimeError, '测试插件'):
                        dev.compile_app('harmony', release=True)
            flutter.assert_any_call('harmony', 'pub', 'remove', 'integration_test', '--offline',
                                    cwd=stage, release=True)

    def test_sandboxed_build_and_signature_cleanup(self):
        for name in ['pubspec.yaml', 'LICENSE', 'analysis_options.yaml', 'assets/a', 'lib/a', 'test/a']:
            self.put(name)
        self.put('pubspec.lock', 'stable')
        self.put('scripts/mac/pubspec-ohos.lock', 'harmony')
        profile = self.put('ohos/build-profile.json5',
                           '{"app":{"signingConfigs":[],"products":[{},],},}')
        bundle = self.put('ohos/AppScope/app.json5', json.dumps({'app': {'bundleName': dev.BASE_ID}}))
        module = self.put('ohos/entry/src/main/module.json5', '{"module":{"requestPermissions":[]}}')
        forms = self.put('ohos/entry/src/main/resources/base/profile/form_config.json',
                         '{"forms":[{"name":"next"},{"name":"today"}]}')
        self.put('ohos/local.properties', 'local')
        self.put('ohos/certificate.p12', 'key')
        self.put('ohos/build/out', 'stale')
        config = self.root/'dev.json'
        env = {'XZ_HARMONY_SIGNING': str(config), 'XZ_HARMONY_REMINDER_AGENT': '0',
               'XZ_HARMONY_TRANSPARENT_CARDS': '0',
               'XZ_HARMONY_RELEASE_SIGNING': str(self.root/'absent.json')}
        with patch.object(dev, 'ROOT', self.root), patch.dict(os.environ, env), redirect_stdout(io.StringIO()):
            stage = dev.stage_harmony()
            self.assertEqual((stage/'pubspec.lock').read_text(), 'harmony')
            self.assertEqual((self.root/'pubspec.lock').read_text(), 'stable')
            copy = stage/profile.relative_to(self.root)
            app = stage/bundle.relative_to(self.root)
            self.assertEqual(json.loads(app.read_text())['app']['bundleName'], dev.APP)
            self.assertFalse((stage/'ohos/local.properties').exists())
            self.assertFalse((stage/'ohos/certificate.p12').exists())
            self.assertFalse((stage/'ohos/build/out').exists())
            with dev.harmony_signing(stage, False) as signed:
                self.assertFalse(signed)
            release = dev.stage_harmony(release=True)
            self.assertNotEqual(stage, release)
            self.assertFalse((release/'test').exists())
            self.assertEqual(json.loads(app.read_text())['app']['bundleName'], dev.APP)
            product = release/bundle.relative_to(self.root)
            self.assertEqual(json.loads(product.read_text())['app']['bundleName'], dev.BASE_ID)
            os.environ['XZ_HARMONY_TRANSPARENT_CARDS'] = '1'
            with self.assertRaisesRegex(RuntimeError, '透明卡片背板'):
                dev.stage_harmony()
            os.environ['XZ_HARMONY_REMINDER_AGENT'] = '1'
            with self.assertRaises(RuntimeError):
                dev.stage_harmony()
            config.write_text('{"name":"demo","material":{"test":"temporary"}}')
            dev.stage_harmony()
            self.assertIn('PUBLISH_AGENT_REMINDER', (stage/module.relative_to(self.root)).read_text())
            self.assertNotIn('PUBLISH_AGENT_REMINDER', module.read_text())
            cards = json.loads((stage/forms.relative_to(self.root)).read_text())['forms']
            self.assertTrue(all(f['transparencyEnabled'] for f in cards))
            self.assertNotIn('transparencyEnabled', forms.read_text())
            with self.assertRaisesRegex(RuntimeError, 'interrupted'):
                with dev.harmony_signing(stage, False) as signed:
                    self.assertTrue(signed)
                    self.assertIn('temporary', copy.read_text())
                    self.assertEqual(copy.stat().st_mode & 0o777, 0o600)
                    self.assertNotIn('temporary', profile.read_text())
                    raise RuntimeError('interrupted')
            self.assertEqual(copy.read_bytes(), profile.read_bytes())


class Devices(TestCase):
    def test_android_only_selects_configured_emulator(self):
        devices = 'realPhone\tdevice\nemulator-3\tdevice\nemulator-5\tdevice\n'
        with patch.object(dev, 'read', side_effect=[devices, 'other\nOK', dev.AVD+'\nOK']) as cmd:
            self.assertEqual(dev.android_id(), 'emulator-5')
            self.assertNotIn('realPhone', str(cmd.call_args_list))

    def test_harmony_cold_boot_avoids_stalled_headless_services(self):
        target = '127.0.0.1:5555'
        for quiet in [False, True]:
            with patch.dict(os.environ, {'XZ_HEADLESS': '1' if quiet else ''}), \
                    patch.object(dev, 'harmony_device',
                                 side_effect=[{}, {'isRunning': 'true', 'hw.hdc.port': 'notset'}]), \
                    patch.object(dev, 'launch') as boot, \
                    patch.object(dev, 'read', side_effect=[target, 'true', 'ID: 1: bundle']):
                self.assertEqual(dev.harmony_start(), target)
                boot.assert_called_once_with('hvd.log', dev.EMU, '-start', dev.HVD,
                                             '-bootMode', 'coldboot')

    def test_harmony_retries_a_timeout_while_services_start(self):
        target = '127.0.0.1:5555'
        timeout = dev.sp.TimeoutExpired(('hdc', 'shell'), 20)
        with patch.object(dev, 'harmony_device', return_value={'isRunning': True}), \
                patch.object(dev.time, 'sleep') as pause, \
                patch.object(dev, 'read', side_effect=[target, timeout, target, 'true', 'bundle']):
            self.assertEqual(dev.harmony_start(), target)
            pause.assert_called_once_with(2)

    def test_harmony_reuses_running_emulator_and_its_existing_port(self):
        target = '127.0.0.1:6655'
        with patch.object(dev, 'harmony_device',
                          return_value={'isRunning': True, 'hw.hdc.port': '6655'}), \
                patch.object(dev, 'launch') as boot, \
                patch.object(dev, 'read', side_effect=[target, 'true', 'bundle']):
            self.assertEqual(dev.harmony_start(), target)
            boot.assert_not_called()

    def test_harmony_launch_only_wakes_the_named_emulator(self):
        with patch.object(dev, 'harmony_device', return_value={'isRunning': True}), \
                patch.object(dev, 'read') as shell:
            for target in ('127.0.0.1:7654', 'attached-phone', None):
                with self.assertRaisesRegex(RuntimeError, dev.HVD):
                    dev.launch_harmony(target, dev.APP)
            shell.assert_not_called()

    def test_harmony_wakes_and_only_swipes_on_a_locked_screen(self):
        for first, swipe, success in [('Start ability successfully.', False, True),
                                      ('10106102 Screen locked.', True, True),
                                      ('unavailable bundle.', False, False)]:
            with self.subTest(first=first), \
                    patch.object(dev, 'harmony_device', return_value={'isRunning': True}), \
                    patch.object(dev.time, 'sleep'), patch.object(dev, 'read',
                        side_effect=['', first, '', 'start ability successfully']) as shell:
                if success:
                    dev.launch_harmony('127.0.0.1:5555', device_tests.BUNDLE)
                else:
                    with self.assertRaisesRegex(RuntimeError, 'unavailable bundle'):
                        dev.launch_harmony('127.0.0.1:5555', device_tests.BUNDLE)
                self.assertEqual(shell.call_args_list[0].args[-2:], ('power-shell', 'wakeup'))
                self.assertEqual(len(shell.call_args_list), 4 if swipe else 2)
                self.assertIn(device_tests.BUNDLE, shell.call_args.args)
                if swipe:
                    self.assertIn('swipe', shell.call_args_list[2].args)
                    self.assertEqual(shell.call_args_list[1], shell.call_args_list[3])

    def test_compile_failure_does_not_launch_an_emulator(self):
        with TemporaryDirectory() as tmp, patch.object(dev, 'LOG', Path(tmp)), \
                patch.object(dev, 'compile_app', side_effect=RuntimeError('compiler failed')), \
                patch.object(dev, 'start') as start:
            with self.assertRaisesRegex(RuntimeError, 'compiler failed'):
                dev.build('harmony', run_app=True)
            start.assert_not_called()

    def test_tablet_selection(self):
        devices = {'devices': {
            'example.iOS-14-3': [{'name': 'iPhone SE', 'udid': 'old'}],
            'example.iOS-27-3': [{'name': 'iPad Air', 'udid': 'tab'},
                                 {'name': 'iPhone 17e', 'udid': 'phone'}],
        }}
        with patch.object(dev, 'read', return_value=json.dumps(devices)), patch.dict(os.environ):
            os.environ.pop('XZ_IOS_UDID', None)
            self.assertEqual(dev.iphone()['udid'], 'phone')
            os.environ['XZ_IOS_UDID'] = 'tab'
            self.assertEqual(dev.iphone()['udid'], 'tab')
            os.environ['XZ_IOS_UDID'] = 'old'
            with self.assertRaises(RuntimeError):
                dev.iphone()

    def test_remove_only_own_forward(self):
        forwards = []
        def device(*args, **kwargs):
            if 'pidof' in args:
                return '233'
            if 'hilog' in args:
                return 'The Dart VM service is listening on http://127.0.0.1:3456/fake/'
            if 'ls' in args:
                return 'other tcp:4111 tcp:3456\nemu ' + ' '.join(forwards[0])
            forwards.append(args[-2:])
            return 'OK'

        with patch.object(dev, 'read', side_effect=device):
            args, cleanup = dev.harmony_attach('emu')
            self.assertIn('--dds-port=0', args)
            self.assertEqual(forwards[0][1], 'tcp:3456')
            self.assertIn('--host-vmservice-port='+forwards[0][0][4:], args)
            cleanup()
            self.assertEqual(forwards[1], forwards[0])


class Protocol(TestCase):
    def test_machine_protocol_recovers_after_error_and_detaches(self):
        program = """
import json,sys
print('[{"event":"app.start","params":{"appId":"one"}}]')
print('[{"event":"app.started","params":{"appId":"one"}}]')
for line in sys.stdin:
    cmd = json.loads(line)[0]
    assert cmd["params"]["appId"] == "one"
    if cmd["method"] == "app.detach":
        break
    assert cmd["method"] == "app.restart"
    ok = cmd["params"]["fullRestart"] or cmd["id"] >= 3
    print(json.dumps([{"id":cmd["id"], "result":{"code":0 if ok else 1}}]))
"""
        cleanup = Mock()
        session = hotreload.DebugSession('test', [sys.executable, '-u', '-c', program],
                                         Path.cwd(), os.environ.copy(), cleanup)
        with redirect_stdout(io.StringIO()):
            try:
                session.ready()
                self.assertFalse(session.reload())
                self.assertTrue(session.reload(True))
                self.assertTrue(session.reload())
            finally:
                session.close()
        self.assertEqual(session.process.returncode, 0)
        cleanup.assert_called_once()

    def test_urls_redacted(self):
        text = 'vm http://127.0.0.1:999/code/ ws://localhost:222/data'
        self.assertEqual(hotreload.redact(text), 'vm <local service> <local service>')
