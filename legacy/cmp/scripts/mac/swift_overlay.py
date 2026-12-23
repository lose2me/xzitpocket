"""仅对模拟器 Debug 分批编译自动生成的超大词典。仓库中的 Swift 文件保持原样。"""
import json
from pathlib import Path


def write_changed(path, text):
    if not path.exists() or path.read_text() != text:
        path.write_text(text)


def prepare(root: Path):
    source = root / "iosApp/CourseWidget/NexioCourseActivityAttributes.swift"
    data = source.read_text()
    marker = "    private static let table: [String: Entry] = [\n"
    prefix, sep, rest = data.partition(marker)
    if not sep:
        return []
    body, end, suffix = rest.partition("    ]\n")
    rows = body.splitlines(keepends=True)
    if len(rows) < 200:
        return []
    if not end or not all(r.lstrip().startswith('"') and '": Entry(' in r and
                          r.rstrip().endswith("),") for r in rows):
        raise RuntimeError("自动生成的词典格式变化，请检查 swift_overlay.py")
    # 每个函数独立进行类型推导，保留每一行原始键值以及重复键报错行为。
    chunks = [rows[i:i+48] for i in range(0, len(rows), 48)]
    parts = [prefix, "    private static let table: [String: Entry] = {\n",
             "        var entries: [String: Entry] = [:]\n"]
    for i in range(len(chunks)):
        parts.append(f'        entries.merge(part{i}()) {{ _, _ in fatalError("Duplicate key") }}\n')
    parts.append("        return entries\n    }()\n")
    for i, chunk in enumerate(chunks):
        parts.append(f"    private static func part{i}() -> [String: Entry] {{\n        return [\n")
        parts.extend(chunk)
        parts.append("        ]\n    }\n")
    generated = "".join(parts) + suffix
    if [r for r in generated.splitlines(True) if '": Entry(' in r] != rows:
        raise RuntimeError("词典条目校验失败")
    dest = root / "build/mac-swift"
    dest.mkdir(parents=True, exist_ok=True)
    swift = dest / source.name
    overlay = dest / "swift-overlay.json"
    write_changed(swift, generated)
    write_changed(overlay, json.dumps({"version": 0, "use-external-names": False, "roots": [
        {"type": "file", "name": str(source), "external-contents": str(swift)}]}))
    print(f"Swift 调试构建已校验 {len(rows)} 条本地化记录，分为 {len(chunks)} 组")
    return [f'OTHER_SWIFT_FLAGS=$(inherited) -vfsoverlay "{overlay}"']
