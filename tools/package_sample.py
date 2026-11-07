from pathlib import Path
import hashlib, json, zipfile

root = Path(__file__).resolve().parent.parent
files = [root / name for name in (
    'index.html','styles.css','layout-fixes.css','app.js','actors.js','actors.css',
    'data.js','engine.js','打开战斗样板.cmd','使用说明.txt','rules_scope.txt','验收记录.txt')]
files += [p for p in (root / 'assets').rglob('*') if p.is_file()]
files += [root / 'evidence' / name for name in (
    'final-battle.png','final-burst.png','final-three-enemies.png','演出预览.webm',
    'engine_checks.json','browser-verification.json','failure-verification.json','source_integrity.json')]
for path in files:
    assert path.is_file() and path.resolve().is_relative_to(root.resolve()), path
manifest = {str(p.relative_to(root)).replace('\\','/'): hashlib.sha256(p.read_bytes()).hexdigest() for p in files}
manifest_path = root / '交付文件校验.json'
manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding='utf-8')
files.append(manifest_path)
output = root.parent / 'OurCards_素世立希_战斗样板_v1.zip'
with zipfile.ZipFile(output, 'x', zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
    for path in files:
        archive.write(path, 'OurCards_素世立希_战斗样板_v1/' + str(path.relative_to(root)).replace('\\','/'))
with zipfile.ZipFile(output) as archive:
    assert archive.testzip() is None
print(json.dumps({'zip': str(output), 'files': len(files), 'bytes': output.stat().st_size, 'zip_sha256': hashlib.sha256(output.read_bytes()).hexdigest(), 'archive_integrity': 'passed'}, ensure_ascii=False))
