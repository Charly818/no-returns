# Generates all of the prototype's sound effects procedurally.
# Run: python3 tools/gen_audio.py   (writes .wav files into audio/)
import os, wave
import numpy as np

SR = 22050
OUT = os.path.join(os.path.dirname(__file__), '..', 'audio')
rng = np.random.default_rng(317)


def t_axis(sec):
    return np.arange(int(SR * sec)) / SR


def lowpass(x, cutoff):
    a = np.exp(-2 * np.pi * cutoff / SR)
    y = np.empty_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc = (1 - a) * v + a * acc
        y[i] = acc
    return y


def highpass(x, cutoff):
    return x - lowpass(x, cutoff)


def bandpass(x, lo, hi):
    return lowpass(highpass(x, lo), hi)


def env(t, attack, decay):
    e = np.exp(-t / decay)
    if attack > 0:
        e *= np.clip(t / attack, 0, 1)
    return e


def save(name, x, peak=0.9, loop_fade=0):
    if loop_fade:
        n = int(SR * loop_fade)
        head, body, tail = x[:n], x[n:-n] if n else x, x[-n:]
        w = np.linspace(0, 1, n)
        x = np.concatenate([head * w + tail * (1 - w), body])
    m = np.max(np.abs(x)) or 1
    x = x / m * peak
    data = (np.clip(x, -1, 1) * 32767).astype('<i2').tobytes()
    with wave.open(os.path.join(OUT, name), 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data)
    print(f'{name}: {len(x) / SR:.2f}s')


def tine():
    t = t_axis(2.2)
    f = 440.0
    x = (1.00 * np.sin(2 * np.pi * f * t) * env(t, 0.002, 0.9)
         + 0.22 * np.sin(2 * np.pi * f * 2 * t) * env(t, 0.001, 0.35)
         + 0.16 * np.sin(2 * np.pi * f * 5.43 * t) * env(t, 0.0005, 0.07)
         + 0.09 * np.sin(2 * np.pi * f * 8.9 * t) * env(t, 0.0005, 0.025))
    click = rng.standard_normal(len(t)) * env(t, 0, 0.002) * 0.4
    return x + highpass(click, 2000)


def bell():
    t = t_axis(2.8)
    x = np.zeros_like(t)
    for strike, amp in ((0.0, 1.0), (0.11, 0.55), (0.29, 0.25)):
        ts = np.clip(t - strike, 0, None)
        on = (t >= strike).astype(float)
        for ratio, a, d in ((1, 1, 1.1), (2.02, .5, .6), (2.43, .35, .5), (3.01, .3, .35), (4.17, .2, .2), (5.43, .15, .12)):
            x += on * amp * a * np.sin(2 * np.pi * 1245 * ratio * ts) * env(ts, 0.001, d)
    return x


def tick():
    t = t_axis(0.07)
    n = bandpass(rng.standard_normal(len(t)), 1800, 5000) * env(t, 0, 0.006)
    thunk = np.sin(2 * np.pi * 180 * t) * env(t, 0, 0.012) * 0.6
    return n * 2.5 + thunk


def step():
    t = t_axis(0.22)
    n = lowpass(rng.standard_normal(len(t)), 900) * env(t, 0.003, 0.03)
    thump = np.sin(2 * np.pi * (90 - 40 * t) * t) * env(t, 0.002, 0.05)
    return n * 1.5 + thump


def static_loop():
    t = t_axis(1.2)
    n = highpass(rng.standard_normal(len(t)), 300) * 0.5
    crackle = (rng.random(len(t)) > 0.9985) * rng.standard_normal(len(t)) * 4
    return n + lowpass(crackle, 4000)


def drone_shop():
    t = t_axis(4.2)
    hum = (np.sin(2 * np.pi * 50 * t) * 0.6 + np.sin(2 * np.pi * 100 * t) * 0.35
           + np.sin(2 * np.pi * 150 * t) * 0.18 + np.sin(2 * np.pi * 250 * t) * 0.06)
    hum *= 0.75 + 0.25 * np.sin(2 * np.pi * 0.5 * t)
    air = lowpass(rng.standard_normal(len(t)), 400) * 0.8
    return hum * 0.5 + air


