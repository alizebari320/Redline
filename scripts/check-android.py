#!/usr/bin/env python3
"""Play the Android build on an emulator by touch alone and take pictures.

  check-android.py APK FOLDER

Needs a running emulator (adb, "adb root" allowed) and an APK from
"build-android.py --test-key --verbose-log --abi x86_64". No key and no mouse event
is sent; the Back gesture and the Home button are the only buttons used.
"""
import json
from pathlib import Path
import re
import subprocess
import sys
import time

APP = "io.redline.midnightrush"
SLOW = 6 # software rendering: everything waits this many times longer than on a phone


def adb(*args, binary=False, check=True, timeout=120):
    result = subprocess.run(["adb", *args], capture_output=True, timeout=timeout)
    if check and result.returncode:
        raise SystemExit(f"adb {' '.join(args)}\n{result.stdout.decode()}{result.stderr.decode()}")
    return result.stdout if binary else result.stdout.decode(errors="replace")


def shell(command, check=True):
    return adb("shell", command, check=check)


class Phone:
    def __init__(self, folder):
        self.folder = Path(folder)
        self.folder.mkdir(parents=True, exist_ok=True)
        self.failures = []
        self.count = 0

    # What the game says about itself, from mobile/probe.gd.
    def log(self):
        return adb("logcat", "-d", "-v", "raw", "-s", "godot:*")

    def probe(self):
        lines = [line for line in self.log().splitlines() if line.startswith("REDLINE probe ")]
        return json.loads(lines[-1][14:]) if lines else None

    def fresh(self):
        """A report made after this call."""
        shell("logcat -c")
        return self.until(lambda state: True, 20)

    def until(self, wanted, seconds):
        end = time.monotonic() + seconds * SLOW
        state = None
        while time.monotonic() < end:
            state = self.probe()
            if state and wanted(state):
                return state
            time.sleep(0.5)
        return None

    def check(self, good, text):
        self.count += 1
        print(("ok    " if good else "FAIL  ") + text, flush=True)
        if not good:
            self.failures.append(text)
            print("      last report:", self.probe(), flush=True)
            self.picture(f"failed-{self.count}")
        return good

    def picture(self, name):
        (self.folder / f"{name}.png").write_bytes(adb("exec-out", "screencap", "-p", binary=True))

    # Fingers, through the touch screen's own event device (multitouch protocol B).
    def find_screen(self):
        listing = shell("getevent -pl")
        screens = [block for block in re.split(r"(?=add device \d+: )", listing) if "ABS_MT_POSITION_X" in block]
        if not screens:
            raise SystemExit("No touch screen found.\n" + listing)
        # The emulator has one for each display it could have; the first display is the phone's.
        block = next((block for block in screens if re.search(r'name: .*multi_touch_1"', block)), screens[-1])
        self.device = re.search(r"/dev/input/event\d+", block)[0]
        self.top = [int(re.search(rf"{axis}.*max (\d+)", block)[1]) for axis in ("ABS_MT_POSITION_X", "ABS_MT_POSITION_Y")]
        print("     ", len(screens), "touch screens, using", re.search(r'name: *"(.*)"', block)[1], self.top, flush=True)
        size = re.findall(r"(\d+)x(\d+)", shell("wm size"))[-1]
        self.natural = sorted(map(int, size))
        self.fingers = {}
        self.tracking = 100

    def rotation(self):
        return int(re.search(r"mCurrentRotation=(?:ROTATION_)?(\d+)|mRotation=(?:ROTATION_)?(\d+)", shell("dumpsys window displays"))[0].split("=")[1].replace("ROTATION_", ""))

    def raw(self, spot):
        x, y = spot
        short, long = self.natural
        turned = self.rotation()
        px, py = (short - 1 - y, x) if turned in (1, 90) else (y, long - 1 - x)
        return round(px * self.top[0] / (short - 1)), round(py * self.top[1] / (long - 1))

    def send(self, events):
        command = " && ".join(f"sendevent {self.device} {a} {b} {c}" for a, b, c in [*events, (0, 0, 0)])
        shell(command)

    def down(self, slot, spot):
        x, y = self.raw(spot)
        self.tracking += 1
        events = [(3, 47, slot), (3, 57, self.tracking), (3, 53, x), (3, 54, y), (3, 58, 50), (3, 48, 5)]
        if not self.fingers:
            events.append((1, 330, 1))
        self.fingers[slot] = spot
        self.send(events)

    def move(self, slot, spot):
        x, y = self.raw(spot)
        self.fingers[slot] = spot
        self.send([(3, 47, slot), (3, 53, x), (3, 54, y)])

    def up(self, slot):
        del self.fingers[slot]
        self.send([(3, 47, slot), (3, 57, 4294967295)] + ([] if self.fingers else [(1, 330, 0)]))

    def tap(self, spot):
        self.down(0, spot)
        time.sleep(0.4)
        self.up(0)
        time.sleep(0.6)

    def launch(self):
        shell("logcat -c")
        activity = shell(f"cmd package resolve-activity --brief -c android.intent.category.LAUNCHER {APP}").split()[-1]
        for attempt in range(3):
            shell(f"am start -W -n {activity}")
            end = time.monotonic() + 60 * SLOW
            while time.monotonic() < end:
                state = self.probe()
                if state and state["state"] == "menu":
                    return state
                time.sleep(1)
                if not self.alive():
                    break
            else:
                return None
            # A phone that has only just booted may close what it opened first.
            print(f"      the game ended while it was loading, start {attempt + 1}", flush=True)
            print(*[line for line in adb("logcat", "-d").splitlines() if APP in line or "godot" in line][-25:], sep="\n", flush=True)
            time.sleep(5)
        return None

    def row(self, key, wanted, text):
        state = self.fresh()
        if not state or key not in state["rows"]:
            return self.check(False, f"{text} (no row {key})")
        self.tap(state["rows"][key])
        return self.check(self.until(lambda now: now["state"] == wanted, 10) is not None, text)

    def back(self, wanted, text):
        shell("input keyevent KEYCODE_BACK")
        return self.check(self.until(lambda now: now["state"] == wanted, 10) is not None, text)

    def alive(self):
        return shell(f"pidof {APP}", check=False).strip()


