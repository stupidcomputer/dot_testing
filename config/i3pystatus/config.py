from i3pystatus import IntervalModule, Status
from i3pystatus.file import File
from dataclasses import dataclass
from socket import gethostname
import logging
import os
import re
import socket
import subprocess
import threading
import time
import urllib.parse
import urllib.request
from datetime import datetime

@dataclass
class ScheduleItem:
    classname: str
    beginning: datetime
    ending: datetime
    roominfo: str = ""

# the logfile is attached to the i3pystatus logger, which modules defined in
# this file don't inherit from
log = logging.getLogger("i3pystatus.config")
log.setLevel(logging.WARNING)

# an agenda.org event: "**** {room} name <2026-12-21 Mon 07:40-08:28> :tags:"
# ({room} is optional).  emacs writes these with u:school-capture-templates
_EVENT = re.compile(
    r"^\*+\s+(?:\{(?P<room>[^}]*)\}\s*)?(?P<name>.*?)\s*"
    r"<(?P<date>\d{4}-\d{2}-\d{2}) \S+ (?P<begin>\d{1,2}:\d{2})-(?P<end>\d{1,2}:\d{2})>"
    r"\s*(?P<tags>:\S+:)?\s*$"
)
# the day's "School day (late start B)" event names the schedule in use
_SCHOOL_DAY = re.compile(r"^School day(?: \((?P<schedule>[^)]*)\))?$")

class ClassMonitor(IntervalModule):
    """time left in (or until) the current class, plus the day's schedule.

    the day is read from the :schoolschedule: events in agenda.org, and
    re-read whenever the file or the date changes."""
    interval = 1
    output = ""

    _agenda_file = "/home/usr/org/agenda.org"
    _schedule_tag = "schoolschedule"

    def init(self):
        self._items: list[ScheduleItem] = []
        self._schedule_name = ""
        self._loaded_for = None  # (date, mtime) the items were read for
        self._logged_missing = False

    def _load(self, today):
        items = []
        schedule_name = ""
        with open(self._agenda_file, "r") as file:
            for line in file:
                match = _EVENT.match(line.rstrip())
                if not match or match["date"] != today.isoformat():
                    continue
                school_day = _SCHOOL_DAY.match(match["name"])
                if school_day:
                    schedule_name = school_day["schedule"] or ""
                    continue
                if f":{self._schedule_tag}:" not in (match["tags"] or ""):
                    continue
                parse = lambda hhmm: datetime.strptime(f"{match['date']} {hhmm}", "%Y-%m-%d %H:%M")
                items.append(ScheduleItem(
                    classname=match["name"],
                    beginning=parse(match["begin"]),
                    ending=parse(match["end"]),
                    roominfo=match["room"] or "",
                ))
        self._items = sorted(items, key=lambda item: item.beginning)
        self._schedule_name = schedule_name

    def run(self):
        now = datetime.now()
        try:
            key = (now.date(), os.stat(self._agenda_file).st_mtime)
            if key != self._loaded_for:
                self._load(now.date())
                self._loaded_for = key
            self._logged_missing = False
        except OSError as e:
            if not self._logged_missing:
                log.warning("ClassMonitor: hiding: %s", e)
                self._logged_missing = True
            self.output = {"full_text": ""}
            return

        current = next((item for item in self._items if now < item.ending), None)
        if current is None:
            self.output = {"full_text": ""}
            return

        # "<" counts down to the start of the next class, ">" to the end
        # of the one in progress
        if now < current.beginning:
            arrow, target = "<", current.beginning
        else:
            arrow, target = ">", current.ending
        seconds = int((target - now).total_seconds())
        countdown = f"{arrow}{seconds // 60:02}:{seconds % 60:02}"
        self.output = {
            "full_text": f"{self._schedule_name} {countdown}".strip()
        }