def drone_mem():
    t = t_axis(6.3)
    low = (np.sin(2 * np.pi * 41.0 * t) + 0.8 * np.sin(2 * np.pi * 41.5 * t)
           + 0.3 * np.sin(2 * np.pi * 61.5 * t) + 0.15 * np.sin(2 * np.pi * 123 * t + np.sin(2 * np.pi * 0.33 * t)))
    rumble = lowpass(lowpass(rng.standard_normal(len(t)), 160), 160) * 6
    wind = bandpass(rng.standard_normal(len(t)), 500, 900) * (0.5 + 0.5 * np.sin(2 * np.pi * 0.17 * t)) * 0.25
    return low * 0.5 + rumble + wind


def stinger():
    t = t_axis(2.6)
    x = np.zeros_like(t)
    for f in (110, 116.5, 123.5, 233, 247, 349):
        vib = 1 + 0.006 * np.sin(2 * np.pi * 5.5 * t + f)
        ph = 2 * np.pi * f * np.cumsum(vib) / SR
        x += np.sign(np.sin(ph)) * 0.25 + np.sin(ph * 2) * 0.2
    x = lowpass(x, 1400)
    swell = np.clip(t / 2.2, 0, 1) ** 2.2
    cut = np.clip((2.6 - t) / 0.05, 0, 1)
    noise = highpass(rng.standard_normal(len(t)), 2000) * swell * 0.3
    return (x * swell + noise) * cut


def blip():
    t = t_axis(0.035)
    return np.sign(np.sin(2 * np.pi * 620 * t)) * env(t, 0.001, 0.012) * 0.6


def thud():
    t = t_axis(0.6)
    return np.sin(2 * np.pi * (70 - 35 * t) * t) * env(t, 0.004, 0.12) + lowpass(rng.standard_normal(len(t)), 200) * env(t, 0, 0.05)


def buzz():
    t = t_axis(0.4)
    return np.sign(np.sin(2 * np.pi * 98 * t)) * env(t, 0.005, 0.2) * (t < 0.38)


def unlock():
    t = t_axis(0.7)
    x = np.zeros_like(t)
    for at in (0.0, 0.14):
        ts = np.clip(t - at, 0, None)
        on = (t >= at).astype(float)
        x += on * bandpass(rng.standard_normal(len(t)), 1500, 6000) * env(ts, 0, 0.008) * 3
        x += on * np.sin(2 * np.pi * 240 * ts) * env(ts, 0, 0.03)
    x += np.sin(2 * np.pi * 1870 * t) * env(np.clip(t - 0.14, 0, None), 0.001, 0.25) * (t > 0.14) * 0.2
    return x


def jam():
    t = t_axis(0.9)
    scrape = bandpass(rng.standard_normal(len(t)), 700, 2600) * (0.6 + 0.4 * np.sign(np.sin(2 * np.pi * 23 * t))) * env(t, 0.02, 0.25)
    clunk = np.sin(2 * np.pi * 130 * np.clip(t - 0.35, 0, None)) * env(np.clip(t - 0.35, 0, None), 0, 0.06) * (t > 0.35)
    return scrape + clunk * 1.5


def door():
    t = t_axis(1.4)
    rate = 34 + 30 * np.sin(np.pi * t / 1.4) + 8 * np.sin(2 * np.pi * 3 * t)
    ph = np.cumsum(rate) / SR
    pulses = (np.diff(np.floor(ph), prepend=0) > 0).astype(float)
    x = bandpass(pulses * 8 + rng.standard_normal(len(t)) * 0.05, 300, 2400)
    return x * np.clip(t / 0.1, 0, 1) * np.clip((1.4 - t) / 0.3, 0, 1)


