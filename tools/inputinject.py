#!/usr/bin/env python3
"""Virtual keyboard + absolute pointer through uinput, for testing window-manager behaviour.
Tokens: "META+D" (combo), "down:KEY"/"up:KEY" (hold/release a key), "at:X,Y" (pointer to
logical-screen fraction 0..1), "glide:X,Y,STEPS" (move there in steps), "press"/"release"
(left button), "sleep:S"."""
import fcntl, os, struct, sys, time
K = {"META": 125, "ALT": 56, "CTRL": 29, "SHIFT": 42, "TAB": 15, "ESC": 1, "RET": 28,
     **{str(i): i + 1 for i in range(1, 10)}, "D": 32, "X": 45}
EV_SYN, EV_KEY, EV_ABS = 0, 1, 3
BTN_LEFT = 0x110
UI_SET_EVBIT, UI_SET_KEYBIT, UI_SET_ABSBIT = 0x40045564, 0x40045565, 0x40045567
UI_DEV_CREATE, UI_DEV_DESTROY = 0x5501, 0x5502
MAX = 65535
fd = os.open("/dev/uinput", os.O_WRONLY | os.O_NONBLOCK)
for ev in (EV_SYN, EV_KEY, EV_ABS): fcntl.ioctl(fd, UI_SET_EVBIT, ev)
for c in list(range(1, 128)) + [BTN_LEFT, 0x111, 0x112]: fcntl.ioctl(fd, UI_SET_KEYBIT, c)
fcntl.ioctl(fd, UI_SET_ABSBIT, 0); fcntl.ioctl(fd, UI_SET_ABSBIT, 1)
absmax = [0] * 64; absmax[0] = MAX; absmax[1] = MAX
dev = b"funstorm-inputinject".ljust(80, b"\0") + struct.pack("<HHHHi", 3, 1, 2, 1, 0)
dev += struct.pack("<64i", *absmax) + struct.pack("<64i", *([0] * 64)) * 3
os.write(fd, dev)
fcntl.ioctl(fd, UI_DEV_CREATE)
time.sleep(1.0)
pos = [0.5, 0.5]
def ev(t, c, v):
    now = time.time(); os.write(fd, struct.pack("<qqHHi", int(now), int(now % 1 * 1e6), t, c, v))
def syn(): ev(EV_SYN, 0, 0)
def key(c, v): ev(EV_KEY, c, v); syn(); time.sleep(0.03)
def at(x, y):
    pos[0], pos[1] = x, y
    ev(EV_ABS, 0, int(x * MAX)); ev(EV_ABS, 1, int(y * MAX)); syn(); time.sleep(0.016)
for tok in sys.argv[1:]:
    if tok.startswith("sleep:"): time.sleep(float(tok[6:]))
    elif tok.startswith("at:"): at(*map(float, tok[3:].split(",")))
    elif tok.startswith("glide:"):
        x, y, n = tok[6:].split(","); x, y, n = float(x), float(y), int(n)
        x0, y0 = pos
        for i in range(1, n + 1): at(x0 + (x - x0) * i / n, y0 + (y - y0) * i / n)
    elif tok == "rpress": key(0x111, 1)
    elif tok == "rrelease": key(0x111, 0)
    elif tok == "press": key(BTN_LEFT, 1)
    elif tok == "release": key(BTN_LEFT, 0)
    elif tok.startswith("down:"): key(K[tok[5:]], 1)
    elif tok.startswith("up:"): key(K[tok[3:]], 0)
    else:
        codes = [K[p] for p in tok.upper().split("+")]
        for c in codes: key(c, 1)
        time.sleep(0.05)
        for c in reversed(codes): key(c, 0)
        time.sleep(0.4)
time.sleep(0.3)
fcntl.ioctl(fd, UI_DEV_DESTROY); os.close(fd)
