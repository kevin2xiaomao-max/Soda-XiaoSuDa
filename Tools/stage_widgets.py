"""Make an isolated SwiftPM variant. Never change the main project or signing state."""
from pathlib import Path
import argparse, plistlib, re, shutil
BASE = Path(__file__).resolve().parents[1]

def stage(base=BASE, group=None):
    if group and not re.fullmatch(r'group\.[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+', group):
        raise ValueError("Use the exact group already authorized for BOTH targets")
    out = base/'Variants'/('SharedWidgets' if group else 'Widgets')
    out.mkdir(parents=True, exist_ok=False)
    for name in ['Config','App']:
        shutil.copytree(base/name,out/name)
    for name in ['Package.swift','xcross_project.yaml','build-windows.bat','install-windows.bat',
                 'release-windows.bat','sign-release-windows.bat']:
        shutil.copyfile(base/name,out/name)
    target = out/'Sources/SodaWidgets'
    target.mkdir(parents=True)
    for p in [base/'Extension/SodaWidget.swift',base/'App/SodaSurface.swift']:
        shutil.copyfile(p, target/p.name)
    # xcross links its extension wrapper to a SwiftPM library product.
    manifest = out/'Package.swift'
    package = manifest.read_text(encoding='utf8')
    if package.count('products: [') != 1 or package.count('targets: [.executableTarget') != 1:
        raise ValueError('Unexpected main SwiftPM manifest')
    package = package.replace('products: [', 'products: [.library(name: "SodaWidgets", targets: ["SodaWidgets"]), ')
    package = package.replace('targets: [.executableTarget', 'targets: [.target(name: "SodaWidgets", swiftSettings: [.unsafeFlags(["-application-extension"])], linkerSettings: [.unsafeFlags(["-Xlinker", "-application_extension"])]), .executableTarget')
    manifest.write_text(package,encoding='utf8')
    config = out/'Config'
    for slug, info in [('Soda','Info.plist'), ('Widget','Widget.plist')]:
        path = config/info
        fields = plistlib.loads(path.read_bytes())
        if slug == 'Soda':
            fields['NSSupportsLiveActivities']=True
        if group:
            fields['AppGroupId']=group
            (config/(slug+'.entitlements')).write_bytes(plistlib.dumps({'com.apple.security.application-groups':[group]}))
        path.write_bytes(plistlib.dumps(fields))
    with (out/'xcross_project.yaml').open('a',encoding='utf-8') as f:
        if group:
            f.write('  entitlements_path: Config/Soda.entitlements\n')
        f.write('  extensions:\n    - product: SodaWidgets\n      info_path: Config/Widget.plist\n')
        if group:
            f.write('      entitlements_path: Config/Widget.entitlements\n')
    (config/'WidgetEnabled').touch()
    return out

if __name__ == '__main__':
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--group', help='Existing authorized group, otherwise shortcuts only')
    print(stage(group=cli.parse_args().group))