def paper():
    t = t_axis(0.45)
    n = bandpass(rng.standard_normal(len(t)), 1200, 7000)
    am = lowpass(np.abs(rng.standard_normal(len(t))), 40) * 4
    return n * am * np.clip((0.45 - t) / 0.2, 0, 1)


def heartbeat():
    t = t_axis(1.0)
    x = np.zeros_like(t)
    for at, a in ((0.0, 1.0), (0.22, 0.7)):
        ts = np.clip(t - at, 0, None)
        x += (t >= at) * a * np.sin(2 * np.pi * (58 - 20 * ts) * ts) * env(ts, 0.005, 0.07)
    return x


def hum():
    # mains hum of an amplifier with nothing plugged in, and a slow wobble
    t = t_axis(2.0)
    wob = 1 + 0.3 * np.sin(2 * np.pi * 0.5 * t)
    x = sum(np.sin(2 * np.pi * 50 * k * t) / k for k in (1, 2, 3, 5)) * wob
    n = lowpass(rng.standard_normal(len(t)), 400) * 0.6
    return x + n


def creak():
    t = t_axis(0.45)
    f = 220 + 120 * np.sin(2 * np.pi * 3 * t) + 60 * t
    x = np.sign(np.sin(2 * np.pi * np.cumsum(f) / SR)) * env(t, 0.02, 0.15)
    return bandpass(x, 300, 2500) + lowpass(rng.standard_normal(len(t)), 600) * env(t, 0.0, 0.05) * 0.3


def pluck(f, sec, damp=0.996):
    # Karplus-Strong string
    n = int(SR / f)
    buf = rng.uniform(-1, 1, n)
    out = np.empty(int(SR * sec))
    for i in range(len(out)):
        out[i] = buf[i % n]
        buf[i % n] = damp * 0.5 * (buf[i % n] + buf[(i + 1) % n])
    return out


def chord():
    # an open E minor, strummed down, slightly overdriven
    notes = [82.41, 123.47, 164.81, 196.00, 246.94, 329.63]
    sec = 3.0
    x = np.zeros(int(SR * sec))
    for i, f in enumerate(notes):
        d = int(SR * 0.018 * i)
        p = pluck(f, sec - 0.018 * i)
        x[d:d + len(p)] += p
    return np.tanh(x * 1.6)


def riff():
    # an invented four-bar riff for the record player: E5 G5 A5 G5, palm-muted, then let ring
    seq = [(82.41, 0.3), (82.41, 0.3), (98.0, 0.45), (110.0, 0.3), (110.0, 0.3), (98.0, 0.6), (82.41, 1.2)]
    parts = []
    for f, d in seq:
        a = pluck(f, d, 0.99) + pluck(f * 1.5, d, 0.99) * 0.7 + pluck(f * 2, d, 0.99) * 0.4
        parts.append(np.tanh(a * 2.4))
    x = np.concatenate(parts)
    crackle = (rng.random(len(x)) > 0.998) * rng.standard_normal(len(x)) * 2
    return lowpass(x, 3500) + lowpass(crackle, 4000)


def click():
    t = t_axis(0.12)
    return bandpass(rng.standard_normal(len(t)), 1500, 6000) * env(t, 0, 0.01) + np.sin(2 * np.pi * 120 * t) * env(t, 0, 0.03)


def wind_loop():
    t = t_axis(8.0)
    n = rng.standard_normal(len(t))
    gust = 0.55 + 0.45 * np.sin(2 * np.pi * t / 8.0 * 2) * np.sin(2 * np.pi * t / 8.0 * 3 + 1)
    return bandpass(n, 120, 900) * gust + lowpass(n, 90) * 0.6


def engine_loop():
    t = t_axis(2.0)
    f = 38.0
    x = np.sign(np.sin(2 * np.pi * f * t)) * 0.4 + np.sin(2 * np.pi * f * 2 * t) * 0.3
    x += lowpass(rng.standard_normal(len(t)), 300) * 0.5
    return lowpass(x, 700)


