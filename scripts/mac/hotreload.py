"""Flutter's machine protocol, shared by run and attach sessions."""
import json
from pathlib import Path
from queue import Empty, Queue
import re
import subprocess as sp
import threading
import time


# Inputs only. Generated files and staging output must not trigger a rebuild.
HOSTS = {
    'android': ('android/app/src/main', 'android/app/build.gradle.kts',
                'android/build.gradle.kts', 'android/settings.gradle.kts', 'android/gradle.properties'),
    'ios': ('ios/Runner', 'ios/Shared', 'ios/ScheduleWidget',
            'ios/Runner.xcodeproj/project.pbxproj', 'ios/Flutter/Debug.xcconfig'),
    'harmony': ('ohos/entry/src/main', 'ohos/AppScope', 'ohos/build-profile.json5',
                'ohos/entry/build-profile.json5', 'ohos/oh-package.json5', 'ohos/entry/oh-package.json5'),
}
GENERATED = {'GeneratedPluginRegistrant.ets', 'GeneratedPluginRegistrant.java',
             'GeneratedPluginRegistrant.h', 'GeneratedPluginRegistrant.m', '.DS_Store'}


def snapshot(root, platforms):
    state = {}
    for name, paths in [('shared', ('lib', 'assets', 'pubspec.yaml', 'LICENSE'))] + [
            (p, HOSTS[p]) for p in platforms]:
        for entry in paths:
            path = root / entry
            for file in path.rglob('*') if path.is_dir() else [path]:
                if file.name in GENERATED or file.name.startswith('.') or file.name.endswith('~'):
                    continue
                try:
                    if file.is_file():
                        info = file.stat()
                        # Flutter's Xcode migration rewrites identical bytes on
                        # each build. Rebuilding on mtime would loop forever.
                        state[name, file.relative_to(root)] = (
                            file.read_bytes() if file.name == 'project.pbxproj'
                            else (info.st_mtime_ns, info.st_size))
                except FileNotFoundError:
                    pass
    return state


def changes(old, new, platforms):
    """Rebuild takes precedence over hot restart, which includes hot reload."""
    actions = {}
    for key in old.keys() | new.keys():
        if old.get(key) == new.get(key):
            continue
        name, path = key
        if name != 'shared':
            actions[name] = 3
            continue
        kind = 1 if path.suffix == '.dart' else 2
        if path.name == 'pubspec.yaml' or key not in old or key not in new:
            kind = 3
        for platform in platforms:
            actions[platform] = max(kind, actions.get(platform, 0))
    return actions


def redact(line):
    # VM and DevTools URLs contain transient service credentials.
    return re.sub(r'(?:https?|wss?)://(?:127\.0\.0\.1|localhost|\[::1\]):\d+/\S*',
                  '<local service>', line)


class DebugSession:
    def __init__(self, name, command, cwd, env, cleanup=None):
        self.name = name
        self.cleanup = cleanup
        self.events = Queue()
        self.app = None
        self.sequence = 0
        self.process = sp.Popen(command, env=env, cwd=cwd, stdin=sp.PIPE,
                                stdout=sp.PIPE, stderr=sp.STDOUT, text=True,
                                encoding='utf-8', errors='replace', start_new_session=True)
        self.reader = threading.Thread(target=self._read, daemon=True)
        self.reader.start()

    def _read(self):
        for line in self.process.stdout:
            try:
                record = json.loads(line)
            except ValueError:
                record = None
            if not (isinstance(record, list) and record and isinstance(record[0], dict)):
                if line.strip():
                    print(f'[{self.name}] {redact(line.strip())}')
                continue
            for message in record:
                event = message.get('event')
                if event in ('app.start', 'app.started', 'app.stop') or 'id' in message:
                    self.events.put(message)
                elif event in ('app.log', 'daemon.logMessage', 'daemon.log'):
                    params = message.get('params', {})
                    text = params.get('log') or params.get('message')
                    if text:
                        print(f'[{self.name}] {redact(text)}')
        self.events.put({'event': 'app.stop'})

    def _wait(self, finished, timeout):
        end = time.monotonic() + timeout
        while True:
            try:
                event = self.events.get(timeout=max(0, end - time.monotonic()))
            except Empty:
                raise RuntimeError(f'{self.name} 等待 Flutter 超时') from None
            if event.get('event') == 'app.stop':
                raise RuntimeError(f'{self.name} 调试进程已退出')
            if event.get('event') in ('app.start', 'app.started'):
                self.app = event['params']['appId']
            if finished(event):
                return event

    def ready(self):
        self._wait(lambda event: event.get('event') == 'app.started', 360)
        print(f'[{self.name}] 正在监听源文件')

    def _send(self, method, **options):
        self.sequence += 1
        data = [{'method': method, 'id': self.sequence,
                 'params': {'appId': self.app, **options}}]
        self.process.stdin.write(json.dumps(data) + '\n')
        self.process.stdin.flush()

    def reload(self, full=False):
        self._send('app.restart', fullRestart=full, pause=False)
        message = self._wait(lambda m: m.get('id') == self.sequence, 120)
        result = message.get('result') or {}
        if 'error' in message or result.get('code') != 0:
            # Compilation errors are recoverable on the next edit.
            print(f'[{self.name}] 刷新失败，修正后保存即可重试')
            return False
        print(f'[{self.name}]', '热重启完成' if full else '热重载完成')
        return True

    def close(self):
        proc = self.process
        try:
            if proc.poll() is None and self.app:
                try:
                    self._send('app.detach')
                    proc.wait(5)
                except (sp.TimeoutExpired, OSError):
                    pass
            if proc.poll() is None:
                proc.terminate()
                try:
                    proc.wait(5)
                except sp.TimeoutExpired:
                    proc.kill()
                    proc.wait()
            self.reader.join(2)
            proc.stdin.close()
            proc.stdout.close()
        finally:
            if self.cleanup:
                self.cleanup()


def watch(root: Path, platforms, launch, sync_harmony):
    sessions = {}
    try:
        previous = snapshot(root, platforms)
        for platform in platforms:
            sessions[platform] = launch(platform)
            sessions[platform].ready()
        while True:
            for platform, session in sessions.items():
                if session.process.poll() is not None:
                    raise RuntimeError(f'{platform} 调试已结束')
            time.sleep(.45)
            current = snapshot(root, platforms)
            if current == previous:
                continue
            # Editors can atomically replace files or save several files at once.
            time.sleep(.65)
            current = snapshot(root, platforms)
            actions = changes(previous, current, platforms)
            previous = current
            for platform in platforms:
                kind = actions.get(platform)
                if not kind:
                    continue
                if kind == 3:
                    sessions.pop(platform).close()
                    sessions[platform] = launch(platform)
                    sessions[platform].ready()
                else:
                    if platform == 'harmony':
                        sync_harmony()
                    sessions[platform].reload(full=kind == 2)
    finally:
        for session in reversed(list(sessions.values())):
            session.close()
