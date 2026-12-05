#!/usr/bin/env python3
"""Build two isolated, ad-hoc signed experiments without launching either app."""
from pathlib import Path
import datetime
import plistlib
import shutil
import subprocess
import sys

source = Path(__file__).resolve().parent
output = Path(sys.argv[1]).resolve()
output.mkdir(parents=True, exist_ok=True)
run = output / datetime.datetime.now().strftime('%Y%m%d-%H%M%S')
run.mkdir()

def call(*args):
    subprocess.run([str(a) for a in args], check=True)

def bundle(name, identifier, files, shader=False):
    app = run / (name + '.app')
    contents = app / 'Contents'
    binary = contents / 'MacOS' / 'BlurPreview'
    resources = contents / 'Resources'
    binary.parent.mkdir(parents=True)
    resources.mkdir()
    plist = dict(CFBundleName=name, CFBundleDisplayName=name,
                 CFBundleIdentifier=identifier + ".r" + run.name.replace("-", ""), CFBundleExecutable='BlurPreview',
                 CFBundlePackageType='APPL', CFBundleShortVersionString='0.1',
                 CFBundleVersion='1', NSHighResolutionCapable=True,
                 LSMinimumSystemVersion='26.0')
    with (contents / 'Info.plist').open('wb') as handle:
        plistlib.dump(plist, handle)
    if shader:
        air = run / 'ProgressiveBlur.air'
        call('xcrun', '-sdk', 'macosx', 'metal', '-c', source / 'ProgressiveBlur.metal', '-o', air)
        call('xcrun', '-sdk', 'macosx', 'metallib', air, '-o', resources / 'default.metallib')
    call('xcrun', 'swiftc', '-parse-as-library', '-O', *[source / f for f in files],
         '-framework', 'AppKit', '-framework', 'SwiftUI', '-framework', 'QuartzCore',
         '-framework', 'Metal', '-o', binary)
    for license_file in source.glob('*LICENSE*'):
        shutil.copy2(license_file, resources)
    call('codesign', '--force', '--sign', '-', app)
    call('codesign', '--verify', '--deep', '--strict', app)
    print(app, flush=True)

if '--only-b' not in sys.argv:
    bundle('A - Backdrop Blur', 'local.hushtype.blur.backdrop', ['BackdropDemo.swift', 'BackdropChrome.swift'])
if '--only-a' not in sys.argv:
    bundle('B - Shader Blur', 'local.hushtype.blur.shader', ['ShaderDemo.swift'], shader=True)
print('Built and signature-verified; neither app was launched.', flush=True)