def play(phone):
    state = phone.launch()
    if not phone.check(state is not None, "the game starts and shows its menu"):
        return
    print("     ", state["renderer"], state["size"], f"{state['fps']} fps in software, {state['memory']} MB", flush=True)
    phone.check(state["size"][0] > state["size"][1], "landscape")
    phone.picture("menu")
    for key, page in (("events", "events"), ("career", "career"), ("garage", "garage"), ("settings", "settings")):
        if key in state["rows"] and phone.row(key, page, f"a tap opens {page}"):
            phone.picture(page)
            phone.back("menu", f"Back leaves {page}")

    if not phone.row("free", "drive", "a tap starts free drive"):
        return
    state = phone.until(lambda now: "map" in now["spots"] and "repair" in now["spots"], 10)
    if not phone.check(state is not None, "touch controls are on the screen"):
        return
    phone.picture("drive")
    spots = state["spots"]
    for name in ("throttle", "brake", "steer_left", "steer_right", "handbrake", "nitro", "camera", "look_back", "pause", "reset", "repair"):
        phone.check(name in spots, f"button {name}")
    phone.tap(spots["map"])
    if not phone.check(phone.until(lambda now: now["state"] == "map", 10) is not None, "tap the minimap"):
        return
    phone.picture("map")
    if not phone.row("close_map", "drive", "X closes the map"):
        return
    begin = phone.fresh()
    phone.down(0, spots["throttle"])
    phone.check(phone.until(lambda now: now["speed"] > 35, 12) is not None, "gas")
    phone.down(1, spots["steer_right"])
    phone.down(2, spots["nitro"])
    turned = phone.until(lambda now: abs(now["yaw"] - begin["yaw"]) > 0.12 and now["boosting"] and now["nitro"] == 1.0, 12)
    phone.picture("three-fingers")
    phone.check(turned is not None, "gas, steering and nitro with three fingers at once")
    for finger in (2, 1, 0):
        phone.up(finger)
    phone.down(0, spots["brake"])
    # The pedal selects reverse after a stop. Between two reports of a slow emulator the car
    # may already be backing away, which it can only do once it has stood.
    phone.check(phone.until(lambda now: now["speed"] < 3 or now["gear"] < 0, 15) is not None, "brake")
    still = phone.fresh()
    phone.check(phone.until(lambda now: abs(now["x"] - still["x"]) + abs(now["z"] - still["z"]) > 2, 12) is not None, "reverse")
    phone.up(0)
    phone.tap(spots["repair"])
    repaired = phone.fresh()
    phone.check(repaired and repaired["state"] == "drive" and repaired["damage"] == 0, "repair keeps the car in drive")
    view = phone.fresh()["camera"]
    phone.tap(spots["camera"])
    phone.check(phone.until(lambda now: now["camera"] != view, 8) is not None, "camera button")
    phone.tap(spots["pause"])
    phone.check(phone.until(lambda now: now["state"] == "pause", 8) is not None, "pause button")
    phone.picture("pause")
    phone.row("resume", "drive", "a tap resumes")

    # Another app comes to the front, then the system removes the game from memory.
    before = phone.fresh()
    process = phone.alive()
    shell("input keyevent KEYCODE_HOME")
    time.sleep(6)
    activity = shell(f"cmd package resolve-activity --brief -c android.intent.category.LAUNCHER {APP}").split()[-1]
    shell("logcat -c")
    shell(f"am start -W -n {activity}")
    phone.check(phone.until(lambda now: now["state"] == "pause", 15) is not None and phone.alive() == process, "back from the background, paused")
    phone.picture("returned")
    shell("input keyevent KEYCODE_HOME")
    time.sleep(3)
    shell(f"am kill {APP}")
    shell(f"am force-stop {APP}")
    phone.check(phone.launch() is not None, "starts again after being killed")
    if phone.row("free", "drive", "free drive again"):
        after = phone.fresh()
        phone.check(abs(after["x"] - before["x"]) + abs(after["z"] - before["z"]) < 25, "the car stands where it was")
        phone.picture("restored")


