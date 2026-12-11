# mzt2wav.py in.mzt out.wav [rate] -- MZ-80K (SP-1002) cassette format, square-wave PWM (default 44100 Hz, 8 bit mono)
# pulses: short 240us high + 270us low, long 470us high + 500us low (MZ-80K 2MHz: 480+540 T / 940+1000 T)
import sys, wave
src = open(sys.argv[1], 'rb').read(); rate = int(sys.argv[3]) if len(sys.argv) > 3 else 44100
hdr = src[:128]; size = hdr[0x12] | hdr[0x13] << 8; body = src[128:128 + size]
assert len(body) == size, 'short body'
out = bytearray(); t = 0.0; n = 0  # exact-time placement to avoid drift
def level(v, us):
    global t, n
    t += us * 1e-6; m = round(t * rate)
    out.extend(bytes([v]) * (m - n)); n = m
HI, LO = 0xE0, 0x20
def pulse(b, k=1):
    for _ in range(k):
        if b: level(HI, 470); level(LO, 500)
        else: level(HI, 240); level(LO, 270)
def byte(v):
    pulse(1)
    for i in range(7, -1, -1): pulse(v >> i & 1)
def block(d):
    for v in d: byte(v)
    c = sum(bin(v).count('1') for v in d) & 0xFFFF
    byte(c >> 8); byte(c & 255)
def section(gap, mark, d):
    pulse(0, gap); pulse(1, mark); pulse(0, mark); pulse(1)
    block(d); pulse(1); pulse(0, 256); block(d); pulse(1)
level(0x80, 500000)                     # 0.5 s silence
section(22000, 40, hdr)
level(0x80, 0)
section(11000, 20, body)
level(0x80, 1000000)
w = wave.open(sys.argv[2], 'wb'); w.setnchannels(1); w.setsampwidth(1); w.setframerate(rate); w.writeframes(bytes(out)); w.close()
print(sys.argv[2], len(out) / rate, 's')
