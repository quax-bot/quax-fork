#!/usr/bin/env python3
"""Takes the 8 store screenshots on a running emulator: python3 shots/take.py app.apk out/ [numbers]

Run from the root of this branch, with the mock of X already listening on port 8787.
It only installs, drives and removes com.teskann.quax.shots."""
import os, re, subprocess, sys, tempfile, time
import xml.etree.ElementTree as ET

APP = 'com.teskann.quax.shots'
SERIAL = os.environ.get('SERIAL', 'emulator-5554')
ADB = [os.environ.get('ADB', os.path.expanduser('~/Android/Sdk/platform-tools/adb')), '-s', SERIAL]
PREFS = """<?xml version='1.0' encoding='utf-8' standalone='yes' ?>
<map>
    <boolean name="flutter.pref_onboarding.done" value="true" />
    <boolean name="flutter.pref_discord_popup.dismissed" value="true" />
    <boolean name="flutter.pref_should_check_for_updates" value="false" />
    <string name="flutter.pref_theme.mode">dark</string>
</map>
"""


def adb(*args, check=True):
    done = subprocess.run([*ADB, *args], capture_output=True, timeout=120)
    if check and done.returncode:
        sys.exit(f"adb {' '.join(args)}: {done.stderr.decode()}")
    return done.stdout


def shell(command, check=True):
    return adb('shell', command, check=check).decode(errors='replace').strip()


def nodes():
    shell('uiautomator dump /data/local/tmp/quax_shots.xml', check=False)
    try:
        tree = ET.fromstring(adb('exec-out', 'cat', '/data/local/tmp/quax_shots.xml', check=False))
    except ET.ParseError:
        return []
    return [((n.get('content-desc') or '') + '\n' + (n.get('text') or ''), n.get('bounds')) for n in tree.iter('node')]


def find(pattern, seconds=40):
    end = time.time() + seconds
    while time.time() < end:
        for label, bounds in nodes():
            if re.search(pattern, label):
                return bounds
        time.sleep(1)
    sys.exit(f'"{pattern}" is not on the screen')


def tap(pattern):
    left, top, right, bottom = map(int, re.findall(r'\d+', find(pattern)))
    shell(f'input tap {(left + right) // 2} {(top + bottom) // 2}')


def launch():
    shell(f'am force-stop {APP}')
    shell(f'am start -W -n {APP}/$(cmd package resolve-activity --brief -c android.intent.category.LAUNCHER {APP} | tail -1 | cut -d/ -f2)')


def link(url):
    launch()
    find(r'^Subscriptions')
    shell(f"am start -W -a android.intent.action.VIEW -d '{url}' -p {APP}")


def subscriptions():
    launch()
    tap(r'^Subscriptions')
    find(r'^Open source')


def group():
    subscriptions()
    tap(r'^Open source')
    find(r'@(mozilla|kdecommunity|FlutterDev|dart_lang)')


def settings():
    launch()
    tap(r'^Settings')
    find('Accessibility')


SHOTS = {
    '1': lambda: (launch(), find(r'@(NASA|esa|mozilla|kdecommunity|FlutterDev)')),
    '2': subscriptions,
    '3': group,
    '4': lambda: (link('https://x.com/nasa'), find('Making the seemingly')),
    '5': lambda: (link('https://x.com/i/communities/1512498247063023616'), find('Members')),
    '6': lambda: (link('https://x.com/i/lists/1417605746901110787'), find('Astronomy News')),
    '7': lambda: (link('https://x.com/i/spaces/1gqYJdmddWAKOO'), find('Eric Seidel')),
    '8': settings,
}


def demo(command):
    shell(f'am broadcast -a com.android.systemui.demo -e command {command}')


def prepare(apk):
    adb('reverse', 'tcp:8787', 'tcp:8787')
    adb('install', '-r', apk)
    shell(f'pm clear {APP}')
    with tempfile.NamedTemporaryFile('w', suffix='.xml') as prefs:
        prefs.write(PREFS)
        prefs.flush()
        adb('push', prefs.name, '/data/local/tmp/quax_shots_prefs.xml')
    shell(f"cat /data/local/tmp/quax_shots_prefs.xml | run-as {APP} sh -c "
          "'mkdir -p shared_prefs && cat > shared_prefs/FlutterSharedPreferences.xml'")
    shell(f'pm grant {APP} android.permission.POST_NOTIFICATIONS', check=False)


def main():
    apk, out, *wanted = sys.argv[1:]
    os.makedirs(out, exist_ok=True)
    allowed = shell('settings get global sysui_demo_allowed')
    try:
        prepare(apk)
        shell('settings put global sysui_demo_allowed 1')
        for command in ['enter', 'clock -e hhmm 1200', 'battery -e level 100 -e plugged false',
                        'network -e wifi show -e level 4 -e fully true', 'network -e mobile hide',
                        'notifications -e visible false']:
            demo(command)
        for name in wanted or SHOTS:
            SHOTS[name]()
            time.sleep(6)  # the pictures come from X
            with open(f'{out}/{name}.png', 'wb') as image:
                image.write(adb('exec-out', 'screencap', '-p'))
            print(f'{name}.png', flush=True)
    finally:
        demo('exit')
        shell('settings delete global sysui_demo_allowed' if allowed == 'null'
              else f'settings put global sysui_demo_allowed {allowed}', check=False)
        adb('uninstall', APP, check=False)
        adb('reverse', '--remove', 'tcp:8787', check=False)
        shell('rm -f /data/local/tmp/quax_shots.xml /data/local/tmp/quax_shots_prefs.xml', check=False)


main()