def first_drive(phone):
    """Only what a new player does first: open the game, tap free drive, hold the gas."""
    state = phone.launch()
    if not phone.check(state is not None, "the game starts and shows its menu"):
        return
    print("     ", state["renderer"], state["size"], f"{state['memory']} MB", flush=True)
    process = phone.alive()
    if not phone.row("free", "drive", "a tap starts free drive"):
        return
    state = phone.until(lambda now: now["spots"], 5)
    phone.picture("first-drive")
    if state:
        phone.down(0, state["spots"]["throttle"])
        time.sleep(40)
        phone.up(0)
        phone.picture("first-drive-40s")
        print("      last report:", phone.probe(), flush=True)
    phone.check(phone.alive() == process, "still running 40 seconds later")


if __name__ == "__main__":
    quick = "--first-drive" in sys.argv
    apk, folder = [word for word in sys.argv[1:] if not word.startswith("--")]
    adb("wait-for-device")
    adb("root", check=False)
    time.sleep(3)
    adb("wait-for-device")
    shell("logcat -G 8M")
    # Let the phone finish its own start.
    for _ in range(30):
        if float(shell("cat /proc/loadavg").split()[0]) < 4:
            break
        time.sleep(2)
    adb("install", "-r", "-g", apk, timeout=300)
    phone = Phone(folder)
    phone.find_screen()
    everything = ""
    try:
        first_drive(phone) if quick else play(phone)
    finally:
        everything = adb("logcat", "-d")
        (phone.folder / "logcat.txt").write_text(everything)
    if phone.failures: # Android's own account of a crash, and what came just before
        print("--- crash report", adb("logcat", "-d", "-b", "crash", check=False)[-9000:], sep="\n")
        print("--- end of the log", *everything.splitlines()[-120:], sep="\n", flush=True)
    bad = [line for line in everything.splitlines() if re.search(r"SCRIPT ERROR|FATAL EXCEPTION|ANR in " + re.escape(APP) + r"|SHADER ERROR|Fatal signal", line)]
    phone.check(not bad, "no script, shader or system errors")
    print(*bad[:20], sep="\n")
    print(f"{phone.count - len(phone.failures)} of {phone.count} checks passed")
    sys.exit(bool(phone.failures))
