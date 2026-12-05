#!/usr/bin/env python3
"""Inject key combos through a virtual uinput keyboard (diagnostics for global shortcuts).
Usage: keyinject.py "META+D" "ALT+2" ...   (a token "SLEEP:0.5" pauses)"""
import fcntl, os, struct, sys, time
K = {"META": 125, "ALT": 56, "CTRL": 29, "SHIFT": 42, "TAB": 15, "D": 32, "E": 18, "W": 17, "C": 46,
     "L": 38, "N": 49, "V": 47, "F": 33, "Q": 16, "T": 20, "SPACE": 57, "ESC": 1, "RET": 28, "GRAVE": 41, "UP": 103, "DOWN": 108, "LEFT": 105, "RIGHT": 106, "A": 30, "VOLUP": 115, "VOLDOWN": 114, "RMETA": 126,
     **{str(i): i + 1 for i in range(1, 10)}, "0": 11, **{f"F{i}": 58 + i for i in range(1, 11)}}
UI_SET_EVBIT, UI_SET_KEYBIT, UI_DEV_CREATE, UI_DEV_DESTROY = 0x40045564, 0x40045565, 0x5501, 0x5502
fd = os.open("/dev/uinput", os.O_WRONLY | os.O_NONBLOCK)
fcntl.ioctl(fd, UI_SET_EVBIT, 1); fcntl.ioctl(fd, UI_SET_EVBIT, 0)
for c in range(1, 120): fcntl.ioctl(fd, UI_SET_KEYBIT, c)
fcntl.ioctl(fd, UI_SET_KEYBIT, 125)
name = b"funstorm-keyinject".ljust(80, b"\0")
os.write(fd, name + struct.pack("<HHHHi", 3, 1, 1, 1, 0) + b"\0" * (4 * 64 * 4))
fcntl.ioctl(fd, UI_DEV_CREATE)
time.sleep(1.0)
def ev(t, c, v):
    now = time.time(); os.write(fd, struct.pack("<qqHHi", int(now), int(now % 1 * 1e6), t, c, v))
def key(c, v): ev(1, c, v); ev(0, 0, 0); time.sleep(0.03)
for combo in sys.argv[1:]:
    if combo.startswith("SLEEP:"): time.sleep(float(combo[6:])); continue
    codes = [K[p] for p in combo.upper().split("+")]
    for c in codes: key(c, 1)
    time.sleep(0.05)
    for c in reversed(codes): key(c, 0)
    time.sleep(0.6)
time.sleep(0.3)
fcntl.ioctl(fd, UI_DEV_DESTROY); os.close(fd)
