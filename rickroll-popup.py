#!/usr/bin/env python3
import configparser
import os
import random
import subprocess
import sys
import time
import tkinter as tk

CONFIG_DIR = os.path.expanduser("~/.config/rickroll-popup")
CONFIG_PATH = os.path.join(CONFIG_DIR, "config.ini")
DEFAULT_EXAMPLE = "/usr/share/rickroll-popup/config.ini.example"

DEFAULTS = {
    "min_interval_minutes": "20",
    "max_interval_minutes": "90",
    "volume": "130",
    "auto_close_seconds": "45",
    "video_url": "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
}


def ensure_config():
    if os.path.exists(CONFIG_PATH):
        return
    os.makedirs(CONFIG_DIR, exist_ok=True)
    if os.path.exists(DEFAULT_EXAMPLE):
        with open(DEFAULT_EXAMPLE) as src, open(CONFIG_PATH, "w") as dst:
            dst.write(src.read())
    else:
        cp = configparser.ConfigParser(interpolation=None)
        cp["rickroll"] = DEFAULTS
        with open(CONFIG_PATH, "w") as f:
            cp.write(f)


def load_config():
    ensure_config()
    cp = configparser.ConfigParser(interpolation=None)
    cp.read_dict({"rickroll": DEFAULTS})
    cp.read(CONFIG_PATH)
    s = cp["rickroll"]
    min_interval = max(1, s.getint("min_interval_minutes"))
    max_interval = max(min_interval, s.getint("max_interval_minutes"))
    return {
        "min_interval": min_interval,
        "max_interval": max_interval,
        "volume": min(130, max(0, s.getint("volume"))),
        "auto_close": max(5, s.getint("auto_close_seconds")),
        "video_url": s.get("video_url"),
    }


class Popup:
    BTN_W, BTN_H = 160, 48

    def __init__(self, cfg):
        self.cfg = cfg
        self.mpv_proc = None
        self.closed = False
        # Starts generous and shrinks with each dodge, so the button
        # eventually becomes catchable instead of staying impossible forever.
        self.dodge_radius = 130

        self.root = tk.Tk()
        self.root.title("Never Gonna Give You Up")
        self.root.configure(bg="black")
        self.root.attributes("-fullscreen", True)
        self.root.attributes("-topmost", True)
        self.root.bind("<Escape>", self.close)

        self.video_frame = tk.Frame(self.root, bg="black")
        self.video_frame.pack(fill="both", expand=True)

        self.btn = tk.Button(
            self.root,
            text="close [X]",
            command=self.close,
            bg="red",
            fg="white",
            activebackground="#ff4444",
            font=("sans", 14, "bold"),
        )
        self._place_button(self.root.winfo_screenwidth() - self.BTN_W - 20, 20)
        self.root.bind("<Motion>", self._on_motion)

        self.root.after(200, self._start_video)
        self.root.after(self.cfg["auto_close"] * 1000, self.close)

    def _place_button(self, x, y):
        sw = self.root.winfo_screenwidth()
        sh = self.root.winfo_screenheight()
        x = min(max(0, x), max(0, sw - self.BTN_W))
        y = min(max(0, y), max(0, sh - self.BTN_H))
        self.btn.place(x=x, y=y, width=self.BTN_W, height=self.BTN_H)
        self._bx, self._by = x, y

    def _on_motion(self, event):
        cx = self._bx + self.BTN_W / 2
        cy = self._by + self.BTN_H / 2
        dist = ((event.x_root - cx) ** 2 + (event.y_root - cy) ** 2) ** 0.5
        if dist < self.dodge_radius:
            sw = self.root.winfo_screenwidth()
            sh = self.root.winfo_screenheight()
            nx = random.randint(0, max(0, sw - self.BTN_W))
            ny = random.randint(0, max(0, sh - self.BTN_H))
            self._place_button(nx, ny)
            self.dodge_radius = max(35, self.dodge_radius - 6)

    def _start_video(self):
        try:
            wid = self.video_frame.winfo_id()
            log_path = os.path.join(
                os.path.expanduser("~/.local/share/rickroll-popup"), "mpv.log"
            )
            os.makedirs(os.path.dirname(log_path), exist_ok=True)
            log_file = open(log_path, "wb")
            self.mpv_proc = subprocess.Popen(
                [
                    "mpv",
                    f"--wid={wid}",
                    f"--volume={self.cfg['volume']}",
                    "--loop",
                    "--no-input-default-bindings",
                    self.cfg["video_url"],
                ],
                stdout=log_file,
                stderr=subprocess.STDOUT,
            )
        except FileNotFoundError:
            pass

    def close(self, event=None):
        if self.closed:
            return
        self.closed = True
        if self.mpv_proc is not None:
            self.mpv_proc.terminate()
        self.root.destroy()

    def run(self):
        self.root.mainloop()


def show_popup():
    cfg = load_config()
    Popup(cfg).run()


def daemon_loop():
    while True:
        cfg = load_config()
        wait_minutes = random.uniform(cfg["min_interval"], cfg["max_interval"])
        time.sleep(wait_minutes * 60)
        show_popup()


def main():
    if "--daemon" in sys.argv:
        daemon_loop()
    else:
        show_popup()


if __name__ == "__main__":
    main()