def crow():
    parts = []
    for k in range(3):
        t = t_axis(0.32)
        f = 520 + 60 * np.sin(2 * np.pi * 9 * t)
        ph = 2 * np.pi * np.cumsum(f) / SR
        caw = np.sign(np.sin(ph)) * 0.5 + bandpass(rng.standard_normal(len(t)), 700, 2600) * 0.6
        parts.append(caw * env(t, 0.01, 0.12))
        parts.append(np.zeros(int(SR * 0.12)))
    return bandpass(np.concatenate(parts), 400, 3200)


def bark():
    parts = []
    for k in range(2):
        t = t_axis(0.22)
        f = 300 * np.exp(-t * 6) + 180
        ph = 2 * np.pi * np.cumsum(f) / SR
        b = np.tanh(np.sin(ph) * 3) * 0.6 + bandpass(rng.standard_normal(len(t)), 400, 2000) * 0.5
        parts.append(b * env(t, 0.005, 0.07))
        parts.append(np.zeros(int(SR * 0.18)))
    return lowpass(np.concatenate(parts), 2500)


def toll():
    t = t_axis(5.0)
    x = np.zeros_like(t)
    for m, a, d in [(1.0, 1.0, 1.4), (2.0, 0.5, 1.0), (2.4, 0.4, 0.8), (3.0, 0.25, 0.6), (4.2, 0.15, 0.4)]:
        x += a * np.sin(2 * np.pi * 110 * m * t) * np.exp(-t / d)
    return x * env(t, 0.004, 3.0)


def horn():
    t = t_axis(2.6)
    x = np.zeros_like(t)
    for f in (185.0, 233.0):
        x += np.sign(np.sin(2 * np.pi * f * t)) * 0.3
    x = lowpass(x, 1200) * np.clip(t * 6, 0, 1) * np.clip((2.6 - t) * 3, 0, 1)
    return x


def ring():
    t = t_axis(2.0)
    on = (t < 0.4) | ((t > 0.6) & (t < 1.0))
    x = np.sign(np.sin(2 * np.pi * 25 * t)) * np.sin(2 * np.pi * 1300 * t) * on
    return bandpass(x, 600, 4000)


def rain_loop():
    t = t_axis(6.0)
    n = rng.standard_normal(len(t))
    drops = (rng.random(len(t)) > 0.9985) * rng.standard_normal(len(t)) * 4
    return highpass(lowpass(n, 6000), 600) * 0.5 + bandpass(drops, 1500, 7000)


if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    save('tine.wav', tine(), 0.8)
    save('bell.wav', bell(), 0.7)
    save('tick.wav', tick(), 0.7)
    save('step.wav', step(), 0.6)
    save('static.wav', static_loop(), 0.5, loop_fade=0.2)
    save('drone_shop.wav', drone_shop(), 0.5, loop_fade=0.2)
    save('drone_mem.wav', drone_mem(), 0.6, loop_fade=0.3)
    save('stinger.wav', stinger(), 0.8)
    save('blip.wav', blip(), 0.25)
    save('thud.wav', thud(), 0.9)
    save('buzz.wav', buzz(), 0.5)
    save('unlock.wav', unlock(), 0.8)
    save('jam.wav', jam(), 0.8)
    save('door.wav', door(), 0.6)
    save('paper.wav', paper(), 0.5)
    save('heartbeat.wav', heartbeat(), 0.9)
    save('hum.wav', hum(), 0.5, loop_fade=0.3)
    save('creak.wav', creak(), 0.6)
    save('chord.wav', chord(), 0.8)
    save('riff.wav', riff(), 0.8)
    save('click.wav', click(), 0.6)
    save('wind.wav', wind_loop(), 0.4, loop_fade=0.4)
    save('engine.wav', engine_loop(), 0.5, loop_fade=0.1)
    save('crow.wav', crow(), 0.7)
    save('bark.wav', bark(), 0.7)
    save('toll.wav', toll(), 0.8)
    save('horn.wav', horn(), 0.6)
    save('ring.wav', ring(), 0.5)
    save('rain.wav', rain_loop(), 0.4, loop_fade=0.3)
