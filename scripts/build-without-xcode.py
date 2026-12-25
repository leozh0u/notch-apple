#!/usr/bin/env python3
"""Build Notch Apple with the Command Line Tools only, for local use.

Reads sources, settings and pinned packages from the Xcode project, stages a SwiftPM
package under build/clt and assembles the same bundle. scripts/build-local.sh with full
Xcode is still the release path: this one is Apple-silicon only, uses the SDK that comes
with the Command Line Tools, and copies images loose instead of compiling a catalogue.
"""
import json
import os
import pathlib
import plistlib
import re
import shutil
import subprocess
import sys

root = pathlib.Path(__file__).resolve().parents[1]
stage = pathlib.Path(os.environ.get('NOTCH_APPLE_CLT_DIR', root / 'build/clt'))
jobs = os.environ.get('NOTCH_APPLE_JOBS', '4')
app_target, helper_target = 'Notch_Apple', 'BoringNotchXPCHelper'


def run(*command, **options):
    return subprocess.run([str(part) for part in command], check=True, **options)


def project():
    path = root / 'boringNotch.xcodeproj/project.pbxproj'
    out = run('plutil', '-convert', 'json', '-o', '-', path, capture_output=True).stdout
    return json.loads(out)['objects']


objects = project()
targets = {o['name']: o for o in objects.values() if o['isa'] == 'PBXNativeTarget'}


def release_settings(name):
    configurations = objects[targets[name]['buildConfigurationList']]['buildConfigurations']
    return next(objects[c]['buildSettings'] for c in configurations if objects[c]['name'] == 'Release')


def without_previews(text):
    """#Preview needs a compiler plugin that only ships with Xcode."""
    while match := re.search(r'^[ \t]*(?:@available\([^\n]*\)\s*)?#Preview\b[^\n{]*\{', text, re.M):
        depth, end = 1, match.end()
        while depth:
            depth += {'{': 1, '}': -1}.get(text[end], 0)
            end += 1
        text = text[:match.start()] + text[end:]
    return text


def write_if_changed(path, text):
    if not path.exists() or path.read_text() != text:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)


def stage_sources():
    phases = [objects[p] for p in targets['boringNotch']['buildPhases']]
    names = {pathlib.PurePath(objects[objects[f]['fileRef']]['path']).name
             for phase in phases if phase['isa'] == 'PBXSourcesBuildPhase' for f in phase['files']}
    # Synchronised folders belong to the target as a whole.
    synced = [root / 'boringNotch' / objects[g]['path'] for g in targets['boringNotch']['fileSystemSynchronizedGroups']]
    wanted = {}
    for path in (root / 'boringNotch').rglob('*.swift'):
        if path.name in names or any(folder in path.parents for folder in synced):
            wanted[stage / 'Sources' / app_target / path.relative_to(root / 'boringNotch')] = path
    for path in (root / helper_target).glob('*.swift'):
        wanted[stage / 'Sources' / helper_target / path.name] = path
    symbols = stage / 'Sources' / app_target / 'ImageSymbols.swift'
    for old in (stage / 'Sources').rglob('*.swift'):
        if old not in wanted and old != symbols:
            old.unlink()
    for destination, source in wanted.items():
        write_if_changed(destination, without_previews(source.read_text()))
    write_image_symbols(symbols)


def write_image_symbols(path):
    """Xcode generates these from the asset catalogue."""
    names = sorted(p.stem for p in (root / 'boringNotch/Assets.xcassets').glob('*.imageset'))
    lines = [f'    static let {n[0].lower() + n[1:]} = ImageResource(name: "{n}", bundle: .main)' for n in names]
    write_if_changed(path, 'import DeveloperToolsSupport\n\nextension ImageResource {\n' + '\n'.join(lines) + '\n}\n')