class EmacsClock(File):
    _logged_missing: bool = False

    def run(self):
        try:
            super().run()
            self._logged_missing = False
        except OSError as e:
            self.output = None
            if not self._logged_missing:
                log.warning("EmacsClock: hiding: %s", e)
                self._logged_missing = True

class HomepageMusic(IntervalModule):
    interval = 5
    output = ""
    on_leftclick = "open_music"

    _port = 12099
    _url = f"http://localhost:{_port}/music"
    _repo = "/home/usr/git/homepage"
    _log = "/home/usr/.cache/homepage.log"
    _rotation = "left"  # normal, left, right or inverted

    def _is_running(self):
        try:
            with socket.create_connection(("localhost", self._port), timeout=0.5):
                return True
        except OSError:
            return False

    def _rotate(self):
        # the app rotates the screen and makes the touchscreen/pen follow;
        # its CSRF guard wants a same-origin Origin and X-Homepage: 1
        origin = f"http://localhost:{self._port}"
        request = urllib.request.Request(
            f"{origin}/api/music/rotate",
            data=urllib.parse.urlencode({"rotation": self._rotation}).encode(),
            headers={"Origin": origin, "X-Homepage": "1"},
        )
        try:
            urllib.request.urlopen(request, timeout=10).close()
        except OSError:
            pass

    def _launch(self):
        if not self._is_running():
            with open(self._log, "a") as log:
                subprocess.Popen(
                    ["nix", "develop", "-c", "python3", "-m", "homepage"],
                    cwd=self._repo,
                    stdout=log,
                    stderr=subprocess.STDOUT,
                    stdin=subprocess.DEVNULL,
                    start_new_session=True,
                )
            # nix develop can take a while; wait up to a minute for the port
            for _ in range(120):
                if self._is_running():
                    break
                time.sleep(0.5)
            else:
                return

        self._rotate()

        subprocess.Popen(
            ["brave", self._url],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )

    def open_music(self):
        # run in a thread so waiting on startup doesn't block the bar
        threading.Thread(target=self._launch, daemon=True).start()

    def run(self):
        self.output = {
            "full_text": "music",
            "color": "#ffffff" if self._is_running() else "#666666",
        }

class OnScreenKeyboard(IntervalModule):
    """A button that shows or hides svkbd, docked along the screen's edge (i3 keeps windows clear of it)."""
    interval = 30  # only catches a keyboard closed some other way; a click updates at once
    output = ""
    on_leftclick = "toggle"

    _name = "svkbd-mobile-intl"
    _cmd = [_name, "-d"]

    def _running(self):
        return subprocess.run(["pgrep", "-f", self._name], stdout=subprocess.DEVNULL).returncode == 0

    def toggle(self):
        if self._running():
            subprocess.run(["pkill", "-f", self._name])
        else:
            subprocess.Popen(
                self._cmd,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                stdin=subprocess.DEVNULL,
                start_new_session=True,
            )
        self.run()

    def run(self):
        self.output = {
            "full_text": "⌨",
            "color": "#ffffff" if self._running() else "#666666",
        }

status = Status(logfile="$HOME/.cache/i3status.log")

status.register("clock",
    format="%a%-d%b%m/%H%M%S",)

status.register(EmacsClock,
    format="{task}",
    components={
        "task": (str, ".cache/emacs-clock-status"),
    },
    base_path="/home/usr/",
    interval=2,
)

status.register(ClassMonitor)

if gethostname() == "hammurabi":
    status.register("battery",
        format="{percentage:.2f}{status}{remaining:%E%h:%M}",
        alert=True,
        alert_percentage=5,
        status={
            "DIS": "↓",
            "CHR": "↑",
            "FULL": "=",
        },)

    status.register("network",
        interface="wlp4s0",
        on_leftclick="st -c st_floating -e nmtui",
        format_up="{essid} {quality:02.0f}",
        format_down="",)

    status.register(OnScreenKeyboard)

status.register(HomepageMusic)

status.register("cmus",
    format="{status} {song_elapsed}/{song_length} {title}",
    format_not_running="",)

status.run()
