from pathlib import Path
from PIL import Image
import hashlib, json, shutil, subprocess

BASE = Path(__file__).resolve().parent
ASSETS = BASE.parent
SOURCE = Path(r'C:\Users\yeyujie\.codex\generated_images\01a1b52b-ae8a-7c00-841d-4154119a3efe\exec-5b0e1bdf-e8eb-4a26-9d40-ae8da3d1f571.png')
PYTHON = r'C:\Users\yeyujie\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe'
NORMALIZER = r'C:\Users\yeyujie\.codex\skills\web-game-prototype\scripts\normalize_sprite_strip.py'
PREVIEWER = r'C:\Users\yeyujie\.codex\skills\web-game-prototype\scripts\render_sprite_preview_sheet.py'

BASE.mkdir(parents=True, exist_ok=True)
shutil.copy2(SOURCE, BASE / 'source-sheet.png')
im = Image.open(SOURCE).convert('RGBA')
assert im.size == (2172, 724)
strip = Image.new('RGBA', (4344, 362), (0, 0, 0, 0))
strip.alpha_composite(im.crop((0, 0, 2172, 362)), (0, 0))
strip.alpha_composite(im.crop((0, 362, 2172, 724)), (2172, 0))
strip.save(BASE / 'pose-strip.png')
frames = BASE / 'normalized'
subprocess.run([PYTHON, NORMALIZER, '--input', str(BASE / 'pose-strip.png'), '--out-dir', str(frames), '--frames', '12', '--frame-size', '512', '--alpha-threshold', '8'], check=True)
poses = ['idle', 'prepare', 'action', 'guard', 'hit', 'burst']
manifest = {'soyo': {}, 'taki': {}}
records = []
for index in range(12):
    who = 'soyo' if index < 6 else 'taki'
    pose = poses[index % 6]
    raw = im.crop(((index % 6)*362, (index // 6)*362, (index % 6 + 1)*362, (index // 6 + 1)*362))
    bbox = raw.getchannel('A').point(lambda a: 255 if a > 8 else 0).getbbox()
    assert bbox is not None and bbox[0] > 0 and bbox[1] > 0 and bbox[2] < 362 and bbox[3] < 362
    target = BASE / f'{who}-{pose}.png'
    shutil.copy2(frames / f'{index+1:02d}.png', target)
    output = Image.open(target)
    assert output.size == (512, 512) and output.mode == 'RGBA'
    assert output.getchannel('A').getextrema() == (0, 255)
    manifest[who][pose] = f'assets/characters/{who}-{pose}.png'
    records.append({'character': who, 'pose': pose, 'source_cell': {'column': index % 6, 'row': index // 6, 'rect': [(index % 6)*362, (index // 6)*362, (index % 6 + 1)*362, (index // 6 + 1)*362]}, 'content_bbox_alpha_gt8': bbox, 'output': str(target), 'output_size': [512, 512], 'anchor': [256, 512], 'alpha_range': [0,255], 'sha256': hashlib.sha256(target.read_bytes()).hexdigest()})
(ASSETS / 'sprite-manifest.js').write_text('window.ART_SPRITES = ' + json.dumps(manifest, ensure_ascii=False, indent=2) + ';\n', encoding='utf-8')
subprocess.run([PYTHON, PREVIEWER, '--frames-dir', str(frames), '--out', str(BASE / 'pose-preview.png'), '--columns', '6'], check=True)
provenance = {'status': 'Generated, saved, deterministically cropped/normalized; visual sprite inspection completed. Browser integration and animation continuity still require scene verification.', 'tool': 'built-in image_gen__imagegen; transparent_background=true', 'generation_source': str(SOURCE), 'workspace_source': str(BASE / 'source-sheet.png'), 'source_size': list(im.size), 'source_alpha_range': [0,255], 'source_sha256': hashlib.sha256(SOURCE.read_bytes()).hexdigest(), 'references': [r'D:\modi\08_自制游戏\10_OurCards_联合评审_20261107\visual\textures\soyo.png.webp', r'D:\modi\08_自制游戏\10_OurCards_联合评审_20261107\visual\textures\taki.png.webp'], 'identity_basis': {'soyo': 'Actual viewed source: long wavy light brown hair, blue-gray eyes, navy sailor uniform with white stripes; original costume retained.', 'taki': 'Actual viewed source: long deep plum hair, purple eyes, beige cardigan uniform with red ribbon; original costume retained.'}, 'processing': 'Exact 2x6 cell crop, row rearrangement into 12-slot strip, bundled normalize_sprite_strip.py shared scale with alpha-threshold=8, bottom-center anchoring. No painted pixel edits or content invention by code.', 'limitations': ['Discrete key poses, not full frame-by-frame animation. Motion timing and in-between transitions supplied by browser presentation layer.', 'Generated source has very low-alpha residual pixels outside visible silhouettes; bbox threshold=8 excludes them from bounds while preserving all alpha inside crop.', 'No weapons, scenery or sprite-attached particles; scene supplies impact effects separately.'], 'assets': records}
(ASSETS / 'art_provenance.json').write_text(json.dumps(provenance, ensure_ascii=False, indent=2), encoding='utf-8')
print(json.dumps({'saved': len(records), 'manifest': str(ASSETS / 'sprite-manifest.js'), 'scale': 512/335, 'preview': str(BASE / 'pose-preview.png')}, ensure_ascii=False))