def stage_package():
    pins = json.loads((root / 'boringNotch.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved').read_text())
    packages = {p['location'].removesuffix('.git').rsplit('/', 1)[1]: p for p in pins['pins']}
    products = {'AsyncXPCConnection': 'AsyncXPCConnection', 'Defaults': 'Defaults', 'KeyboardShortcuts': 'KeyboardShortcuts',
                'LaunchAtLogin': 'LaunchAtLogin-Modern', 'Lottie': 'lottie-spm', 'MacroVisionKit': 'MacroVisionKit',
                'SkyLightWindow': 'SkyLightWindow', 'Sparkle': 'Sparkle', 'Collections': 'swift-collections',
                'SwiftUIIntrospect': 'swiftui-introspect'}
    # Defaults needs swift-syntax only for a macro this app does not use, but the pin still applies.
    needed = sorted(set(products.values()) | {'swift-syntax'})
    dependencies = ',\n        '.join(
        f'.package(url: "{packages[n]["location"]}", exact: "{packages[n]["state"]["version"]}")' for n in needed)
    linked = ',\n                '.join(f'.product(name: "{p}", package: "{n}")' for p, n in products.items())
    write_if_changed(stage / 'Package.swift', f'''// swift-tools-version: 6.0
import PackageDescription

let settings: [SwiftSetting] = [
    .swiftLanguageMode(.v5),
    .enableExperimentalFeature("StrictConcurrency=targeted"),
]

let package = Package(
    name: "NotchApple",
    platforms: [.macOS(.v14)],
    dependencies: [
        {dependencies}
    ],
    targets: [
        .executableTarget(
            name: "{app_target}",
            dependencies: [
                {linked}
            ],
            swiftSettings: settings,
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]),
        .executableTarget(name: "{helper_target}", swiftSettings: settings),
    ])
''')
    run('swift', 'package', '--package-path', stage, 'resolve')
    for path in (stage / '.build/checkouts/KeyboardShortcuts/Sources').rglob('*.swift'):
        # SwiftPM's Bundle.module points outside a signed app; its strings are copied into the app instead.
        text = path.read_text()
        fixed = without_previews(text).replace('bundle: .module', 'bundle: .main')
        if fixed != text:
            path.chmod(0o644)
            path.write_text(fixed)


def info_plist(name, source, executable):
    settings = release_settings(name)
    info = plistlib.loads(source.read_bytes())
    info.update({
        'CFBundleDevelopmentRegion': 'en', 'CFBundleExecutable': executable, 'CFBundleInfoDictionaryVersion': '6.0',
        'CFBundleIdentifier': settings['PRODUCT_BUNDLE_IDENTIFIER'], 'CFBundleName': executable,
        'CFBundleShortVersionString': settings['MARKETING_VERSION'],
        'CFBundleVersion': str(settings['CURRENT_PROJECT_VERSION']),
        'LSMinimumSystemVersion': settings['MACOSX_DEPLOYMENT_TARGET'], 'CFBundleSupportedPlatforms': ['MacOSX'],
    })
    for key, value in settings.items():
        if key.startswith('INFOPLIST_KEY_') and value != '':
            info[key.removeprefix('INFOPLIST_KEY_')] = {'YES': True, 'NO': False}.get(value, value)
    return info


def copy_strings(catalogue, resources):
    languages = {}
    for key, entry in json.loads(catalogue.read_text())['strings'].items():
        for language, value in entry.get('localizations', {}).items():
            if text := value.get('stringUnit', {}).get('value'):
                languages.setdefault(language, {})[key] = text
    for language, strings in languages.items():
        folder = resources / f'{language}.lproj'
        folder.mkdir(exist_ok=True)
        (folder / 'Localizable.strings').write_bytes(plistlib.dumps(strings))


def copy_shortcut_strings(resources):
    for path in (stage / '.build/checkouts/KeyboardShortcuts').rglob('Localizable.strings'):
        target = resources / path.parent.name / 'Localizable.strings'
        try:
            strings = plistlib.loads(run('plutil', '-convert', 'xml1', '-o', '-', path, capture_output=True).stdout)
        except subprocess.CalledProcessError:
            print(f'Skipped malformed shortcut strings: {path.parent.name}')  # That language falls back to English.
            continue
        if target.exists():
            strings |= plistlib.loads(target.read_bytes())
        target.parent.mkdir(exist_ok=True)
        target.write_bytes(plistlib.dumps(strings))


def copy_images(resources):
    for imageset in (root / 'boringNotch/Assets.xcassets').glob('*.imageset'):
        for image in json.loads((imageset / 'Contents.json').read_text())['images']:
            if 'filename' in image:
                scale = {'2x': '@2x', '3x': '@3x'}.get(image.get('scale'), '')
                source = imageset / image['filename']
                shutil.copy2(source, resources / f'{imageset.stem}{scale}{source.suffix}')
    iconset = stage / 'AppIcon.iconset'
    shutil.rmtree(iconset, ignore_errors=True)
    iconset.mkdir()
    icons = root / 'boringNotch/Assets.xcassets/NotchAppleIcon.appiconset'
    for image in json.loads((icons / 'Contents.json').read_text())['images']:
        suffix = '@2x' if image['scale'] == '2x' else ''
        shutil.copy2(icons / image['filename'], iconset / f'icon_{image["size"]}{suffix}.png')
    run('iconutil', '-c', 'icns', '-o', resources / 'NotchAppleIcon.icns', iconset)


def entitlements(source, name):
    text = source.read_text().replace('$(PRODUCT_BUNDLE_IDENTIFIER)', release_settings(name)['PRODUCT_BUNDLE_IDENTIFIER'])
    path = stage / source.name
    path.write_text(text)
    return path


def assemble(products):
    app = stage / 'Notch Apple.app'
    shutil.rmtree(app, ignore_errors=True)
    contents, resources = app / 'Contents', app / 'Contents/Resources'
    helper = contents / f'XPCServices/{helper_target}.xpc'
    for folder in [contents / 'MacOS', contents / 'Frameworks', resources, helper / 'Contents/MacOS']:
        folder.mkdir(parents=True)

    shutil.copy2(products / app_target, contents / 'MacOS/Notch Apple')
    shutil.copy2(products / helper_target, helper / 'Contents/MacOS' / helper_target)
    info = info_plist('boringNotch', root / 'boringNotch/Info.plist', 'Notch Apple')
    info |= {'CFBundlePackageType': 'APPL', 'CFBundleIconFile': 'NotchAppleIcon', 'NSPrincipalClass': 'NSApplication'}
    (contents / 'Info.plist').write_bytes(plistlib.dumps(info))
    helper_info = info_plist(helper_target, root / helper_target / 'Info.plist', helper_target)
    (helper / 'Contents/Info.plist').write_bytes(plistlib.dumps(helper_info | {'CFBundlePackageType': 'XPC!'}))

    for framework in [root / 'mediaremote-adapter/MediaRemoteAdapter.framework', *products.glob('*.framework')]:
        run('ditto', framework, contents / 'Frameworks' / framework.name)
    for name in ['mediaremote-adapter.pl', 'MediaRemoteAdapterTestClient']:
        shutil.copy2(root / 'mediaremote-adapter' / name, resources / name)
    shutil.copy2(root / 'boringNotch/boring.m4a', resources)
    shutil.copy2(root / 'boringNotch/agent-hook', resources)
    copy_images(resources)
    copy_strings(root / 'boringNotch/Localizable.xcstrings', resources)
    copy_shortcut_strings(resources)

    run('codesign', '--force', '--sign', '-', '--entitlements',
        entitlements(root / helper_target / f'{helper_target}.entitlements', helper_target), helper)
    run('codesign', '--force', '--sign', '-', '--entitlements',
        entitlements(root / 'boringNotch/boringNotch.entitlements', 'boringNotch'), app)
    run(sys.executable, root / 'scripts/sign-preview.py', app)
    return app


def main():
    stage.mkdir(parents=True, exist_ok=True)
    stage_sources()
    stage_package()
    build = ['swift', 'build', '--package-path', stage, '-c', 'release', '-j', jobs]
    run(*build)
    products = run(*build, '--show-bin-path', capture_output=True, text=True).stdout.strip()
    print(f'\nApp: {assemble(pathlib.Path(products))}')


main()
